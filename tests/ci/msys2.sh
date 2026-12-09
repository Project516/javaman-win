# MSYS2 drops the Windows PATH by default; sdkman-init.sh puts SDKMAN back.
set -eo pipefail
source "$(cygpath "$SDKMAN_DIR")/bin/sdkman-init.sh"
java -version
mvn -v | grep 'Apache Maven 3.9.9'
sdk use maven 3.9.8
mvn -v | grep 'Apache Maven 3.9.8'
