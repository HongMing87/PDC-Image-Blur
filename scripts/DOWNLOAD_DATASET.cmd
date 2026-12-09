@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Download_Dataset.ps1"
if errorlevel 1 echo DOWNLOAD STOPPED. Keep this window's error message. Run again to reuse verified parts.
pause
