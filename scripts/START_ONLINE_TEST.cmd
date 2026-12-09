@echo off
echo This downloads the dataset, runs ALL four compiled programs, and plots NEW results.
echo Build code\ImageBlurCUDA.sln in Release/x64 first. CUDA and MPI must work on this computer.
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0Download_Dataset.ps1" -RunBenchmark
if errorlevel 1 echo ONLINE TEST STOPPED. Read the error above; completed files are retained.
pause
