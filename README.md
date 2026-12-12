# Phone IP Rotator

New public IP every **25 seconds**, without the internet dropping, using 2 or 3 USB-tethered Android phones.
Works with phones on the same carrier too (for example two Jio + one Airtel).

## How it works
- **Active** phone: carries all PC traffic.
- **Ready** phone(s): already reconnected with a fresh, never-used IP, waiting.
- **Rotating** phone(s): getting a new IP in the background (mobile data off → on).
- Every 25 s the PC switches instantly to the ready phone that has waited longest, **verifies** websites now see that phone's IP, then rotates the phone it just left.
- The phone carrying your traffic is **never** switched off, so the internet doesn't drop. If no phone is ready yet, the PC stays where it is and switches the moment one is.
- An IP is never reused: if a phone comes back with one of the last 12 IPs, or with another phone's current IP (common with two Jio SIMs), it re-rotates.
- With 3 phones each phone has ~50 s to reconnect (comfortable). With 2 phones ~25 s (usually fine; use 27 s if you often see "No phone with a fresh IP ready yet").

## Files
| File | What it does |
|---|---|
| `rotate-ip.ps1` | The script (all logic) |
| `Check Phones.bat` | Diagnostics + switch test: phones, their Windows adapters, each phone's IP/country, and whether the PC really switches to each phone |
| `Start IP Rotator.bat` | Starts rotating (new IP every 25 s). Stop with **Ctrl+C** |
| `Reset Network.bat` | Restores Windows network defaults if the window was closed instead of Ctrl+C |
| `ip-log.csv` | Created on first run: every switch / ready / timeout with time, phone, IP, country, carrier, what websites saw |

The .bat files open an **admin** window (Windows asks permission), because switching traffic between phones changes route priorities.

## Phone setup (each phone, Android only)
1. Settings → About phone → tap **Build number** 7 times (Xiaomi: "OS version", Realme/Oppo: "Version").
2. Developer options → **USB debugging** ON. Xiaomi/Redmi/Poco: also **USB debugging (Security settings)** ON.
3. Plug in with a **data** USB cable → tap **Allow** (tick "Always allow from this computer").
4. Settings → Hotspot & tethering → **USB tethering** ON.
5. Mobile data ON, phone Wi-Fi OFF. Keep phones charging and cool.

## PC setup
1. Install ADB: `winget install Google.PlatformTools`
2. Disconnect the PC's own Wi-Fi/Ethernet so nothing bypasses the phones.
3. For 3 phones, use a powered USB hub or 3 separate USB ports.
4. Run `Check Phones.bat`: every phone should show an adapter, an IP marked `IN`, and `switched: yes`.

## Options
```
.\rotate-ip.ps1 -IntervalSec 27       # interval in seconds (default 25)
.\rotate-ip.ps1 -Mode airplane        # airplane mode instead of mobile-data toggle for all phones
.\rotate-ip.ps1 -RunMinutes 30        # stop after 30 minutes
.\rotate-ip.ps1 -StartAt 22:00        # start at 22:00
.\rotate-ip.ps1 -KeepIPv6             # leave IPv6 on (default: off on phone adapters while running, so sites see the rotating IPv4)
```

## Self-healing
- Mobile-data toggle has no effect on a phone (e.g. Xiaomi without the security setting) → that phone switches to airplane mode automatically.
- Phone loses internet → data forced back on. Active phone dies → instant switch to a ready phone.
- USB tethering switches off → re-enabled over ADB. Phone unplugged/replugged → handled live.

## Good to know
- Connections open on a phone break when that phone is rotated (browsers and apps reconnect automatically on the new IP).
- `switched: yes*` in the log means the carrier's NAT showed a different IP from the same carrier pool. The switch still happened.
- Each phone reconnects to the network roughly every 50–75 s while this runs, so expect more battery drain and heat. Keep the phones charging.
