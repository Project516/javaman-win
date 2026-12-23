# Source from ~/.bashrc in Git Bash or MSYS2. It puts SDKMAN on PATH for shells that do not inherit
# the Windows PATH, makes `sdk use` and `sdk env` change this shell, and applies .sdkmanrc on cd
# when sdkman_auto_env=true.
__sdkman_unix() { if command -v cygpath >/dev/null 2>&1; then cygpath -u "$1"; else printf '%s\n' "$1"; fi; }
__sdkman_win() { if command -v cygpath >/dev/null 2>&1; then cygpath -w "$1"; else printf '%s\n' "$1"; fi; }

SDKMAN_DIR="$(__sdkman_unix "${SDKMAN_DIR:-$USERPROFILE/.sdkman}")"
case ":$PATH:" in *":$SDKMAN_DIR/bin:"*) ;; *) PATH="$SDKMAN_DIR/bin:$PATH" ;; esac
export PATH

# Switches one candidate in this shell. A child process like sdk.ps1 cannot do that.
__sdkman_use() {
	local candidate="$1" version="$2" dir bin
	case "$version" in "" | . | .. | */* | *\\*)
		echo "Stop! Use: sdk use <candidate> <version>" >&2
		return 1 ;;
	esac
	dir="$SDKMAN_DIR/candidates/$candidate/$version"
	if [ ! -d "$dir" ]; then
		echo "Stop! $candidate $version is not installed. Run 'sdk install $candidate $version' to install it." >&2
		return 1
	fi
	bin="$dir"
	[ -d "$dir/bin" ] && bin="$dir/bin"
	PATH="$(printf '%s' "$PATH" | tr ':' '\n' | grep -vF "$SDKMAN_DIR/candidates/$candidate/" | tr '\n' ':')"
	PATH="$bin:${PATH%:}"
	export PATH "$(printf '%s' "$candidate" | tr '[:lower:]' '[:upper:]')_HOME=$(__sdkman_win "$dir")"
}

# Puts the default of each candidate that this shell does not use yet on PATH.
__sdkman_add_defaults() {
	local dir candidate
	for dir in "$SDKMAN_DIR"/candidates/*/current; do
		[ -d "$dir" ] || continue
		candidate="${dir%/current}"
		case ":$PATH" in *":$candidate/"*) ;; *) __sdkman_use "${candidate##*/}" current ;; esac
	done
}
__sdkman_add_defaults

__sdkman_each_rc() {
	local line
	while IFS= read -r line || [ -n "$line" ]; do
		line="$(printf '%s' "${line%%#*}" | tr -d '[:space:]')"
		[ -z "$line" ] && continue
		"$2" "${line%%=*}" "${line#*=}" || return 1
	done <"$1"
}

__sdkman_env_use() { __sdkman_use "$1" "$2" && echo "Using $1 version $2 in this shell."; }

__sdkman_env_restore() {
	if [ -d "$SDKMAN_DIR/candidates/$1/current" ]; then
		__sdkman_use "$1" current && echo "Restored $1 version to default."
	else
		echo "No default version of $1 was found."
	fi
}

__sdkman_env() {
	case "$1" in
	"")
		[ -f .sdkmanrc ] || { echo "Stop! Could not find .sdkmanrc in the current directory. Run 'sdk env init' to create it." >&2; return 1; }
		# Set first, so leaving the folder restores candidates already switched if a later line fails.
		SDKMAN_ENV="$PWD"
		__sdkman_each_rc .sdkmanrc __sdkman_env_use ;;
	clear)
		[ -n "$SDKMAN_ENV" ] || { echo "Stop! No environment currently set!" >&2; return 1; }
		[ -f "$SDKMAN_ENV/.sdkmanrc" ] && __sdkman_each_rc "$SDKMAN_ENV/.sdkmanrc" __sdkman_env_restore
		unset SDKMAN_ENV ;;
	install) command sdk env install && __sdkman_env ;;
	*) command sdk env "$@" ;;
	esac
}

sdk() {
	case "$1" in
	use | u) __sdkman_use "$2" "$3" && echo "Using $2 version $3 in this shell." ;;
	env | e) shift; __sdkman_env "$@" ;;
	*) command sdk "$@" && __sdkman_add_defaults ;;
	esac
}

sdkman_auto_env() {
	# Runs from PROMPT_COMMAND, so keep the last command's status for prompts that show it.
	local status=$?
	if [ -n "$SDKMAN_ENV" ]; then
		case "$PWD/" in "$SDKMAN_ENV"/*) ;; *) __sdkman_env clear ;; esac
	fi
	if [ "$SDKMAN_OLD_PWD" != "$PWD" ] && [ -f .sdkmanrc ]; then
		__sdkman_env
	fi
	SDKMAN_OLD_PWD="$PWD"
	return $status
}

if grep -Eq '^[[:space:]]*sdkman_auto_env[[:space:]]*=[[:space:]]*true[[:space:]]*$' "$SDKMAN_DIR/etc/config" 2>/dev/null; then
	case ";$PROMPT_COMMAND;" in
	*";sdkman_auto_env;"*) ;;
	*)
		__sdkman_pc="${PROMPT_COMMAND%"${PROMPT_COMMAND##*[![:space:];]}"}"
		PROMPT_COMMAND="${__sdkman_pc:+$__sdkman_pc;}sdkman_auto_env"
		unset __sdkman_pc ;;
	esac
	sdkman_auto_env
fi
