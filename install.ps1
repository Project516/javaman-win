# Installs the sdk command for PowerShell, cmd, Git Bash and MSYS2.
# Run from a clone: .\install.ps1
# Or remotely:      irm https://raw.githubusercontent.com/Project516/javaman-win/master/install.ps1 | iex
# A script block keeps variables and the error preference out of the caller's session under iex.
& {
    $ErrorActionPreference = 'Stop'

    foreach ($tool in 'curl.exe', 'tar.exe') {
        if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
            Write-Host "$tool was not found. It ships with Windows 10 1803 and later." -ForegroundColor Red
            return
        }
    }

    $sdkmanDir = if ($env:SDKMAN_DIR) { $env:SDKMAN_DIR } else { Join-Path $HOME '.sdkman' }
    $files = 'bin\sdk', 'bin\sdk.cmd', 'bin\sdk.ps1', 'bin\sdkman-init.sh', 'src\javaman\javaman.psd1', 'src\javaman\javaman.psm1'

    foreach ($dir in 'bin', 'src\javaman', 'candidates', 'tmp', 'var', 'etc') {
        New-Item -ItemType Directory -Force -Path (Join-Path $sdkmanDir $dir) | Out-Null
    }
    foreach ($file in $files) {
        $dest = Join-Path $sdkmanDir $file
        if ($PSScriptRoot -and (Test-Path (Join-Path $PSScriptRoot $file))) {
            $src = Join-Path $PSScriptRoot $file
            if ((Resolve-Path $src).Path -ne [IO.Path]::GetFullPath($dest)) { Copy-Item $src $dest -Force }
        }
        else {
            & curl.exe --fail --silent --location --output $dest "https://raw.githubusercontent.com/Project516/javaman-win/master/$($file.Replace('\', '/'))"
            if ($LASTEXITCODE -ne 0) { throw "Download of $file failed." }
            # Git stores sdk.cmd with LF endings; cmd.exe expects CRLF.
            if ($file -like '*.cmd') { [IO.File]::WriteAllText($dest, ([IO.File]::ReadAllText($dest) -replace '\r?\n', "`r`n")) }
        }
    }
    $config = Join-Path $sdkmanDir 'etc\config'
    if (-not (Test-Path $config)) { [IO.File]::WriteAllText($config, "sdkman_auto_answer=false`r`n") }

    $bin = Join-Path $sdkmanDir 'bin'
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    try {
        $entries = @(([string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')) -split ';' | Where-Object { $_ })
        if ($entries -notcontains $bin) { $key.SetValue('Path', ((@($bin) + $entries) -join ';'), 'ExpandString') }
    }
    finally { $key.Close() }
    # Also broadcasts WM_SETTINGCHANGE so new terminals see the PATH change.
    [Environment]::SetEnvironmentVariable('SDKMAN_DIR', $sdkmanDir, 'User')

    Write-Host "`njavaman-win is installed in $sdkmanDir." -ForegroundColor Green
    Write-Host 'Open a new terminal and run:'
    Write-Host '  sdk install java'
    $policy = Get-ExecutionPolicy
    if ($policy -eq 'Restricted' -or $policy -eq 'AllSigned') {
        Write-Host "`nPowerShell's execution policy is $policy, which blocks sdk inside PowerShell. To allow it, run:" -ForegroundColor Yellow
        Write-Host '  Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser'
    }
    Write-Host "`nMSYS2 does not inherit the Windows PATH by default. Add this line to ~/.bashrc there:"
    Write-Host '  source "$(cygpath "$SDKMAN_DIR")/bin/sdkman-init.sh"'
}
