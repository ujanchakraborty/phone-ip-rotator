@echo off
rem Resets phone adapters' route metrics and IPv6 to Windows defaults (use if the rotator window was closed instead of Ctrl+C).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0rotate-ip.ps1" -Restore
