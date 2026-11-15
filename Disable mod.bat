@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0CorruptronLoot.ps1" -Action Disable
if exist "%~dp0probe\corruptronprobe" powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0CorruptronLoot.ps1" -Action Disable -Name corruptronprobe
pause
