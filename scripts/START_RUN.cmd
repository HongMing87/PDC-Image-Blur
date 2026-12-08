@echo off
cd /d "%~dp0"
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0Run_Benchmark.ps1"
if errorlevel 1 (
  echo TEST STOPPED. Send the complete error. Completed jobs are saved; run this again to resume.
) else (
  echo Finished. Keep all results before leaving the test computer.
)
pause
