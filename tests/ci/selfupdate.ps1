# selfupdate from this checkout replaces a file that changed.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$env:JAVAMAN_SOURCE = 'file:///' + ($root -replace '\\', '/')
Add-Content "$root\src\javaman\javaman.psm1" '# selfupdate test'
$out = sdk selfupdate 6>&1 | Out-String
$out
if ($out -notmatch 'Updated: src\\javaman\\javaman.psm1') { throw 'expected an update' }
