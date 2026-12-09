# CI helper: rebuild the environment from the registry, as a new terminal would, and hand it to later steps.
$u = [Environment]::GetEnvironmentVariable('Path', 'User')
$m = [Environment]::GetEnvironmentVariable('Path', 'Machine')
# The runner ships its own JDK and Maven on the machine PATH. Drop them to model a clean machine.
$m = (($m -split ';') | Where-Object { -not (Test-Path "$_\java.exe") -and -not (Test-Path "$_\mvn.cmd") }) -join ';'
# Windows puts the machine PATH first.
$lines = @("PATH=$m;$u")
foreach ($n in 'SDKMAN_DIR', 'JAVA_HOME', 'MAVEN_HOME') { $lines += "$n=$([Environment]::GetEnvironmentVariable($n, 'User'))" }
$lines | Out-File -Append -Encoding utf8 $env:GITHUB_ENV
