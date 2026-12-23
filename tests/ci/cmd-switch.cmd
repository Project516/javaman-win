@echo off
rem The defaults reach a new cmd window, and sdk default switches the window that is already open.
"%JAVA_HOME%\bin\java" -version || exit /b 1
call mvn -v | findstr /c:"Apache Maven 3.9.8" || exit /b 1
call sdk default maven 3.9.9 || exit /b 1
call mvn -v | findstr /c:"Apache Maven 3.9.9" || exit /b 1
rem sdk use changes this window only, and keeps PATH entries with a percent sign or a character outside the code page.
chcp 65001 >nul
set "ODD=C:\café-日本"
chcp 437 >nul
set "PATH=%PATH%;%ODD%;C:\100%%done"
call sdk use maven 3.9.8 || exit /b 1
call mvn -v | findstr /c:"Apache Maven 3.9.8" || exit /b 1
chcp | findstr 437 || exit /b 1
setlocal EnableDelayedExpansion
if "!PATH:%ODD%=!"=="!PATH!" exit /b 1
endlocal
set PATH | findstr /l /c:"100%%done" || exit /b 1
if defined SDKMAN_ENV_FILE exit /b 1
if exist "%TEMP%\sdkman-*.cmd" exit /b 1
call :default_is_399 || exit /b 1
call sdk use maven 3.9.9 || exit /b 1
rem sdk env does the same, and sdk env clear undoes it.
mkdir "%TEMP%\cmdproj" || exit /b 1
pushd "%TEMP%\cmdproj"
echo maven=3.9.8>.sdkmanrc
call sdk env || exit /b 1
call mvn -v | findstr /c:"Apache Maven 3.9.8" || exit /b 1
call :default_is_399 || exit /b 1
call sdk env clear || exit /b 1
if defined SDKMAN_ENV exit /b 1
call mvn -v | findstr /c:"Apache Maven 3.9.9" || exit /b 1
popd
set JAVAMAN_SOURCE=file:///%CD:\=/%
call sdk selfupdate | findstr /c:"No update available" || exit /b 1
exit /b 0

:default_is_399
powershell -NoProfile -c "(Get-Item $env:SDKMAN_DIR\candidates\maven\current).Target" | findstr /e /c:"3.9.9"
exit /b %errorlevel%
