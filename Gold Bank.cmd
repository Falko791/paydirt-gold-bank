@echo off
rem Opens the Gold Bank window. It is the readable script src\GoldBank.ps1, nothing is installed.
start "" powershell.exe -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0src\GoldBank.ps1"
