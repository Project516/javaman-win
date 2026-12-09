# Installs through iex, as the one-line install does, but from this checkout.
$ErrorActionPreference = 'Stop'
$docs = [Environment]::GetFolderPath('MyDocuments')
New-Item -ItemType Directory -Force "$docs\WindowsPowerShell" | Out-Null
# Windows PowerShell 5.1 writes UTF-16 with Out-File; the installer must keep that profile readable.
'# existing utf-16 profile' | Out-File "$docs\WindowsPowerShell\profile.ps1"
$env:JAVAMAN_SOURCE = 'file:///' + ((Resolve-Path "$PSScriptRoot\..\..").Path -replace '\\', '/')

$ErrorActionPreference = 'Continue'
Get-Content "$PSScriptRoot\..\..\install.ps1" -Raw | Invoke-Expression
if ($ErrorActionPreference -ne 'Continue') { throw "installer leaked ErrorActionPreference=$ErrorActionPreference" }
if (Get-Variable files -ErrorAction SilentlyContinue) { throw 'installer leaked $files' }
$ErrorActionPreference = 'Stop'

foreach ($f in "$docs\WindowsPowerShell\profile.ps1", "$docs\PowerShell\profile.ps1", "$HOME\.bashrc") {
    if ((Get-Content $f -Raw) -notlike '*sdkman-init*') { throw "no hook in $f" }
}
if ((Get-Content "$docs\WindowsPowerShell\profile.ps1" -Raw) -notlike '*existing utf-16 profile*') { throw 'existing profile text lost' }
Set-Content "$HOME\.sdkman\etc\config" 'sdkman_auto_answer=true'
