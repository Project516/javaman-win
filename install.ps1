# Installs or updates the sdk command for PowerShell, cmd, Git Bash and MSYS2.
# Run from a clone: .\install.ps1
# Or remotely:      irm https://raw.githubusercontent.com/Project516/javaman-win/master/install.ps1 | iex
# Set JAVAMAN_SOURCE to install from another base URL, for example a file:// URL to a clone.
param([switch]$Update)

# A script block keeps variables and the error preference out of the caller's session under iex.
& {
    $ErrorActionPreference = 'Stop'

    foreach ($tool in 'curl.exe', 'tar.exe') {
        if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
            Write-Host "$tool was not found. It ships with Windows 10 1803 and later." -ForegroundColor Red
            return
        }
    }

    $source = if ($env:JAVAMAN_SOURCE) { $env:JAVAMAN_SOURCE } else { 'https://raw.githubusercontent.com/Project516/javaman-win/master' }
    $sdkmanDir = if ($env:SDKMAN_DIR) { $env:SDKMAN_DIR } else { Join-Path $HOME '.sdkman' }
    $fresh = -not (Test-Path (Join-Path $sdkmanDir 'bin\sdk.ps1'))
    $files = 'bin\sdk', 'bin\sdk.cmd', 'bin\sdk.ps1', 'bin\sdkman-init.ps1', 'bin\sdkman-init.sh', 'src\javaman\javaman.psd1', 'src\javaman\javaman.psm1'

    foreach ($dir in 'bin', 'src\javaman', 'candidates', 'tmp', 'var', 'etc') {
        New-Item -ItemType Directory -Force -Path (Join-Path $sdkmanDir $dir) | Out-Null
    }

    # Write only files that changed, so selfupdate never rewrites sdk.cmd while cmd.exe is reading it.
    $changed = @()
    foreach ($file in $files) {
        $dest = Join-Path $sdkmanDir $file
        $new = "$dest.new"
        $local = if ($PSScriptRoot) { Join-Path $PSScriptRoot $file }
        if ($local -and (Test-Path $local)) {
            if ((Resolve-Path $local).Path -eq [IO.Path]::GetFullPath($dest)) { continue }
            Copy-Item $local $new -Force
        }
        else {
            & curl.exe --fail --silent --location --output $new "$source/$($file.Replace('\', '/'))"
            if ($LASTEXITCODE -ne 0) { throw "Download of $file failed." }
        }
        # Git stores sdk.cmd with LF endings; cmd.exe expects CRLF.
        if ($file -like '*.cmd') { [IO.File]::WriteAllText($new, ([IO.File]::ReadAllText($new) -replace '\r?\n', "`r`n")) }
        if ((Test-Path $dest) -and (Get-FileHash $new).Hash -eq (Get-FileHash $dest).Hash) { Remove-Item $new }
        else { Move-Item $new $dest -Force; $changed += $file }
    }
    $config = Join-Path $sdkmanDir 'etc\config'
    if (-not (Test-Path $config)) { [IO.File]::WriteAllText($config, "sdkman_auto_answer=false`r`nsdkman_auto_env=false`r`n") }

    $bin = Join-Path $sdkmanDir 'bin'
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    try {
        $entries = @(([string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')) -split ';' | Where-Object { $_ })
        if ($entries -notcontains $bin) { $key.SetValue('Path', ((@($bin) + $entries) -join ';'), 'ExpandString') }
    }
    finally { $key.Close() }
    # Also broadcasts WM_SETTINGCHANGE so new terminals see the PATH change.
    [Environment]::SetEnvironmentVariable('SDKMAN_DIR', $sdkmanDir, 'User')

    # Updates skip the profiles, so a user who removed the line keeps it removed.
    if (-not $Update) {
        # Profiles load the init scripts, which add auto env to PowerShell and `sdk use` and auto env to Git Bash.
        $docs = [Environment]::GetFolderPath('MyDocuments')
        $psLine = 'if (Test-Path "$env:SDKMAN_DIR\bin\sdkman-init.ps1") { . "$env:SDKMAN_DIR\bin\sdkman-init.ps1" }'
        $hooks = @(@{ File = Join-Path $HOME '.bashrc'; Line = '[ -n "$SDKMAN_DIR" ] && [ -f "$(cygpath "$SDKMAN_DIR")/bin/sdkman-init.sh" ] && source "$(cygpath "$SDKMAN_DIR")/bin/sdkman-init.sh"' })
        # A profile that the execution policy blocks prints an error in every new window, so skip those editions.
        foreach ($edition in @(@{ Exe = 'powershell.exe'; Dir = 'WindowsPowerShell' }, @{ Exe = 'pwsh.exe'; Dir = 'PowerShell' })) {
            if (-not (Get-Command $edition.Exe -ErrorAction SilentlyContinue)) { continue }
            $policy = (& $edition.Exe -NoLogo -NoProfile -Command Get-ExecutionPolicy | Out-String).Trim()
            if ($policy -in 'Restricted', 'AllSigned') { continue }
            $hooks += @{ File = Join-Path $docs "$($edition.Dir)\profile.ps1"; Line = $psLine }
        }
        foreach ($hook in $hooks) {
            if ((Test-Path $hook.File) -and (Get-Content $hook.File -Raw) -like '*sdkman-init*') { continue }
            New-Item -ItemType Directory -Force -Path (Split-Path $hook.File) | Out-Null
            # Add-Content keeps the encoding of an existing profile, which 5.1 may have written as UTF-16. Bash needs LF.
            if ($hook.File -like '*.bashrc') { [IO.File]::AppendAllText($hook.File, "`n$($hook.Line)`n") }
            else { Add-Content -Path $hook.File -Value "`r`n$($hook.Line)" }
        }
    }

    if ($Update) {
        if ($changed.Count -eq 0) { Write-Host 'No update available at this time.' }
        else { Write-Host "Updated: $($changed -join ', ')" -ForegroundColor Green }
        return
    }
    Write-Host "`njavaman-win is installed in $sdkmanDir." -ForegroundColor Green
    if ($fresh) {
        Write-Host 'Open a new terminal and run:'
        Write-Host '  sdk install java'
    }
    $policy = Get-ExecutionPolicy
    if ($policy -eq 'Restricted' -or $policy -eq 'AllSigned') {
        Write-Host "`nPowerShell's execution policy is $policy, which blocks sdk inside PowerShell. To allow it, run:" -ForegroundColor Yellow
        Write-Host '  Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser'
        Write-Host 'Then run the installer again so it can hook up your PowerShell profile.'
    }
    Write-Host "`nMSYS2 does not inherit the Windows PATH by default. Add this line to ~/.bashrc there:"
    Write-Host '  source "$(cygpath "$SDKMAN_DIR")/bin/sdkman-init.sh"'
}
