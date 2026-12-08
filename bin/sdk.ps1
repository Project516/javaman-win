# PowerShell runs this in-process, so `sdk use` changes the current session.
# Typed parameters keep "8.10" as text.
param([string]$Command, [string]$A1, [string]$A2, [string]$A3)
Import-Module (Join-Path $PSScriptRoot '..\src\javaman\javaman.psd1')
javaman\sdk $Command $A1 $A2 $A3
exit $LASTEXITCODE
