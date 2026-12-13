# AI setup prompt

Paste everything inside the box below into an AI coding agent that can run commands on your Windows PC (Claude Code, Codex CLI, Cursor, Windsurf, GitHub Copilot agent mode, Gemini CLI, or similar). It downloads, installs, sets up and tests Phone IP Rotator for you, and asks you before changing anything important.

Do the phone steps first (Developer options, USB debugging, USB tethering). They're in the [README](README.md#2-phone-setup-every-phone). An AI can't tap your phone screen for you.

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
