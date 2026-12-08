# Source from ~/.bashrc in shells that do not inherit the Windows PATH, such as MSYS2 by default.
SDKMAN_DIR="$(cygpath -u "${SDKMAN_DIR:-$USERPROFILE/.sdkman}")"
for d in "$SDKMAN_DIR"/candidates/*/current; do
	[ -d "$d" ] || continue
	[ -d "$d/bin" ] && d="$d/bin"
	case ":$PATH:" in *":$d:"*) ;; *) PATH="$d:$PATH" ;; esac
done
case ":$PATH:" in *":$SDKMAN_DIR/bin:"*) ;; *) PATH="$SDKMAN_DIR/bin:$PATH" ;; esac
export PATH
