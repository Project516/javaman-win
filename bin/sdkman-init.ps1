# Dot-sourced from the PowerShell profile. With sdkman_auto_env=true, applies .sdkmanrc on every change of folder.
$sdkmanConfig = Join-Path $PSScriptRoot '../etc/config'
if (-not (Test-Path function:global:SdkmanAutoEnv) -and (Test-Path $sdkmanConfig) -and
    (Select-String -Path $sdkmanConfig -Pattern '^\s*sdkman_auto_env\s*=\s*true\s*$' -Quiet)) {
    $global:SdkmanModule = Join-Path $PSScriptRoot '../src/javaman/javaman.psd1'

    function global:SdkmanAutoEnv {
        $here = $PWD.ProviderPath.TrimEnd('\', '/')
        $envDir = "$env:SDKMAN_ENV".TrimEnd('\', '/')
        $sep = [IO.Path]::DirectorySeparatorChar
        $left = $envDir -and $here -ne $envDir -and -not $here.StartsWith($envDir + $sep, [StringComparison]::OrdinalIgnoreCase)
        $rc = Test-Path -LiteralPath (Join-Path $PWD.ProviderPath '.sdkmanrc')
        if (-not ($left -or $rc)) { return }
        # Keep the user's last exit code for prompts that display it.
        $code = $global:LASTEXITCODE
        Import-Module $global:SdkmanModule
        if ($left) { javaman\sdk env clear }
        if ($rc) { javaman\sdk env }
        $global:LASTEXITCODE = $code
    }

    # LocationChangedAction fires on every cd and survives prompt themes such as oh-my-posh, which replace prompt.
    $sdkmanHooks = $ExecutionContext.SessionState.InvokeCommand
    if ($sdkmanHooks.PSObject.Properties['LocationChangedAction']) {
        $sdkmanPrevious = $sdkmanHooks.LocationChangedAction
        $sdkmanHooks.LocationChangedAction = {
            param($source, $change)
            if ($sdkmanPrevious) { $sdkmanPrevious.Invoke($source, $change) }
            SdkmanAutoEnv
        }.GetNewClosure()
        Remove-Variable sdkmanPrevious
    }
    else {
        $global:SdkmanPrompt = $function:prompt
        function global:prompt {
            if ($PWD.ProviderPath -ne $global:SdkmanOldPwd) {
                $global:SdkmanOldPwd = $PWD.ProviderPath
                SdkmanAutoEnv
            }
            & $global:SdkmanPrompt
        }
        $global:SdkmanOldPwd = $PWD.ProviderPath
    }
    Remove-Variable sdkmanHooks
    SdkmanAutoEnv
}
Remove-Variable sdkmanConfig
