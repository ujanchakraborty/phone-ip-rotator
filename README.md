<div align="center">

# 📱 Phone IP Rotator

### Free mobile IP rotator for Windows: a new public IP every 25 seconds from your own Android phones, with zero internet downtime

[![Windows 10/11](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D6?logo=windows&logoColor=white)](#requirements)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?logo=powershell&logoColor=white)](rotate-ip.ps1)
[![Android](https://img.shields.io/badge/Android-no%20root-3DDC84?logo=android&logoColor=white)](#2-phone-setup-every-phone)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![AI setup](https://img.shields.io/badge/Setup-AI%20agent%20ready-8A2BE2)](#1-quick-setup-with-an-ai-agent-recommended)

**Turn 2 or 3 USB-tethered Android phones into your own rotating 4G/5G mobile proxy on Windows.**<br>
No root · No phone app · No paid proxy · No dropped connection · Works with Jio, Airtel, Vi and any carrier worldwide

[Quick setup with AI](#1-quick-setup-with-an-ai-agent-recommended) · [Manual setup](#3-manual-setup) · [How it works](#how-it-works) · [FAQ](#faq) · [Troubleshooting](#troubleshooting)

</div>

---

## What is Phone IP Rotator?

**Phone IP Rotator** is a free, open-source PowerShell script that **changes your PC's public IP address automatically every 25 seconds** using the mobile data of Android phones connected by USB tethering. It controls the phones over **ADB** (Android Debug Bridge): while one phone carries your traffic, the others switch mobile data off and on in the background to get a **fresh carrier IP**. Windows then switches to the next phone instantly, so **your internet never drops**.

It's a do-it-yourself **mobile proxy / 4G proxy / 5G proxy** that runs on hardware you already own: residential-grade mobile carrier IPs, rotated on a timer, for free.

### Features

- 🔄 **Automatic IP rotation** every 25 s (configurable), with a fresh IP on every switch
- ⚡ **Zero downtime**: the phone carrying your traffic is never switched off; switching is instant
- 🚫 **No repeated IPs**: rejects any of the last 12 IPs and any IP another phone holds (important with two SIMs on the same carrier)
- 📱 **No root, no app**: uses only ADB and the built-in USB tethering
- 🩹 **Self-healing**: re-enables tethering, forces data back on, falls back to airplane mode, handles phones unplugged and replugged live
- ✅ **Verified switches**: checks that websites really see the new phone's IP after every switch
- 📊 **CSV log** of every rotation: time, phone, IP, country, carrier
- 🤖 **AI-agent ready**: one copy-paste prompt sets it all up and tests it for you
- 🧹 **Clean exit**: Ctrl+C restores Windows network settings

### Good uses

- Testing how **your own website, app or API** handles rate limits, geo rules and many different visitor IPs
- QA and load testing from real mobile carrier networks
- Privacy: not keeping one long-lived IP while you browse
- Research and data collection where the site's terms allow it

> ⚠️ **Use it responsibly.** Rotating IPs doesn't give you permission to break a website's terms, get around bans, vote multiple times, create fake accounts or spam. You're responsible for how you use it.

---

## Requirements

| You need | Notes |
|---|---|
| **Windows 10 or 11** PC | PowerShell 5.1 is built in. Admin rights (Windows asks once per run) |
| **2 or 3 Android phones** | Any brand. 1 phone also works, but the internet drops a few seconds on each rotation |
| A **SIM with mobile data** in each phone | 4G or 5G. Same carrier is fine (e.g. two Jio + one Airtel) |
| **Data USB cables** | Charge-only cables won't work. For 3 phones, use a powered USB hub or 3 ports |
| **ADB** | Free. Installed in one command (`winget install Google.PlatformTools`) |

---

## Setup

Do the phone setup on every phone first, then pick **AI setup** (easiest) or **manual setup**.

### 1. Quick setup with an AI agent (recommended)

Most people today have an AI coding agent: **Claude Code, OpenAI Codex CLI, Cursor, Windsurf, GitHub Copilot (agent mode), Gemini CLI** or similar. Let it do the whole PC side for you:

1. Do the [phone setup](#2-phone-setup-every-phone) below and plug the phones in.
2. Open your AI agent on the Windows PC.
3. Copy the prompt below (click the copy icon in the top-right corner of the box) and paste it in.
4. Approve the Windows admin prompts when they appear. The agent downloads the code, installs ADB, checks every phone, runs a 4-minute test and tells you the results.

```text
Please set up and test Phone IP Rotator on this Windows PC for me.
Repo: https://github.com/ujanchakraborty/phone-ip-rotator

What it is: a PowerShell script (rotate-ip.ps1) that gives this PC a new public IP every 25 seconds without the internet dropping. It uses 2 or 3 Android phones plugged in by USB with USB tethering on. One phone carries traffic while the others get fresh IPs in the background over ADB (mobile data off and on). Every 25 s it switches Windows to a ready phone by changing route metrics, checks that websites see the new IP, and then rotates the phone it left. No root and no phone app are needed.

I've already done this on every phone: Developer options on, USB debugging ON (on Xiaomi/Redmi/Poco also "USB debugging (Security settings)"), USB tethering ON, mobile data ON, phone Wi-Fi OFF, and they're plugged in.

Please do this:
1. Get the code: if git is installed, run "git clone https://github.com/ujanchakraborty/phone-ip-rotator" in my Downloads folder. Otherwise download https://github.com/ujanchakraborty/phone-ip-rotator/archive/refs/heads/main.zip and unzip it there. Read README.md and rotate-ip.ps1 first, so you know what they do.
2. Install ADB if it's missing: winget install Google.PlatformTools
3. Run "adb devices". If a phone shows "unauthorized", tell me to unlock it and tap Allow, then check again. Every phone must show "device".
4. Check that Windows has a separate network adapter for each phone (Get-NetAdapter). If one is missing, tell me which phone needs USB tethering turned on.
5. If this PC's own Wi-Fi or Ethernet is connected, ask me before disconnecting it. Don't change any other system settings.
6. Run the diagnostics: rotate-ip.ps1 -Check (it opens an admin window, and I'll approve the Windows prompt). Confirm that each phone is mapped to its own adapter, shows its own public IP and country, and shows "switched: yes" in the switch test. The country is shown yellow if it isn't IN (India); that's only a colour, it still works. If the mapping fails, fix the adapter-detection or serial-matching functions for this PC and explain what you changed.
7. Run a test: rotate-ip.ps1 -RunMinutes 4. Then read ip-log.csv (the "switch" rows) and report:
   - the number of switches, and the time between switches (it should be about 25 s)
   - whether every switch IP was different (no repeats)
   - whether pc_switched was "yes" or "yes*" on every row, and whether the phone changed on every switch (it should never stay on one phone)
   - whether any phone had "timeout" rows, or the window showed "No phone with a fresh IP ready yet" often
   While the test runs, also run "ping -t 1.1.1.1" in another window for the 4 minutes and tell me how many pings were lost. Almost none should be, because the internet must not drop.
   If something is wrong (pc_switched "NO", repeated IPs, a phone whose "svc data" toggle does nothing, frequent timeouts), find the cause and fix it before you say it works. If a 2-phone setup can't keep up at 25 s, tell me and suggest -IntervalSec 27.
8. After the test, check that the route metrics went back to automatic (Get-NetIPInterface). If not, run "Reset Network.bat".
9. At the end, tell me how to start it myself (Start IP Rotator.bat, stop with Ctrl+C) and how to change the interval.

Don't install anything else without asking me.
```

The same prompt is also in [`AI-SETUP-PROMPT.md`](AI-SETUP-PROMPT.md).

### 2. Phone setup (every phone)

1. **Settings → About phone →** tap **Build number** 7 times until "You are now a developer" appears.<br>
   (Xiaomi / Redmi / Poco: tap **OS version**. Realme / Oppo / OnePlus: tap **Version**.)
2. **Settings → Developer options →** turn on **USB debugging**.<br>
   Xiaomi / Redmi / Poco: also turn on **USB debugging (Security settings)**, or mobile data can't be toggled.
3. Plug the phone into the PC with a **data** cable, then tap **Allow** on the phone (tick **Always allow from this computer**).
4. **Settings → Hotspot & tethering →** turn on **USB tethering**.
5. Turn **mobile data ON** and **Wi-Fi OFF** on the phone. Keep phones charging and somewhere cool.

### 3. Manual setup

1. **Download** the code: click **Code → Download ZIP** at the top of this page and unzip it, or run:
   ```powershell
   git clone https://github.com/ujanchakraborty/phone-ip-rotator
   ```
2. **Install ADB:**
   ```powershell
   winget install Google.PlatformTools
   ```
3. **Disconnect the PC's own Wi-Fi / Ethernet**, so no traffic bypasses the phones.
4. **Double-click `Check Phones.bat`** and approve the Windows prompt. Every phone should show an adapter, a public IP, and `switched: yes`.
5. **Double-click `Start IP Rotator.bat`.** Your IP now changes every 25 s. Press **Ctrl+C** to stop. Windows network settings are restored automatically.

Done. If you closed the window with the ✕ instead of Ctrl+C, double-click `Reset Network.bat`.

---

## How it works

```
 ┌──────────── Windows PC ────────────┐
 │  all traffic ──► ACTIVE phone ───────────► internet (IP #1)
 │                  READY phone  (fresh IP #2, waiting)
 │                  ROTATING phone (data off → on, getting IP #3)
 └────────────────────────────────────┘
   every 25 s:  READY → ACTIVE,  old ACTIVE → ROTATING,  ROTATING → READY
```

- **Active** phone: carries all PC traffic.
- **Ready** phone(s): already reconnected with a fresh, never-used IP, waiting their turn.
- **Rotating** phone(s): getting a new IP in the background (mobile data off → on over ADB).
- Every 25 s the PC switches instantly to the ready phone that has waited longest (by changing Windows route metrics), **verifies** websites now see that phone's IP, then rotates the phone it just left.
- If no phone is ready yet, the PC stays where it is (no drop) and switches the moment one is.
- With 3 phones each phone has ~50 s to reconnect (comfortable). With 2 phones, ~25 s (usually fine; use `-IntervalSec 27` if you often see "No phone with a fresh IP ready yet").

---

## Files

| File | What it does |
|---|---|
| [`rotate-ip.ps1`](rotate-ip.ps1) | The script (all the logic) |
| `Check Phones.bat` | Diagnostics + switch test: phones, their Windows adapters, each phone's public IP and country, and whether the PC really switches to each phone |
| `Start IP Rotator.bat` | Starts rotating (new IP every 25 s). Stop with **Ctrl+C** |
| `Reset Network.bat` | Restores Windows network defaults if the window was closed instead of Ctrl+C |
| [`AI-SETUP-PROMPT.md`](AI-SETUP-PROMPT.md) | Copy-paste prompt for AI agents |
| `ip-log.csv` | Created on first run: every switch / ready / timeout with time, phone, IP, country, carrier. Never committed (in `.gitignore`) |

The .bat files open an **admin** window (Windows asks permission), because switching traffic between phones changes route priorities.

## Options

```powershell
.\rotate-ip.ps1 -IntervalSec 27       # seconds between rotations (default 25)
.\rotate-ip.ps1 -Mode airplane        # airplane mode instead of the mobile-data toggle, for all phones
.\rotate-ip.ps1 -RunMinutes 30        # stop after 30 minutes
.\rotate-ip.ps1 -StartAt 22:00        # start at 22:00
.\rotate-ip.ps1 -KeepIPv6             # keep IPv6 on (default: off on phone adapters while running, so sites see the rotating IPv4)
.\rotate-ip.ps1 -Check                # diagnostics + switch test only
.\rotate-ip.ps1 -Restore              # reset Windows network settings
```

## Self-healing

- Mobile-data toggle has no effect on a phone (e.g. Xiaomi without the security setting) → that phone switches to airplane mode automatically.
- Phone loses internet → data forced back on. Active phone dies → instant switch to a ready phone.
- USB tethering switches off → re-enabled over ADB. Phone unplugged / replugged → handled live.

---

## FAQ

<details>
<summary><b>How do I change my IP address automatically on Windows?</b></summary>

Connect 2–3 Android phones with USB tethering, install ADB, and run `Start IP Rotator.bat`. Your public IP changes every 25 seconds without dropping the connection. See [Setup](#setup).
</details>

<details>
<summary><b>Do I need to root my phone?</b></summary>

No. It only uses USB debugging (ADB) and Android's built-in USB tethering. Nothing is installed on the phone.
</details>

<details>
<summary><b>Will my internet disconnect during rotation?</b></summary>

Not with 2 or more phones. The phone carrying your traffic is never switched off; the PC moves to an already-reconnected phone first. Connections that were open on the old phone reconnect on the new IP, which browsers and apps do automatically. With 1 phone, you'll lose internet for a few seconds on each rotation.
</details>

<details>
<summary><b>Does it work with Jio, Airtel, Vi, BSNL, or carriers outside India?</b></summary>

Yes, any carrier that gives a new IP when mobile data reconnects, which is nearly all of them. Two phones on the same carrier work too; the script rejects duplicate IPs. The country is shown in yellow if it isn't India (IN), but that's only a colour.
</details>

<details>
<summary><b>Is this a mobile proxy? How is it different from paid 4G/5G proxies?</b></summary>

It does the same job as a rotating mobile proxy, real carrier IPs on a timer, but on your own phones and SIMs, for free. Your whole PC uses the rotating connection, with no proxy settings in each app.
</details>

<details>
<summary><b>Can I rotate faster than 25 seconds?</b></summary>

Yes, with `-IntervalSec`, but each phone needs time to reconnect. With 3 phones, ~20 s is about the lower limit; with 2 phones, keep it at 25–30 s.
</details>

<details>
<summary><b>Does it work on Mac or Linux, or with iPhones?</b></summary>

Not right now: it's built on Windows routing and PowerShell, and iPhones don't support ADB. Pull requests are welcome.
</details>

<details>
<summary><b>What data leaves my PC?</b></summary>

To check each phone's public IP, the script calls `checkip.amazonaws.com`, and to show country and carrier it calls `ipinfo.io` (cached per IP block). Nothing else is sent anywhere. The log stays on your PC.
</details>

---

## Troubleshooting

| Problem | Fix |
|---|---|
| Phone shows `unauthorized` | Unlock the phone and tap **Allow** on the USB debugging prompt |
| Phone not listed at all | Use a **data** cable, try another port, and re-check USB debugging |
| No adapter for a phone | Turn **USB tethering** on again on that phone |
| `switched: NO` | Disconnect the PC's own Wi-Fi/Ethernet, then run `Check Phones.bat` again |
| Mobile data never turns off (Xiaomi / Redmi / Poco) | Turn on **USB debugging (Security settings)**, or use `-Mode airplane` |
| "No phone with a fresh IP ready yet" often | Add a third phone, or use `-IntervalSec 27` or higher |
| Internet broken after closing the window | Double-click `Reset Network.bat` |
| Phones get hot | Expected: each reconnects every ~50–75 s. Keep them charging, out of covers, near a fan |

`switched: yes*` in the log means the carrier's NAT showed a different IP from the same carrier pool. The switch still happened.

---

## Contributing

Issues and pull requests are welcome, especially for macOS/Linux support, more phone brands, and faster reconnects. If this saved you money on mobile proxies, please ⭐ **star the repo** so others can find it.

## License

[MIT](LICENSE). Free for personal and commercial use.

<sub>Keywords: IP rotator, rotate IP address, change IP automatically, auto IP changer Windows, mobile proxy, 4G proxy, 5G proxy, rotating proxy, DIY mobile proxy, Android USB tethering, ADB mobile data toggle, IP rotation script, PowerShell, Jio, Airtel, Vi, residential IP, carrier IP, airplane mode IP change.</sub>
