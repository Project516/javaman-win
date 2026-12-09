@echo off
rem The defaults reach a new cmd window, and sdk default switches the window that is already open.
"%JAVA_HOME%\bin\java" -version || exit /b 1
call mvn -v | findstr /c:"Apache Maven 3.9.8" || exit /b 1
call sdk default maven 3.9.9 || exit /b 1
call mvn -v | findstr /c:"Apache Maven 3.9.9" || exit /b 1
rem Through the shim, sdk use changes the default.
call sdk use maven 3.9.8 || exit /b 1
call mvn -v | findstr /c:"Apache Maven 3.9.8" || exit /b 1
call sdk default maven 3.9.9 || exit /b 1
set JAVAMAN_SOURCE=file:///%CD:\=/%
call sdk selfupdate | findstr /c:"No update available" || exit /b 1
exit /b 0
