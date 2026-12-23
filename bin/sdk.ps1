# PowerShell runs this in-process, so `sdk use` changes the current session.
# Typed parameters keep "8.10" as text.
param([string]$Command, [string]$A1, [string]$A2, [string]$A3)
$envFile = $env:SDKMAN_ENV_FILE
if ($envFile) {
    Remove-Item env:SDKMAN_ENV_FILE
    $before = @{}
    Get-ChildItem env: | ForEach-Object { $before[$_.Name] = $_.Value }
}
Import-Module (Join-Path $PSScriptRoot '../src/javaman/javaman.psd1')
javaman\sdk $Command $A1 $A2 $A3
if ($envFile) {
    # A batch file that cmd runs afterwards, because a child process cannot change the environment of its parent.
    $names = @($before.Keys) + @(Get-ChildItem env: | ForEach-Object { $_.Name }) |
        Where-Object { $_ -eq 'PATH' -or $_ -eq 'SDKMAN_ENV' -or $_ -like '*_HOME' } | Sort-Object -Unique
    $lines = @(foreach ($name in $names) {
        $value = [Environment]::GetEnvironmentVariable($name)
        if ($value -cne $before[$name]) { '@set "' + $name + '=' + "$value".Replace('%', '%%') + '"' }
    })
    if ($lines.Count -gt 0) {
        # cmd decodes batch files with the console code page, which may lack characters that are in PATH.
        if ("$lines" -match '[^\x00-\x7F]') { $lines = @('@chcp 65001 >nul') + $lines + "@chcp $([Console]::OutputEncoding.CodePage) >nul" }
        [IO.File]::WriteAllText($envFile, ($lines -join "`r`n") + "`r`n")
    }
}
exit $LASTEXITCODE
