Set-StrictMode -Version 2.0

$script:OnWindows = $env:OS -eq 'Windows_NT'
$script:Api = if ($env:SDKMAN_CANDIDATES_API) { $env:SDKMAN_CANDIDATES_API } else { 'https://api.sdkman.io/2' }
# The API serves x64 builds only; Windows on ARM runs them under emulation.
$script:Platform = if ($env:SDKMAN_PLATFORM) { $env:SDKMAN_PLATFORM } else { 'windowsx64' }
$script:Root = if ($env:SDKMAN_DIR) { $env:SDKMAN_DIR } else { Join-Path $HOME '.sdkman' }
$script:CandidatesDir = Join-Path $script:Root 'candidates'
$script:Source = if ($env:JAVAMAN_SOURCE) { $env:JAVAMAN_SOURCE } else { 'https://raw.githubusercontent.com/Project516/javaman-win/master' }
$script:Sep = [IO.Path]::DirectorySeparatorChar
$script:Offline = 'Internet unreachable. This command needs the SDKMAN API.'

function Write-Color([string]$Text, [ConsoleColor]$Color) { Write-Host $Text -ForegroundColor $Color }
function Write-Red([string]$Text) { Write-Color $Text Red }
function Write-Green([string]$Text) { Write-Color $Text Green }
function Write-Yellow([string]$Text) { Write-Color $Text Yellow }

function Get-Config {
    $config = @{ sdkman_auto_answer = 'false' }
    $file = Join-Path $script:Root (Join-Path 'etc' 'config')
    if (Test-Path -LiteralPath $file) {
        foreach ($line in Get-Content -LiteralPath $file) {
            if ($line -match '^\s*([^#=\s]+)\s*=\s*(.*?)\s*$') { $config[$Matches[1]] = $Matches[2] }
        }
    }
    $config
}

function Get-Native([string]$Name) {
    # Prefer the System32 copies: Git Bash and MSYS2 put GNU tar first on PATH, and it cannot read zip files.
    if ($script:OnWindows) {
        $system = Join-Path $env:SystemRoot "System32\$Name.exe"
        if (Test-Path -LiteralPath $system) { return $system }
    }
    foreach ($n in @("$Name.exe", $Name)) {
        $cmd = Get-Command $n -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { return $cmd.Source }
    }
    throw "$Name was not found on PATH."
}

function Invoke-Native([string]$Name, [string[]]$Arguments) {
    # Under 'Stop', Windows PowerShell 5.1 can turn a native program's stderr (curl's progress bar) into a terminating error.
    $ErrorActionPreference = 'Continue'
    & (Get-Native $Name) $Arguments
}

function Invoke-Api([string]$Path) {
    $out = Invoke-Native curl @('--silent', '--fail', '--location', '--retry', '2', '--connect-timeout', '7', '--max-time', '20', "$script:Api/$Path")
    $text = ($out -join "`n").Trim()
    # A captive portal or proxy login page answers with HTML instead of the API's plain text.
    if ($LASTEXITCODE -ne 0 -or $text -match '<html') { throw $script:Offline }
    $text
}

function Get-Candidates {
    $cache = Join-Path $script:Root (Join-Path 'var' 'candidates')
    if (-not (Test-Path -LiteralPath $cache) -or -not (Get-Content -LiteralPath $cache -Raw)) { Update-Candidates | Out-Null }
    (Get-Content -LiteralPath $cache -Raw).Trim() -split ','
}

function Update-Candidates {
    $csv = Invoke-Api 'candidates/all'
    if (-not $csv -or $csv -match 'html') { throw 'The candidates list could not be fetched.' }
    $var = Join-Path $script:Root 'var'
    New-Item -ItemType Directory -Force -Path $var | Out-Null
    [IO.File]::WriteAllText((Join-Path $var 'candidates'), $csv)
    $csv -split ','
}

function Assert-Candidate([string]$Candidate) {
    if (-not $Candidate) { throw 'No candidate provided.' }
    # An installed candidate is valid without the candidate list, so local commands work offline.
    if (Test-Path -LiteralPath (Get-CandidateDir $Candidate) -PathType Container) { return }
    if ((Get-Candidates) -cnotcontains $Candidate) { throw "$Candidate is not a valid candidate." }
}

function Assert-Version([string]$Version) {
    if (-not $Version) { throw 'No candidate version provided.' }
    # A version is a folder name under candidates; '..' would point at the candidates folder itself.
    if ($Version -in '.', '..', 'current' -or $Version -match '[\\/:]') { throw "$Version is not a valid version." }
}

function Get-CandidateDir([string]$Candidate) { Join-Path $script:CandidatesDir $Candidate }
function Get-VersionDir([string]$Candidate, [string]$Version) { Join-Path (Get-CandidateDir $Candidate) $Version }

function Test-Installed([string]$Candidate, [string]$Version) {
    $Version -ne 'current' -and (Test-Path -LiteralPath (Get-VersionDir $Candidate $Version) -PathType Container)
}

function Get-InstalledVersions([string]$Candidate) {
    $dir = Get-CandidateDir $Candidate
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    @(Get-ChildItem -LiteralPath $dir -Directory | Where-Object { $_.Name -ne 'current' } |
        Sort-Object Name -Descending | ForEach-Object { $_.Name })
}

function Test-Link([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    $null -ne $item -and [bool]($item.Attributes -band [IO.FileAttributes]::ReparsePoint)
}

function Get-LinkTarget([string]$Path) {
    if (-not (Test-Link $Path)) { return $null }
    @((Get-Item -LiteralPath $Path -Force).Target)[0]
}

function Remove-Link([string]$Path) {
    # Directory.Delete without recursion removes a junction or symlink and never touches its target.
    if (Test-Link $Path) { [IO.Directory]::Delete($Path) }
    # Upstream SDKMAN under Git Bash copies instead of linking, so current can be a real folder.
    elseif (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Recurse -Force }
}

function New-DirLink([string]$Path, [string]$Target) {
    # Junctions need no admin rights or Developer Mode, unlike symlinks.
    $type = if ($script:OnWindows) { 'Junction' } else { 'SymbolicLink' }
    New-Item -ItemType $type -Path $Path -Target $Target | Out-Null
}

function Get-DefaultVersion([string]$Candidate) {
    $target = Get-LinkTarget (Get-VersionDir $Candidate 'current')
    if ($target) { Split-Path $target -Leaf }
}

function Get-CurrentVersion([string]$Candidate) {
    $prefix = [regex]::Escape((Get-CandidateDir $Candidate) + $script:Sep)
    foreach ($entry in $env:PATH -split [IO.Path]::PathSeparator) {
        if ($entry -match "^$prefix([^\\/]+)") {
            if ($Matches[1] -eq 'current') { return Get-DefaultVersion $Candidate }
            return $Matches[1]
        }
    }
}

function Get-BinDir([string]$Candidate, [string]$Version) {
    $dir = Get-VersionDir $Candidate $Version
    if (Test-Path -LiteralPath (Join-Path $dir 'bin')) { Join-Path $dir 'bin' } else { $dir }
}

function Get-HomeVar([string]$Candidate) { $Candidate.ToUpperInvariant() + '_HOME' }

function Get-UserPath {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
    try { [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames') } finally { $key.Close() }
}

function Set-UserPath([string]$Value) {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    try { $key.SetValue('Path', $Value, 'ExpandString') } finally { $key.Close() }
}

function Register-Default([string]$Candidate) {
    if (-not $script:OnWindows) { return }
    $bin = Get-BinDir $Candidate 'current'
    $entries = @((Get-UserPath) -split ';' | Where-Object { $_ })
    if ($entries -notcontains $bin) { Set-UserPath ((@($bin) + $entries) -join ';') }
    # Set the HOME var last: SetEnvironmentVariable broadcasts WM_SETTINGCHANGE, which covers the PATH write too.
    [Environment]::SetEnvironmentVariable((Get-HomeVar $Candidate), (Get-VersionDir $Candidate 'current'), 'User')

    # Windows puts the system PATH before the user PATH, so a system-wide install of the same tool wins in new terminals.
    # Check only the command users type: a JDK also has klist.exe, which Windows ships in System32.
    $commands = @{ maven = 'mvn'; leiningen = 'lein'; springboot = 'spring' }
    $command = if ($commands.ContainsKey($Candidate)) { $commands[$Candidate] } else { $Candidate }
    $names = @('.exe', '.cmd', '.bat' | ForEach-Object { "$command$_" } | Where-Object { Test-Path -LiteralPath (Join-Path $bin $_) })
    foreach ($dir in [Environment]::GetEnvironmentVariable('Path', 'Machine') -split ';') {
        if (-not $dir -or $names.Count -eq 0) { continue }
        $clash = $names | Where-Object { Test-Path -LiteralPath (Join-Path $dir $_) } | Select-Object -First 1
        if ($clash) {
            Write-Yellow "Warning: $dir is on the system PATH and has $clash, so new terminals run that one instead of $Candidate from SDKMAN. Remove it from the system PATH (needs admin) to fix this. $(Get-HomeVar $Candidate) still points at SDKMAN."
            break
        }
    }
}

function Unregister-Default([string]$Candidate) {
    if (-not $script:OnWindows) { return }
    $current = Get-VersionDir $Candidate 'current'
    $entries = @((Get-UserPath) -split ';' | Where-Object { $_ })
    $kept = @($entries | Where-Object { $_ -ne $current -and $_ -ne (Join-Path $current 'bin') })
    if ($kept.Count -ne $entries.Count) { Set-UserPath ($kept -join ';') }
    [Environment]::SetEnvironmentVariable((Get-HomeVar $Candidate), $null, 'User')
}

function Use-InSession([string]$Candidate, [string]$Version) {
    Set-Item -Path ("env:" + (Get-HomeVar $Candidate)) -Value (Get-VersionDir $Candidate $Version)
    $prefix = [regex]::Escape((Get-CandidateDir $Candidate) + $script:Sep)
    $bin = Get-BinDir $Candidate $Version
    $entries = @($env:PATH -split [IO.Path]::PathSeparator | Where-Object { $_ -and $_ -notmatch "^$prefix" })
    $env:PATH = (@($bin) + $entries) -join [IO.Path]::PathSeparator
}

function Set-Default([string]$Candidate, [string]$Version) {
    $link = Get-VersionDir $Candidate 'current'
    $first = -not (Get-LinkTarget $link)
    Remove-Link $link
    New-DirLink $link (Get-VersionDir $Candidate $Version)
    if ($first) { Register-Default $Candidate }
}

function Read-YesNo([string]$Prompt) {
    if ((Get-Config).sdkman_auto_answer -eq 'true') { return $true }
    $answer = Read-Host $Prompt
    -not $answer -or $answer -match '^[yY]'
}

function Resolve-Version([string]$Candidate, [string]$Version) {
    if (-not $Version) { $Version = Invoke-Api "candidates/default/$Candidate" }
    Assert-Version $Version
    if (Test-Installed $Candidate $Version) { return $Version }
    if ((Invoke-Api "candidates/validate/$Candidate/$Version/$script:Platform") -eq 'valid') { return $Version }
    throw "$Candidate $Version is not available for $script:Platform. Run 'sdk list $Candidate' to see available versions."
}

function Get-ArchiveInfo([string]$HeadersFile) {
    $info = @{ Type = 'zip'; Checksums = @{} }
    foreach ($line in Get-Content $HeadersFile) {
        if ($line -match '^X-Sdkman-ArchiveType:\s*(\S+)') { $info.Type = $Matches[1] }
        elseif ($line -match '^X-Sdkman-Checksum-([A-Za-z0-9-]+):\s*([A-Fa-f0-9]+)') { $info.Checksums[$Matches[1].Replace('-', '').ToUpperInvariant()] = $Matches[2] }
    }
    $info
}

function Test-Checksums([string]$File, [hashtable]$Checksums) {
    foreach ($alg in $Checksums.Keys) {
        if (@('MD5', 'SHA1', 'SHA256', 'SHA384', 'SHA512') -notcontains $alg) { continue }
        Write-Host "Verifying artifact ($alg)"
        if ((Get-FileHash -LiteralPath $File -Algorithm $alg).Hash -ne $Checksums[$alg].ToUpperInvariant()) {
            throw 'Invalid checksum. The archive was removed, try installing again.'
        }
    }
}

function Install-Remote([string]$Candidate, [string]$Version) {
    $tmp = Join-Path $script:Root 'tmp'
    $out = Join-Path $tmp "$Candidate-$Version.out"
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    $archive = Join-Path $tmp "$Candidate-$Version.bin"
    $headers = "$archive.headers"

    try {
        Write-Host "`nDownloading: $Candidate $Version`n"
        Invoke-Native curl @('--fail', '--location', '--progress-bar', '--output', $archive, '--dump-header', $headers, "$script:Api/broker/download/$Candidate/$Version/$script:Platform")
        if ($LASTEXITCODE -ne 0) { throw "Download of $Candidate $Version failed." }

        $info = Get-ArchiveInfo $headers
        Test-Checksums $archive $info.Checksums
        if (@('zip', 'tar', 'tgz', 'tar.gz', 'tar.xz', 'tar.bz2') -notcontains $info.Type) {
            throw "Archive type '$($info.Type)' is not supported on Windows."
        }

        Write-Green "Installing: $Candidate $Version"
        if (Test-Path -LiteralPath $out) { Remove-Item -LiteralPath $out -Recurse -Force }
        New-Item -ItemType Directory -Path $out | Out-Null
        # Windows 10+ ships bsdtar as tar.exe; it reads zip and tar archives and is much faster than Expand-Archive.
        Invoke-Native tar @('-xf', $archive, '-C', $out)
        if ($LASTEXITCODE -ne 0) { throw "The $Candidate $Version archive is corrupt. Try installing again." }

        $top = @(Get-ChildItem -LiteralPath $out -Force)
        $source = if ($top.Count -eq 1 -and $top[0].PSIsContainer) { $top[0].FullName } else { $out }
        New-Item -ItemType Directory -Force -Path (Get-CandidateDir $Candidate) | Out-Null
        Move-Item -LiteralPath $source -Destination (Get-VersionDir $Candidate $Version)
        Write-Green "Done installing!"
    }
    finally {
        Remove-Item -LiteralPath $archive, $headers -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $out) { Remove-Item -LiteralPath $out -Recurse -Force }
    }
}

function Install-Local([string]$Candidate, [string]$Version, [string]$Folder) {
    if ($Version.Length -gt 20) { throw "Invalid version! $Version is longer than 20 characters." }
    $Folder = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Folder)
    if (-not (Test-Path -LiteralPath $Folder -PathType Container)) { throw "Invalid path! Refusing to link $Candidate $Version to $Folder." }
    New-Item -ItemType Directory -Force -Path (Get-CandidateDir $Candidate) | Out-Null
    Write-Green "Linking $Candidate $Version to $Folder"
    New-DirLink (Get-VersionDir $Candidate $Version) $Folder
    Write-Green "Done installing!"
}

# -Default: Ask prompts when another default exists, Keep leaves it, Set replaces it.
function Invoke-Install([string]$Candidate, [string]$Version, [string]$Folder, [ValidateSet('Ask', 'Keep', 'Set')][string]$Default = 'Ask') {
    Assert-Candidate $Candidate
    if ($Folder) {
        Assert-Version $Version
        if (Test-Installed $Candidate $Version) { Write-Yellow "$Candidate $Version is already installed."; return }
        Install-Local $Candidate $Version $Folder
        return
    }
    $Version = Resolve-Version $Candidate $Version
    if (Test-Installed $Candidate $Version) { Write-Yellow "$Candidate $Version is already installed."; return }

    Install-Remote $Candidate $Version
    $hasDefault = [bool](Get-DefaultVersion $Candidate)
    if ($hasDefault -and $Default -eq 'Keep') { return }
    if (-not $hasDefault -or $Default -eq 'Set' -or (Read-YesNo "Do you want $Candidate $Version to be set as default? (Y/n)")) {
        Write-Green "Setting $Candidate $Version as default."
        Set-Default $Candidate $Version
        Use-InSession $Candidate 'current'
    }
}

function Invoke-Uninstall([string]$Candidate, [string]$Version) {
    Assert-Candidate $Candidate
    Assert-Version $Version
    $dir = Get-VersionDir $Candidate $Version
    $isLink = Test-Link $dir
    if (-not $isLink -and -not (Test-Installed $Candidate $Version)) { throw "$Candidate $Version is not installed." }

    $current = Get-VersionDir $Candidate 'current'
    $trash = Join-Path (Join-Path $script:Root 'tmp') ("uninstall-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path (Split-Path $trash) | Out-Null
    $wasDefault = (Get-DefaultVersion $Candidate) -eq $Version
    if ($wasDefault) { Remove-Link $current }

    # Moving the folder fails while a running program holds files in it, so check that before changing anything else.
    if (-not $isLink) {
        try { Move-Item -LiteralPath $dir -Destination $trash }
        catch {
            if ($wasDefault) { New-DirLink $current $dir }
            throw "$Candidate $Version is in use. Close programs that use it and try again."
        }
    }
    if ($wasDefault) {
        Write-Green "Deselecting $Candidate $Version..."
        Unregister-Default $Candidate
    }
    Write-Green "Uninstalling $Candidate $Version..."
    if ($isLink) { Remove-Link $dir } else { Remove-Item -LiteralPath $trash -Recurse -Force }
}

function Assert-Installed([string]$Candidate, [string]$Version) {
    if (-not (Test-Installed $Candidate $Version)) {
        throw "$Candidate $Version is not installed. Run 'sdk install $Candidate $Version' to install it."
    }
}

function Invoke-Use([string]$Candidate, [string]$Version) {
    Assert-Candidate $Candidate
    Assert-Version $Version
    Assert-Installed $Candidate $Version
    if ($env:SDKMAN_SHIM) {
        # A child process cannot change its parent shell's environment.
        Write-Yellow "This shell has not loaded sdkman-init.sh, so sdk use cannot switch it. Changing the default instead, which applies to all terminals."
        Invoke-Default $Candidate $Version
        return
    }
    Use-InSession $Candidate $Version
    if (-not (Get-DefaultVersion $Candidate)) {
        Write-Green "Setting $Candidate version $Version as default."
        Set-Default $Candidate $Version
    }
    Write-Green "Using $Candidate version $Version in this shell."
}

function Invoke-Default([string]$Candidate, [string]$Version) {
    Assert-Candidate $Candidate
    if (-not $Version) { $Version = Invoke-Api "candidates/default/$Candidate" }
    Assert-Installed $Candidate $Version
    Set-Default $Candidate $Version
    Write-Green "Default $Candidate version set to $Version"
}

function Invoke-Current([string]$Candidate) {
    if ($Candidate) {
        Assert-Candidate $Candidate
        $v = Get-CurrentVersion $Candidate
        if ($v) { Write-Host "Using $Candidate version $v" } else { Write-Red "Not using any version of $Candidate" }
        return
    }
    $used = @(Get-Candidates | ForEach-Object { $v = Get-CurrentVersion $_; if ($v) { "${_}: $v" } })
    if ($used.Count -eq 0) { Write-Host 'No candidates are in use'; return }
    Write-Host "Using:`n"
    $used | ForEach-Object { Write-Host $_ }
}

function Invoke-List([string]$Candidate) {
    if (-not $Candidate) { Invoke-Api 'candidates/list'; return }
    Assert-Candidate $Candidate
    $installed = [uri]::EscapeDataString(@(Get-InstalledVersions $Candidate) -join ',')
    $current = [uri]::EscapeDataString("$(Get-CurrentVersion $Candidate)")
    try { Invoke-Api "candidates/$Candidate/$script:Platform/versions/list?current=$current&installed=$installed" }
    catch {
        if ($_.Exception.Message -ne $script:Offline) { throw }
        Show-InstalledVersions $Candidate
    }
}

function Show-InstalledVersions([string]$Candidate) {
    $line = '-' * 80
    $current = Get-CurrentVersion $Candidate
    $versions = @(Get-InstalledVersions $Candidate)
    Write-Host $line
    Write-Yellow "Offline: only showing installed $Candidate versions"
    Write-Host $line
    foreach ($v in $versions) { if ($v -eq $current) { Write-Host " > $v" } else { Write-Host " * $v" } }
    if ($versions.Count -eq 0) { Write-Yellow '   None installed!' }
    Write-Host $line
    Write-Host '* - installed'
    Write-Host '> - currently in use'
    Write-Host $line
}

function Invoke-Home([string]$Candidate, [string]$Version) {
    Assert-Candidate $Candidate
    Assert-Version $Version
    Assert-Installed $Candidate $Version
    Get-VersionDir $Candidate $Version
}

function Invoke-Upgrade([string]$Candidate) {
    $all = -not $Candidate
    $list = if ($all) { Get-Candidates } else { Assert-Candidate $Candidate; @($Candidate) }
    $upgradable = @()
    $inUse = 0
    foreach ($c in $list) {
        $local = @(Get-InstalledVersions $c)
        if ($local.Count -eq 0) {
            if (-not $all) { Write-Red "Not using any version of $c" }
            continue
        }
        $inUse++
        $remote = Invoke-Api "candidates/default/$c"
        if (-not (Test-Installed $c $remote)) {
            if ($upgradable.Count -eq 0) { Write-Host 'Available defaults:' }
            Write-Yellow "$c (local: $($local -join ', '); default: $remote)"
            $upgradable += $c
        }
    }
    if ($upgradable.Count -eq 0) {
        if ($all -and $inUse -eq 0) { Write-Host 'No candidates are in use' }
        elseif ($all) { Write-Host 'All candidates are up-to-date' }
        elseif ($inUse -gt 0) { Write-Host "$Candidate is up-to-date" }
        return
    }
    if (Read-YesNo 'Use prescribed default version(s)? (Y/n)') {
        foreach ($c in $upgradable) { Invoke-Install $c -Default Set }
    }
}

function Read-Sdkmanrc([string]$File) {
    if (-not (Test-Path -LiteralPath $File)) { throw "Could not find $File. Run 'sdk env init' to create it." }
    foreach ($line in Get-Content -LiteralPath $File) {
        $line = ($line -replace '#.*$', '') -replace '\s', ''
        if (-not $line) { continue }
        if ($line -notmatch '^([a-z]+)=(.+)$') { throw "Invalid candidate format! Expected 'candidate=version' but found '$line'" }
        [pscustomobject]@{ Candidate = $Matches[1]; Version = $Matches[2] }
    }
}

function Invoke-Env([string]$Sub) {
    $rc = '.sdkmanrc'
    switch ($Sub) {
        'init' {
            if (Test-Path $rc) { throw "$rc already exists!" }
            $v = Get-CurrentVersion 'java'
            if (-not $v) { $v = Invoke-Api 'candidates/default/java' }
            [IO.File]::WriteAllText((Join-Path $PWD.ProviderPath $rc), "# Add key=value pairs of SDKs to use below`njava=$v`n")
            Write-Green "$rc created."
        }
        'install' {
            foreach ($p in Read-Sdkmanrc $rc) { Invoke-Install $p.Candidate $p.Version -Default Keep }
            # Through a shim, loading would change the global defaults, so the calling shell loads it instead.
            if (-not $env:SDKMAN_SHIM) { Invoke-Env '' }
        }
        'clear' {
            if (-not $env:SDKMAN_ENV) { throw 'No environment currently set!' }
            foreach ($p in Read-Sdkmanrc (Join-Path $env:SDKMAN_ENV $rc)) {
                $default = Get-DefaultVersion $p.Candidate
                if ($default) {
                    Use-InSession $p.Candidate 'current'
                    Write-Yellow "Restored $($p.Candidate) version to $default (default)"
                }
                else { Write-Yellow "No default version of $($p.Candidate) was found" }
            }
            Remove-Item env:SDKMAN_ENV
        }
        '' {
            $pairs = @(Read-Sdkmanrc $rc)
            # Set first, so leaving the folder restores candidates already switched if a later line fails.
            $env:SDKMAN_ENV = $PWD.ProviderPath
            foreach ($p in $pairs) {
                if (-not (Test-Installed $p.Candidate $p.Version)) { throw "$($p.Candidate) $($p.Version) is not installed. Run 'sdk env install' to install it." }
                Invoke-Use $p.Candidate $p.Version
            }
        }
        default { throw "Unknown env subcommand: $Sub" }
    }
}

function Invoke-Flush {
    $tmp = Join-Path $script:Root 'tmp'
    $count = @(Get-ChildItem -LiteralPath $tmp -Force -ErrorAction SilentlyContinue).Count
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force }
    New-Item -ItemType Directory -Path $tmp | Out-Null
    Write-Green "$count temporary file(s) flushed."
}

function Invoke-Update {
    $cache = Join-Path $script:Root (Join-Path 'var' 'candidates')
    $old = if (Test-Path -LiteralPath $cache) { @((Get-Content -LiteralPath $cache -Raw).Trim() -split ',') } else { @() }
    $new = Update-Candidates
    $added = @($new | Where-Object { $old -notcontains $_ })
    $removed = @($old | Where-Object { $new -notcontains $_ })
    if ($added) { Write-Green "Adding new candidate(s): $($added -join ' ')" }
    if ($removed) { Write-Green "Removing obsolete candidate(s): $($removed -join ' ')" }
    if (-not $added -and -not $removed) { Write-Green 'No new candidates found at this time.' }
}

function Invoke-Selfupdate {
    $installer = Join-Path (Join-Path $script:Root 'tmp') 'install.ps1'
    New-Item -ItemType Directory -Force -Path (Split-Path $installer) | Out-Null
    Invoke-Native curl @('--silent', '--fail', '--location', '--connect-timeout', '7', '--max-time', '60', '--output', $installer, "$script:Source/install.ps1")
    if ($LASTEXITCODE -ne 0) { throw "Could not download $script:Source/install.ps1" }
    try { & $installer -Update }
    finally { Remove-Item -LiteralPath $installer -Force -ErrorAction SilentlyContinue }
}

function Invoke-Config {
    $file = Join-Path $script:Root (Join-Path 'etc' 'config')
    # EDITOR may carry arguments, such as "code --wait".
    if ($env:EDITOR -and $script:OnWindows) { & cmd.exe /d /c "$env:EDITOR `"$file`"" }
    elseif ($env:EDITOR) { & sh -c "$env:EDITOR `"`$1`"" sh $file }
    elseif ($script:OnWindows) { & notepad.exe $file }
    else { & vi $file }
}

function Show-Help {
    Write-Host @'

Usage: sdk <command> [candidate] [version]

  install   or i    <candidate> [version] [local-path]
  uninstall or rm   <candidate> <version>
  list      or ls   [candidate]
  use       or u    <candidate> <version>
  default   or d    <candidate> [version]
  current   or c    [candidate]
  home      or h    <candidate> <version>
  env       or e    [init|install|clear]
  upgrade   or ug   [candidate]
  update
  selfupdate
  config
  flush
  version   or v
  help

Settings in %SDKMAN_DIR%\etc\config (open it with sdk config):
  sdkman_auto_answer=true   skip prompts
  sdkman_auto_env=true      apply .sdkmanrc on cd in PowerShell, Git Bash and MSYS2
'@
}

# Typed parameters keep "8.10" as text. Untyped $args would parse it as the number 8.1.
function sdk([string]$Command, [string]$A1, [string]$A2, [string]$A3) {
    $aliases = @{ i = 'install'; rm = 'uninstall'; l = 'list'; ls = 'list'; u = 'use'; d = 'default'; c = 'current'; h = 'home'; e = 'env'; ug = 'upgrade'; v = 'version' }
    if ($aliases.ContainsKey($Command)) { $Command = $aliases[$Command] }

    $global:LASTEXITCODE = 0
    $ErrorActionPreference = 'Stop'
    try {
        switch ($Command) {
            'install' { Invoke-Install $A1 $A2 $A3 }
            'uninstall' { Invoke-Uninstall $A1 $A2 }
            'list' { Invoke-List $A1 }
            'use' { Invoke-Use $A1 $A2 }
            'default' { Invoke-Default $A1 $A2 }
            'current' { Invoke-Current $A1 }
            'home' { Invoke-Home $A1 $A2 }
            'env' { Invoke-Env $A1 }
            'upgrade' { Invoke-Upgrade $A1 }
            'update' { Invoke-Update }
            'flush' { Invoke-Flush }
            'selfupdate' { Invoke-Selfupdate }
            'config' { Invoke-Config }
            'version' { Write-Yellow "javaman-win $($MyInvocation.MyCommand.Module.Version)" }
            { $_ -in '', 'help' } { Show-Help }
            default { Show-Help; throw "Invalid command: $Command" }
        }
    }
    catch {
        Write-Red "Stop! $($_.Exception.Message)"
        $global:LASTEXITCODE = 1
    }
}

# Pick up defaults set by installs in other shells, without restarting this one.
if (Test-Path -LiteralPath $script:CandidatesDir) {
    foreach ($dir in Get-ChildItem -LiteralPath $script:CandidatesDir -Directory) {
        if ((Get-DefaultVersion $dir.Name) -and -not (Get-CurrentVersion $dir.Name)) { Use-InSession $dir.Name 'current' }
    }
}
