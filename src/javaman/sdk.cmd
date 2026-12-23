@echo off
rem cmd entry point. sdk.ps1 writes the environment changes to SDKMAN_ENV_FILE, and running that file here applies them to this window.
setlocal DisableDelayedExpansion
rem Windows PowerShell cannot load its own modules with the module path that PowerShell 7 leaves behind.
set "PSModulePath="
set "SDKMAN_ENV_FILE=%TEMP%\sdkman-%RANDOM%-%RANDOM%.cmd"
rem cmd reads a batch file by byte offset while it runs, and selfupdate can replace this one, so nothing may follow the next line.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\bin\sdk.ps1" %* && (endlocal & (if exist "%SDKMAN_ENV_FILE%" call "%SDKMAN_ENV_FILE%" & del "%SDKMAN_ENV_FILE%") & exit /b 0) || (endlocal & (if exist "%SDKMAN_ENV_FILE%" call "%SDKMAN_ENV_FILE%" & del "%SDKMAN_ENV_FILE%") & exit /b 1)
