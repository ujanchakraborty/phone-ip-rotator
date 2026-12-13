<#
  Phone IP Rotator  -  new public IP every 25 s, no internet drop, 2-3 USB-tethered Android phones

  Design (pipeline, so switching never waits for a phone to reconnect)
    * ACTIVE   : the phone carrying all PC traffic right now.
    * READY    : phones already reconnected with a fresh, never-used IP, waiting their turn.
    * ROTATING : phones getting a new IP in the background (mobile data off -> on).
    Every IntervalSec (default 25) the PC switches instantly to the READY phone that has waited
    longest, verifies websites now see that phone's IP, and only then starts rotating the phone
    it just left (after a short grace period). With 3 phones each phone has ~50 s to reconnect,
    with 2 phones ~25 s. If no phone is ready yet, the PC stays on the current phone (no drop)
    and switches the moment one is ready.

  Safeguards
    * New IP must differ from the last 12 IPs used and from the other phones' current IPs
      (important with two Jio SIMs sharing one carrier pool); otherwise that phone re-rotates.
    * Mobile-data toggle has no effect on a phone (e.g. Xiaomi permission) -> that phone uses airplane mode.
    * Phone loses internet -> data forced on. USB tethering switched off -> re-enabled over ADB.
    * Phone unplugged/replugged -> handled live. Active phone dies -> instant switch to a ready one.
    * One phone only -> still rotates, but the internet drops a few seconds each time.
    * IPv6 off on phone adapters while running (sites always see the rotating IPv4). -KeepIPv6 to keep it.
    * Ctrl+C restores Windows network settings (or run -Restore).

  Usage
    .\rotate-ip.ps1 -Check                  # diagnostics + switch test, changes nothing permanent
    .\rotate-ip.ps1                         # new IP every 25 s until Ctrl+C
    .\rotate-ip.ps1 -IntervalSec 27 | -Mode airplane | -RunMinutes 30 | -StartAt 22:00 | -KeepIPv6
    .\rotate-ip.ps1 -Restore
#>
param(
  [int]$IntervalSec = 25,
  [ValidateSet("data", "airplane")][string]$Mode = "data",
  [int]$OffSeconds = 3,
  [int]$GraceSec = 2,
  [int]$ReconnectTimeoutSec = 30,
  [int]$RunMinutes = 0,
  [string]$StartAt = "",
  [switch]$KeepIPv6,
  [switch]$Check,
  [switch]$Restore
)

# ---------- self-elevate ----------
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
  $argList = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-NoExit", "-File", "`"$PSCommandPath`"")
  foreach ($k in $PSBoundParameters.Keys) {
    $v = $PSBoundParameters[$k]
    if ($v -is [switch]) { if ($v) { $argList += "-$k" } } else { $argList += "-$k"; $argList += "`"$v`"" }
  }
  Start-Process powershell.exe -Verb RunAs -ArgumentList $argList
  exit
}

$ErrorActionPreference = "Continue"
$METRIC_ACTIVE = 1
$METRIC_STANDBY = 100
$RECENT_MAX = 12

# ---------- adb ----------
$adb = (Get-Command adb -ErrorAction SilentlyContinue).Source
if (-not $adb) { $adb = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages", "$env:ProgramFiles", "$env:LOCALAPPDATA\Android" -Recurse -Filter adb.exe -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName }
if (-not $adb) { Write-Host "adb not found. Install it with:  winget install Google.PlatformTools" -ForegroundColor Red; exit 1 }

$log = Join-Path $PSScriptRoot "ip-log.csv"
if (-not (Test-Path $log)) { "time,event,phone,ip,country,network,pc_ip,pc_switched" | Set-Content -Encoding utf8 $log }
$geoCache = @{}
$script:touched = @{}
$script:v6off = @{}
$script:labels = @{}
$script:phoneMode = @{}

function Say($msg, $color = "Gray") { Write-Host ("{0}  {1}" -f (Get-Date -Format HH:mm:ss), $msg) -ForegroundColor $color }
function Invoke-Adb($serial) { & $adb -s $serial @args 2>$null }
function Write-Log($evt, $label, $ip, $pcIp = "", $sw = "") {
  $g = Get-Geo $ip
  "$(Get-Date -Format s),$evt,""$label"",$ip,$($g[0]),""$($g[1])"",$pcIp,$sw" | Add-Content -Encoding utf8 $log
}

# ---------- discovery ----------
function Get-AdbSerials { & $adb devices 2>$null | Select-Object -Skip 1 | Where-Object { $_ -match "^\S+\s+device$" } | ForEach-Object { ($_ -split "\s+")[0] } }
function Get-Unauthorized { & $adb devices 2>$null | Select-Object -Skip 1 | Where-Object { $_ -match "unauthorized|offline" } }
function Get-PhoneLabel($s) {
  $m = ((Invoke-Adb $s shell getprop ro.product.model) -join "").Trim()
  $op = ((Invoke-Adb $s shell getprop gsm.operator.alpha) -join "").Trim().Trim(",")
  $short = $s.Substring([Math]::Max(0, $s.Length - 4))
  if ($op) { "$m [$op] #$short" } else { "$m #$short" }
}
function Get-PhoneTetherIp($s) {
  foreach ($l in (Invoke-Adb $s shell "ip -4 -o addr")) { if ($l -match "\s(rndis\d|ncm\d|usb\d|eth\d)\s+inet\s+(\d+\.\d+\.\d+\.\d+)") { return $Matches[2] } }
  return $null
}
function Get-TetherAdapters {
  Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
    $_.Status -eq "Up" -and ($_.InterfaceDescription -match "NDIS|RNDIS|NCM|Android|Tether|USB Ethernet|Mobile" -or $_.PnPDeviceID -like "USB\*")
  }
}
function Get-UsbSerialOfAdapter($a) {
  try { $p = (Get-PnpDeviceProperty -InstanceId $a.PnPDeviceID -KeyName "DEVPKEY_Device_Parent" -ErrorAction Stop).Data; if ($p) { return ($p -split "\\")[-1] } } catch {}
  return $null
}
function Get-LocalIPv4($ifIndex) {
  (Get-NetIPAddress -InterfaceIndex $ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notlike "169.254.*" } | Select-Object -First 1).IPAddress
}
function Get-Gateway($ifIndex) { (Get-NetRoute -InterfaceIndex $ifIndex -DestinationPrefix "0.0.0.0/0" -ErrorAction SilentlyContinue | Select-Object -First 1).NextHop }
function Get-Phones {
  $adapters = @(Get-TetherAdapters); $used = @{}; $out = @()
  foreach ($s in @(Get-AdbSerials)) {
    $match = $adapters | Where-Object { -not $used[$_.ifIndex] -and (Get-UsbSerialOfAdapter $_) -eq $s } | Select-Object -First 1
    if (-not $match) {
      $pip = Get-PhoneTetherIp $s
      if ($pip) { $c = @($adapters | Where-Object { -not $used[$_.ifIndex] -and (Get-Gateway $_.ifIndex) -eq $pip }); if ($c.Count -eq 1) { $match = $c[0] } }
    }
    if ($match) { $used[$match.ifIndex] = $true }
    if (-not $script:labels[$s]) { $script:labels[$s] = Get-PhoneLabel $s }
    if (-not $script:phoneMode[$s]) { $script:phoneMode[$s] = $Mode }
    $out += [pscustomobject]@{ Serial = $s; Label = $script:labels[$s]; IfIndex = $(if ($match) { $match.ifIndex }); Alias = $(if ($match) { $match.Name }) }
  }
  return $out
}

# ---------- probes ----------
function Get-IpVia($ifIndex, $timeout = 3) {
  $src = Get-LocalIPv4 $ifIndex
  if (-not $src) { return $null }
  $ip = ((curl.exe -4 -s --max-time $timeout --interface $src https://checkip.amazonaws.com 2>$null) -join "").Trim()
  if ($ip -match "^\d+\.\d+\.\d+\.\d+$") { return $ip } else { return $null }
}
function Get-PcIp {
  $ip = ((curl.exe -4 -s --max-time 3 https://checkip.amazonaws.com 2>$null) -join "").Trim()
  if ($ip -match "^\d+\.\d+\.\d+\.\d+$") { return $ip } else { return $null }
}
function Get-Geo($ip) {
  # cached per /16 block (carriers' blocks don't change country/network) to stay within ipinfo's free limits
  if (-not $ip) { return @("", "") }
  $key = ($ip -split "\.")[0..1] -join "."
  if (-not $geoCache.ContainsKey($key)) {
    try { $j = curl.exe -s --max-time 4 "https://ipinfo.io/$ip/json" | ConvertFrom-Json; $geoCache[$key] = @("$($j.country)", "$($j.org)") } catch { $geoCache[$key] = @("?", "?") }
  }
  return $geoCache[$key]
}

# ---------- routing ----------
function Set-Priority($ifIndex, $metric) {
  $script:touched[$ifIndex] = $true
  Get-NetIPInterface -InterfaceIndex $ifIndex -ErrorAction SilentlyContinue | Set-NetIPInterface -InterfaceMetric $metric -ErrorAction SilentlyContinue
  Get-NetRoute -InterfaceIndex $ifIndex -DestinationPrefix "0.0.0.0/0", "::/0" -ErrorAction SilentlyContinue | Set-NetRoute -RouteMetric $metric -ErrorAction SilentlyContinue
}
function Switch-PcTo($target, $phones, $targetIp, $otherIps) {
  # route ALL traffic through $target, then verify what websites see. Returns @(switched, pcIp)
  $pc = $null
  for ($try = 1; $try -le 3; $try++) {
    foreach ($p in $phones) { if ($p.IfIndex) { Set-Priority $p.IfIndex $(if ($p.Serial -eq $target.Serial) { $METRIC_ACTIVE } else { $METRIC_STANDBY }) } }
    Clear-DnsClientCache -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 300
    $pc = Get-PcIp
    if ($pc -and $pc -eq $targetIp) { return @("yes", $pc) }
    if ($pc -and $otherIps -notcontains $pc -and (Get-Geo $pc)[1] -eq (Get-Geo $targetIp)[1]) { return @("yes*", $pc) }  # carrier NAT gave another IP from the same pool
  }
  return @("NO", $pc)
}
function Reset-Adapters([switch]$Everything) {
  $targets = if ($Everything) { @(Get-TetherAdapters) } else { @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $script:touched[$_.ifIndex] -or $script:v6off[$_.Name] }) }
  foreach ($a in $targets) {
    Get-NetIPInterface -InterfaceIndex $a.ifIndex -ErrorAction SilentlyContinue | Set-NetIPInterface -AutomaticMetric Enabled -ErrorAction SilentlyContinue
    Get-NetRoute -InterfaceIndex $a.ifIndex -DestinationPrefix "0.0.0.0/0", "::/0" -ErrorAction SilentlyContinue | Set-NetRoute -RouteMetric 0 -ErrorAction SilentlyContinue
    Enable-NetAdapterBinding -Name $a.Name -ComponentID ms_tcpip6 -ErrorAction SilentlyContinue
  }
  Clear-DnsClientCache -ErrorAction SilentlyContinue
}

# ---------- phone radio ----------
function Set-RadioOff($s) { if ($script:phoneMode[$s] -eq "data") { Invoke-Adb $s shell svc data disable | Out-Null } else { Invoke-Adb $s shell cmd connectivity airplane-mode enable | Out-Null } }
function Set-RadioOn($s)  { Invoke-Adb $s shell cmd connectivity airplane-mode disable | Out-Null; Invoke-Adb $s shell svc data enable | Out-Null }

# ---------- restore ----------
if ($Restore) { Reset-Adapters -Everything; Write-Host "Phone adapters reset to Windows defaults." -ForegroundColor Green; exit 0 }

# ---------- startup ----------
Write-Host ""; Write-Host "=== Phone IP Rotator ===" -ForegroundColor Cyan
foreach ($u in @(Get-Unauthorized)) { Say "Phone not authorized: $u -> unlock it and tap 'Allow USB debugging'." Red }
$all = @(Get-Phones)
if ($all.Count -eq 0) { Say "No phone found via ADB. Check: DATA cable, USB debugging ON, tapped 'Allow' on the phone." Red; exit 1 }
foreach ($p in $all) {
  if ($p.IfIndex) { Say ("{0}  ->  Windows adapter '{1}'" -f $p.Label, $p.Alias) Cyan } else { Say ("{0}  ->  NO tether adapter (turn ON USB tethering)" -f $p.Label) Red }
}
$tethered = @($all | Where-Object { $_.IfIndex })
$nonPhone = Get-NetRoute -DestinationPrefix "0.0.0.0/0" -ErrorAction SilentlyContinue | Where-Object { @($tethered.IfIndex) -notcontains $_.ifIndex }
foreach ($r in $nonPhone) { $a = Get-NetAdapter -InterfaceIndex $r.ifIndex -ErrorAction SilentlyContinue; if ($a.Status -eq "Up") { Say "Warning: '$($a.Name)' (PC Wi-Fi/Ethernet) also has internet. Disconnect it so nothing bypasses the phones." Yellow } }

$startIps = @{}
foreach ($p in $tethered) {
  $ip = Get-IpVia $p.IfIndex 4; $startIps[$p.Serial] = $ip; $g = Get-Geo $ip
  $c = if ($g[0] -eq "IN") { "Green" } elseif ($ip) { "Yellow" } else { "Red" }
  Say ("  {0,-34} public IP {1}  {2}  {3}" -f $p.Label, $(if ($ip) { $ip } else { "NO INTERNET" }), $g[0], $g[1]) $c
}
$v = @($startIps.Values | Where-Object { $_ })
if ($v.Count -ge 2 -and ($v | Select-Object -Unique).Count -lt $v.Count) { Say "Two phones show the same public IP right now (normal on the same carrier sometimes). The rotator will re-rotate duplicates." Yellow }

if ($Check) {
  if ($tethered.Count -ge 2) {
    Say "Switch test: routing the PC through each phone in turn..." Cyan
    try {
      foreach ($p in $tethered) {
        if (-not $startIps[$p.Serial]) { continue }
        $others = @($startIps.Keys | Where-Object { $_ -ne $p.Serial } | ForEach-Object { $startIps[$_] })
        $r = Switch-PcTo $p $tethered $startIps[$p.Serial] $others
        Say ("  PC via {0,-34}: websites see {1}  switched: {2}" -f $p.Label, $r[1], $r[0]) $(if ($r[0] -ne "NO") { "Green" } else { "Red" })
      }
    } finally { Reset-Adapters }
  }
  $n = $tethered.Count
  if ($n -ge 3) { Say "3+ phones: plenty of time for each phone to reconnect." Green }
  elseif ($n -eq 2) { Say "2 phones: each phone has about one interval to reconnect. If you often see 'No phone with a fresh IP ready yet', use -IntervalSec 27 or add the 3rd phone." Yellow }
  Say "Check finished." Green; exit 0
}

if (-not $KeepIPv6) { foreach ($p in $tethered) { $script:v6off[$p.Alias] = $true; Disable-NetAdapterBinding -Name $p.Alias -ComponentID ms_tcpip6 -ErrorAction SilentlyContinue }; Say "IPv6 off on phone adapters (restored on exit)." DarkGray }

if ($StartAt) {
  $t = [datetime]::ParseExact($StartAt, "HH:mm", $null); if ($t -lt (Get-Date)) { $t = $t.AddDays(1) }
  Say "Waiting until $($t.ToString('dd MMM HH:mm')) ..." Yellow
  while ((Get-Date) -lt $t) { Start-Sleep -Seconds 5 }
}

# ---------- state ----------
# per phone: Phase = active | ready | pending | off | waiting | settling ; Ip ; T0 ; ReadySince ; Retries ; Checked ; OffFor
$st = @{}
$recent = New-Object System.Collections.Generic.List[string]
function Add-Recent($ip) { if ($ip) { $recent.Add($ip); while ($recent.Count -gt $RECENT_MAX) { $recent.RemoveAt(0) } } }
function New-State($ip) {
  if ($ip) { @{ Phase = "ready"; Ip = $ip; T0 = Get-Date; ReadySince = Get-Date; Retries = 0; Checked = $false; OffFor = $OffSeconds; LastHealth = Get-Date; LastRepair = [datetime]::MinValue; PrevIp = $null } }
  else { @{ Phase = "waiting"; Ip = $null; T0 = Get-Date; ReadySince = $null; Retries = 0; Checked = $true; OffFor = $OffSeconds; LastHealth = Get-Date; LastRepair = [datetime]::MinValue; PrevIp = $null } }
}
foreach ($p in $tethered) { $st[$p.Serial] = New-State $startIps[$p.Serial]; if (-not $startIps[$p.Serial]) { Set-RadioOn $p.Serial } }

$phones = $tethered
$activeSerial = $null
$nextSwitch = Get-Date
$lastRefresh = Get-Date
$waitingNoticeShown = $false
$switches = 0
$end = if ($RunMinutes -gt 0) { (Get-Date).AddMinutes($RunMinutes) } else { [datetime]::MaxValue }
function Get-PhoneBySerial($s) { $phones | Where-Object { $_.Serial -eq $s } | Select-Object -First 1 }

Say ("New IP every {0}s across {1} phone(s). Ctrl+C to stop. Log: {2}" -f $IntervalSec, $phones.Count, $log) Cyan

try {
  while ((Get-Date) -lt $end) {
    $now = Get-Date

    # --- refresh phone list every 5 s (plug/unplug, tethering lost) ---
    if (($now - $lastRefresh).TotalSeconds -ge 5) {
      $lastRefresh = $now
      $allNow = @(Get-Phones)
      foreach ($p in $allNow | Where-Object { -not $_.IfIndex }) {
        if (-not $st[$p.Serial]) { $st[$p.Serial] = New-State $null }
        if (($now - $st[$p.Serial].LastRepair).TotalSeconds -ge 20) {
          $st[$p.Serial].LastRepair = $now
          Say "$($p.Label): USB tethering is off -> switching it back on." Yellow
          Invoke-Adb $p.Serial shell svc usb setFunctions rndis | Out-Null
        }
      }
      $newList = @($allNow | Where-Object { $_.IfIndex })
      foreach ($p in $newList) { if (-not $st[$p.Serial]) { Say "Phone added: $($p.Label)" Cyan; $st[$p.Serial] = New-State (Get-IpVia $p.IfIndex 3) } }
      foreach ($s in @($st.Keys)) {
        if (-not ($allNow | Where-Object { $_.Serial -eq $s })) { Say "Phone removed: $($script:labels[$s])" Yellow; $st.Remove($s); if ($activeSerial -eq $s) { $activeSerial = $null; $nextSwitch = $now } }
      }
      foreach ($p in $newList) { if (-not $KeepIPv6 -and -not $script:v6off[$p.Alias]) { $script:v6off[$p.Alias] = $true; Disable-NetAdapterBinding -Name $p.Alias -ComponentID ms_tcpip6 -ErrorAction SilentlyContinue } }
      $phones = $newList
    }

    # --- advance background rotations ---
    foreach ($p in $phones) {
      $x = $st[$p.Serial]; if (-not $x -or $p.Serial -eq $activeSerial) { continue }
      switch ($x.Phase) {
        "pending" {
          if ($now -ge $x.T0) { Set-RadioOff $p.Serial; $x.Phase = "off"; $x.T0 = $now; $x.Checked = ($script:phoneMode[$p.Serial] -ne "data") }
        }
        "off" {
          $el = ($now - $x.T0).TotalSeconds
          if (-not $x.Checked -and $el -ge 2) {
            $x.Checked = $true
            if ((Get-IpVia $p.IfIndex 3) -or (Get-IpVia $p.IfIndex 3)) {
              Say "$($p.Label): mobile-data toggle has no effect -> using airplane mode for this phone." Yellow
              $script:phoneMode[$p.Serial] = "airplane"; Set-RadioOff $p.Serial; $x.T0 = Get-Date; $el = 0
            }
          }
          if ($el -ge $x.OffFor) { Set-RadioOn $p.Serial; $x.Phase = "waiting"; $x.T0 = Get-Date }
        }
        "waiting" {
          $ip = Get-IpVia $p.IfIndex 1.5
          if ($ip) {
            $otherIps = @($st.Keys | Where-Object { $_ -ne $p.Serial } | ForEach-Object { $st[$_].Ip })
            if ($script:phoneMode[$p.Serial] -eq "data" -and $x.PrevIp -and $ip -eq $x.PrevIp) {
              # mobile-data toggle did not give a new IP (dual-SIM phones, sticky carrier session) -> airplane mode from now on
              $script:phoneMode[$p.Serial] = "airplane"; $x.OffFor = $OffSeconds
              Say "$($p.Label): mobile-data toggle keeps the same IP -> using airplane mode for this phone." Yellow
              $x.Phase = "pending"; $x.T0 = Get-Date
            } elseif ($recent.Contains($ip) -or $otherIps -contains $ip) {
              # never reuse a recent IP: keep re-rotating this phone, a bit longer off each time (max 15 s)
              $x.Retries++; $x.OffFor = [Math]::Min(15, $OffSeconds + 3 * $x.Retries); $x.Phase = "pending"; $x.T0 = Get-Date
              Say ("{0}: got a recently used IP {1}, re-rotating" -f $p.Label, $ip) DarkGray
            } else {
              # fresh IP: confirm it is stable for 3 s before offering this phone (phones often re-attach right after airplane mode)
              $x.Phase = "settling"; $x.Ip = $ip; $x.T0 = Get-Date
            }
          } elseif (((Get-Date) - $x.T0).TotalSeconds -gt $ReconnectTimeoutSec) {
            Say "$($p.Label): no internet after $ReconnectTimeoutSec s -> forcing radio on again." Red
            if ($script:phoneMode[$p.Serial] -eq "airplane") { Invoke-Adb $p.Serial shell svc usb setFunctions rndis | Out-Null }
            Set-RadioOn $p.Serial; $x.T0 = Get-Date
            Write-Log "timeout" $p.Label ""
          }
        }
        "settling" {
          if (((Get-Date) - $x.T0).TotalSeconds -ge 3) {
            $ip2 = Get-IpVia $p.IfIndex 2
            if ($ip2 -and $ip2 -eq $x.Ip) {
              $x.Phase = "ready"; $x.ReadySince = Get-Date; $x.Retries = 0; $x.OffFor = $OffSeconds; $x.LastHealth = Get-Date
              Write-Log "ready" $p.Label $x.Ip
            } else { $x.Phase = "waiting"; $x.Ip = $null }   # not stable yet: keep waiting (dedupe/escalation logic re-runs)
          }
        }
        "ready" {
          if (((Get-Date) - $x.LastHealth).TotalSeconds -ge 15) {
            $x.LastHealth = Get-Date
            if (-not (Get-IpVia $p.IfIndex 2)) { Say "$($p.Label): lost internet while waiting -> repairing." Yellow; Set-RadioOn $p.Serial; $x.Phase = "waiting"; $x.T0 = Get-Date; $x.Ip = $null }
          }
        }
      }
    }

    # --- active phone health: if it died, switch now ---
    if ($activeSerial -and $st[$activeSerial] -and ((Get-Date) - $st[$activeSerial].LastHealth).TotalSeconds -ge 5) {
      $st[$activeSerial].LastHealth = Get-Date
      $ap = Get-PhoneBySerial $activeSerial
      if ($ap -and -not (Get-IpVia $ap.IfIndex 2)) { Say "Active phone $($ap.Label) lost internet -> switching now." Red; $nextSwitch = Get-Date }
    }

    # --- switch time ---
    if ((Get-Date) -ge $nextSwitch -or -not $activeSerial) {
      $cands = @($phones | Where-Object { $st[$_.Serial] -and $st[$_.Serial].Phase -eq "ready" -and $_.Serial -ne $activeSerial } | Sort-Object { $st[$_.Serial].ReadySince })
      if ($cands.Count -gt 0) {
        $target = $cands[0]; $tx = $st[$target.Serial]
        $fresh = Get-IpVia $target.IfIndex 2
        if (-not $fresh) { $tx.Phase = "waiting"; $tx.T0 = Get-Date; $tx.Ip = $null; Set-RadioOn $target.Serial; continue }
        $tx.Ip = $fresh
        $otherIps = @($st.Keys | Where-Object { $_ -ne $target.Serial } | ForEach-Object { $st[$_].Ip })
        $r = Switch-PcTo $target $phones $fresh $otherIps
        $prev = $activeSerial
        $activeSerial = $target.Serial; $tx.Phase = "active"; $tx.LastHealth = Get-Date
        Add-Recent $fresh; $switches++
        $g = Get-Geo $fresh
        $c = if ($r[0] -eq "NO") { "Red" } elseif ($g[0] -ne "IN") { "Yellow" } else { "Green" }
        Say ("#{0,-4} PC -> {1,-34} IP {2,-15} {3} {4} | websites see {5} ({6})" -f $switches, $target.Label, $fresh, $g[0], $g[1], $r[1], $r[0]) $c
        Write-Log "switch" $target.Label $fresh $r[1] $r[0]
        if ($prev -and $st[$prev]) { $st[$prev].PrevIp = $st[$prev].Ip; $st[$prev].Phase = "pending"; $st[$prev].T0 = (Get-Date).AddSeconds($GraceSec); $st[$prev].Ip = $null }
        # schedule on a fixed grid so the interval doesn't drift
        $nextSwitch = $nextSwitch.AddSeconds($IntervalSec); if ($nextSwitch -le (Get-Date)) { $nextSwitch = (Get-Date).AddSeconds($IntervalSec) }
        $waitingNoticeShown = $false
      } elseif ($phones.Count -eq 1 -and $activeSerial) {
        # single phone: rotate the active phone itself (internet drops for a few seconds)
        $st[$activeSerial].Phase = "pending"; $st[$activeSerial].T0 = Get-Date; $st[$activeSerial].Ip = $null
        Say "Single phone: rotating it (short drop)..." Yellow
        $activeSerial = $null
        $nextSwitch = (Get-Date).AddSeconds($IntervalSec)
      } else {
        if (-not $waitingNoticeShown) { Say "No phone with a fresh IP ready yet - staying on the current one (no drop), switching as soon as one is ready." DarkYellow; $waitingNoticeShown = $true }
      }
    }

    Start-Sleep -Milliseconds 400
  }
}
finally {
  Reset-Adapters
  Say "Stopped after $switches switches. Network settings restored to Windows defaults." Cyan
}
