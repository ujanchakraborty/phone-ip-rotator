@echo off
rem New IP every 25 s across all connected phones. Opens an admin window - approve the Windows prompt. Stop with Ctrl+C.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0rotate-ip.ps1" %*
