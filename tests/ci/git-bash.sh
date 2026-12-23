# Git Bash: the shim installs, and sdkman-init.sh gives in-shell sdk use and auto env.
set -eo pipefail
"$JAVA_HOME/bin/java" -version
sdk install maven 3.9.6
test -f "$SDKMAN_DIR/candidates/maven/3.9.6/bin/mvn.cmd"
if sdk home maven 3.10; then exit 1; fi
sdk default maven 3.9.9
mvn -v | grep 'Apache Maven 3.9.9'

echo 'sdkman_auto_env=true' >>"$(cygpath "$SDKMAN_DIR")/etc/config"
source "$(cygpath "$SDKMAN_DIR")/bin/sdkman-init.sh"
mkdir -p /tmp/proj && printf 'maven=3.9.8\n' >/tmp/proj/.sdkmanrc
cd /tmp/proj && sdkman_auto_env
mvn -v | grep 'Apache Maven 3.9.8'
cd / && sdkman_auto_env
mvn -v | grep 'Apache Maven 3.9.9'
sdk use maven 3.9.8
mvn -v | grep 'Apache Maven 3.9.8'
# A first install works in the shell that ran it, keeps the version picked with sdk use, and saves a Windows path.
sdk install jbang
type -p jbang | grep '/candidates/jbang/current/bin/jbang'
mvn -v | grep 'Apache Maven 3.9.8'
sdk current maven | grep 'Using maven version 3.9.8'
saved_home="$(powershell -NoProfile -c '[Environment]::GetEnvironmentVariable("JBANG_HOME", "User")' | tr -d '\r')"
[ "$saved_home" = "$(cygpath -w "$SDKMAN_DIR")\\candidates\\jbang\\current" ]
# A version that is not installed yet, so sdk env install has to download it.
printf 'maven=3.9.7\n' >/tmp/proj/.sdkmanrc
# Not in a pipe: a pipe would run the shell function in a subshell and drop its PATH change.
cd /tmp/proj && sdk env install >/tmp/env-install.log
grep 'Using maven version 3.9.7 in this shell' /tmp/env-install.log
test -f "$SDKMAN_DIR/candidates/maven/3.9.7/bin/mvn.cmd"
mvn -v | grep 'Apache Maven 3.9.7'
# None of that may move the global default.
powershell -NoProfile -c "(Get-Item \"\$env:SDKMAN_DIR\\candidates\\maven\\current\").Target" | grep '3\.9\.9'
