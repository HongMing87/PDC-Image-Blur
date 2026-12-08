@echo off
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Restore_Dataset.ps1"
if errorlevel 1 echo Restoration failed. Keep all archive parts and read the error above.
pause
