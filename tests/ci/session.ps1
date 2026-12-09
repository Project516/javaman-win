# sdk use changes this session only, and uninstalling the default cleans the user environment.
$ErrorActionPreference = 'Stop'
sdk use maven 3.9.8
if (-not ((mvn -v | Out-String) -match 'Apache Maven 3.9.8')) { throw 'mvn did not switch' }
sdk uninstall maven 3.9.9
if (Test-Path "$env:SDKMAN_DIR\candidates\maven\current") { throw 'current link left behind' }
if ([Environment]::GetEnvironmentVariable('MAVEN_HOME', 'User')) { throw 'MAVEN_HOME still set' }
if ([Environment]::GetEnvironmentVariable('Path', 'User') -like '*maven*') { throw 'maven left in user PATH' }
