@echo off
rem Diagnostics only: lists phones, their adapters and each phone's public IP / country. Changes nothing.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0rotate-ip.ps1" -Check
