# End-to-end check against the live SDKMAN API, in a throwaway SDKMAN_DIR.
# Uses maven because its archive is small. On Windows it restores the user PATH and MAVEN_HOME afterwards.
$ErrorActionPreference = 'Stop'
$onWindows = $env:OS -eq 'Windows_NT'
$failures = 0
function Check([bool]$Condition, [string]$Message) {
    if ($Condition) { Write-Host "ok   $Message" } else { Write-Host "FAIL $Message" -ForegroundColor Red; $script:failures++ }
}

$env:SDKMAN_PLATFORM = 'windowsx64'
$env:SDKMAN_DIR = Join-Path ([IO.Path]::GetTempPath()) ("sdkman-test-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path (Join-Path $env:SDKMAN_DIR 'etc') | Out-Null
[IO.File]::WriteAllText((Join-Path $env:SDKMAN_DIR 'etc/config'), "sdkman_auto_answer=true`n")
$sep = [IO.Path]::DirectorySeparatorChar
$mavenDir = Join-Path (Join-Path $env:SDKMAN_DIR 'candidates') 'maven'

if ($onWindows) {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
    $savedPath = $key.GetValue('Path', $null, 'DoNotExpandEnvironmentNames')
    $savedHome = $key.GetValue('MAVEN_HOME', $null, 'DoNotExpandEnvironmentNames')
    $key.Close()
}
$savedSessionPath = $env:PATH

try {
    Import-Module (Join-Path $PSScriptRoot '../src/javaman/javaman.psd1') -Force

    $list = sdk list maven | Out-String
    Check ($list -match '3\.9\.9') 'sdk list maven shows versions'

    sdk install maven 3.9.9
    Check (Test-Path (Join-Path $mavenDir '3.9.9/bin/mvn')) 'install extracts into candidates/maven/3.9.9'
    Check ((Get-Item (Join-Path $mavenDir 'current')).LinkType -in 'Junction', 'SymbolicLink') 'first install creates the current link'
    Check ($env:MAVEN_HOME -eq (Join-Path $mavenDir 'current')) 'MAVEN_HOME points at current in this session'
    Check ($env:PATH -like "*$mavenDir${sep}current${sep}bin*") 'PATH has current/bin'
    Check (-not (Get-ChildItem (Join-Path $env:SDKMAN_DIR 'tmp') -Force)) 'tmp is empty after install'

    sdk install maven 3.9.8
    Check ((sdk home maven 3.9.8) -eq (Join-Path $mavenDir '3.9.8')) 'sdk home prints the version dir'
    Check ((Split-Path (Get-Item (Join-Path $mavenDir 'current')).Target -Leaf) -eq '3.9.8') 'auto answer makes the new install the default'

    sdk use maven 3.9.9
    Check ($env:MAVEN_HOME -eq (Join-Path $mavenDir '3.9.9')) 'sdk use sets MAVEN_HOME'
    Check ($env:PATH -like "*$mavenDir${sep}3.9.9${sep}bin*" -and $env:PATH -notlike "*$mavenDir${sep}current*") 'sdk use swaps the PATH entry'
    Check ((sdk current maven 6>&1 | Out-String) -match '3\.9\.9') 'sdk current reports the used version'

    sdk default maven 3.9.9
    Check ((Split-Path (Get-Item (Join-Path $mavenDir 'current')).Target -Leaf) -eq '3.9.9') 'sdk default moves the current link'

    $out = sdk home maven 3.10 6>&1 | Out-String
    Check ($out -match 'maven 3\.10 is not installed' -and $LASTEXITCODE -eq 1) 'unquoted 3.10 stays text and errors with exit code 1'
    sdk default maven current 6>&1 | Out-Null
    Check ((Split-Path (Get-Item (Join-Path $mavenDir 'current')).Target -Leaf) -eq '3.9.9') 'current is not accepted as a version'
    sdk uninstall maven 1.2.3 6>&1 | Out-Null
    Check ($LASTEXITCODE -eq 1) 'uninstalling a missing version exits 1'
    Remove-Item -LiteralPath (Join-Path $env:SDKMAN_DIR 'var/candidates')
    $savedApi = $env:SDKMAN_CANDIDATES_API
    $env:SDKMAN_CANDIDATES_API = 'http://127.0.0.1:9'
    Import-Module (Join-Path $PSScriptRoot '../src/javaman/javaman.psd1') -Force
    sdk use maven 3.9.8
    Check ($LASTEXITCODE -eq 0 -and $env:MAVEN_HOME -eq (Join-Path $mavenDir '3.9.8')) 'sdk use works with no network and no candidate cache'
    $out = sdk list maven 6>&1 | Out-String
    Check ($out -match 'Offline: only showing installed maven versions' -and $out -match '> 3\.9\.8' -and $out -match '\* 3\.9\.9') 'offline sdk list shows installed versions'
    $out = sdk install maven 3.9.9 6>&1 | Out-String
    Check ($out -match 'already installed' -and $LASTEXITCODE -eq 0) 'offline install of an installed version needs no network'
    $out = sdk install maven 3.9.7 6>&1 | Out-String
    Check ($out -match 'Internet unreachable' -and $LASTEXITCODE -eq 1) 'offline install of a new version says the internet is unreachable'
    $env:SDKMAN_CANDIDATES_API = $savedApi
    Import-Module (Join-Path $PSScriptRoot '../src/javaman/javaman.psd1') -Force
    sdk use maven 3.9.9
    sdk uninstall maven .. 6>&1 | Out-Null
    Check ($LASTEXITCODE -eq 1 -and (Test-Path (Join-Path $mavenDir '3.9.8'))) 'uninstall refuses .. and keeps the candidates folder'

    $local = Join-Path $env:SDKMAN_DIR 'local-maven'
    Copy-Item -Recurse (Join-Path $mavenDir '3.9.8') $local
    sdk install maven mine $local
    Check ((Get-Item (Join-Path $mavenDir 'mine')).LinkType -in 'Junction', 'SymbolicLink') 'local install links the folder'
    sdk uninstall maven mine
    Check ((Test-Path (Join-Path $local 'bin/mvn')) -and -not (Test-Path (Join-Path $mavenDir 'mine'))) 'uninstalling a local version keeps its folder'

    Push-Location $env:SDKMAN_DIR
    try {
        [IO.File]::WriteAllText((Join-Path $env:SDKMAN_DIR '.sdkmanrc'), "# test`nmaven=3.9.8`n")
        sdk env
        Check ($env:MAVEN_HOME -eq (Join-Path $mavenDir '3.9.8')) 'sdk env applies .sdkmanrc'
        sdk env clear
        Check ($env:MAVEN_HOME -eq (Join-Path $mavenDir 'current') -and -not $env:SDKMAN_ENV) 'sdk env clear restores the default'
    }
    finally { Pop-Location }

    # Auto env hooks cd through LocationChangedAction, or prompt where that is missing, so the test calls prompt too.
    Add-Content (Join-Path $env:SDKMAN_DIR 'etc/config') 'sdkman_auto_env=true'
    $project = Join-Path $env:SDKMAN_DIR 'project'
    New-Item -ItemType Directory -Path (Join-Path $project 'sub') | Out-Null
    [IO.File]::WriteAllText((Join-Path $project '.sdkmanrc'), "maven=3.9.8`n")
    $initDir = Join-Path $env:SDKMAN_DIR 'bin'
    New-Item -ItemType Directory -Force -Path $initDir, (Join-Path $env:SDKMAN_DIR 'src/javaman') | Out-Null
    Copy-Item (Join-Path $PSScriptRoot '../bin/sdkman-init.ps1') $initDir
    Copy-Item (Join-Path $PSScriptRoot '../src/javaman/*') (Join-Path $env:SDKMAN_DIR 'src/javaman')
    . (Join-Path $initDir 'sdkman-init.ps1')
    Push-Location $project
    try {
        prompt | Out-Null
        Check ($env:MAVEN_HOME -eq (Join-Path $mavenDir '3.9.8') -and $env:SDKMAN_ENV -eq $project) 'auto env applies .sdkmanrc on entering the folder'
        Set-Location sub
        prompt | Out-Null
        Check ($env:MAVEN_HOME -eq (Join-Path $mavenDir '3.9.8')) 'auto env keeps the environment in a subfolder'
        $global:LASTEXITCODE = 7
        Set-Location $mavenDir
        prompt | Out-Null
        Check ($env:MAVEN_HOME -eq (Join-Path $mavenDir 'current') -and -not $env:SDKMAN_ENV -and $global:LASTEXITCODE -eq 7) 'auto env restores the default on leaving and keeps the exit code'
    }
    finally {
        Pop-Location
        $hooks = $ExecutionContext.SessionState.InvokeCommand
        if ($hooks.PSObject.Properties['LocationChangedAction']) { $hooks.LocationChangedAction = $null }
        if (Test-Path variable:global:SdkmanPrompt) { Set-Item function:global:prompt $global:SdkmanPrompt }
        Remove-Item function:global:SdkmanAutoEnv -ErrorAction SilentlyContinue
        Remove-Variable SdkmanPrompt, SdkmanModule, SdkmanOldPwd -Scope Global -ErrorAction SilentlyContinue
    }

    if ($onWindows) {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
        $userPath = [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
        Check ($userPath -like "*$mavenDir\current\bin*") 'user PATH has current\bin'
        Check ($key.GetValue('MAVEN_HOME') -eq (Join-Path $mavenDir 'current')) 'user MAVEN_HOME points at current'
        Check ($key.GetValueKind('Path') -eq 'ExpandString') 'user PATH stays REG_EXPAND_SZ'
        $key.Close()
        $mvn = & cmd.exe /d /c "set PATH=$mavenDir\current\bin;%PATH% && mvn.cmd -v" 2>&1 | Out-String
        Check ($LASTEXITCODE -eq 0 -or $mvn -match 'JAVA_HOME') 'cmd.exe resolves mvn.cmd through the junction'
    }

    sdk uninstall maven 3.9.9
    Check (-not (Test-Path (Join-Path $mavenDir 'current')) -and -not (Test-Path (Join-Path $mavenDir '3.9.9'))) 'uninstalling the default removes it and the current link'
    Check (Test-Path (Join-Path $mavenDir '3.9.8/bin/mvn')) 'other versions survive'
    if ($onWindows) {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
        Check (-not $key.GetValue('MAVEN_HOME') -and ([string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')) -notlike "*$mavenDir*") 'uninstalling the default clears user env'
        $key.Close()
    }
}
finally {
    $env:PATH = $savedSessionPath
    if ($onWindows) {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
        if ($null -ne $savedPath) { $key.SetValue('Path', $savedPath, 'ExpandString') }
        if ($null -ne $savedHome) { $key.SetValue('MAVEN_HOME', $savedHome) } else { $key.DeleteValue('MAVEN_HOME', $false) }
        $key.Close()
    }
    Remove-Item -LiteralPath $env:SDKMAN_DIR -Recurse -Force
    Remove-Item env:SDKMAN_DIR
}

if ($failures) { Write-Host "$failures check(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All checks passed' -ForegroundColor Green
