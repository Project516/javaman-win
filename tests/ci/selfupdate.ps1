# selfupdate from this checkout replaces files that changed.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$env:JAVAMAN_SOURCE = 'file:///' + ($root -replace '\\', '/')

# cmd keeps reading a batch file while selfupdate replaces it, so nothing but the update message may show up.
function Update-FromCmd([string]$File, [string]$Prefix) {
    $out = (cmd.exe /d /c "${Prefix}sdk selfupdate 2>&1" | Out-String).Trim()
    $out
    if ($LASTEXITCODE -ne 0 -or $out -ne "Updated: $File") { throw "expected only an update of $File" }
}
$old = (Invoke-WebRequest 'https://raw.githubusercontent.com/Project516/javaman-win/v0.1.0/bin/sdk.cmd').Content -replace '\r?\n', "`r`n"
[IO.File]::WriteAllText("$env:SDKMAN_DIR\bin\sdk.cmd", $old)
# The v0.1.0 shim does not clear the module path that this PowerShell 7 session passes on.
Update-FromCmd 'bin\sdk.cmd' 'set "PSModulePath=" & '
$shim = "$root\src\javaman\sdk.cmd"
[IO.File]::WriteAllText($shim, "rem selfupdate test`r`n" + [IO.File]::ReadAllText($shim))
Update-FromCmd 'src\javaman\sdk.cmd'
$out = & "$env:ProgramFiles\Git\bin\bash.exe" -c 'sdk selfupdate' | Out-String
if ($out -notmatch 'No update available') { throw "Git Bash from PowerShell 7: $out" }

Add-Content "$root\src\javaman\javaman.psm1" '# selfupdate test'
$out = sdk selfupdate 6>&1 | Out-String
$out
if ($out -notmatch 'Updated: src\\javaman\\javaman.psm1') { throw 'expected an update' }
