#!/usr/bin/env bash
# Shows upstream SDKMAN CLI commits since the ones recorded in UPSTREAM, then lists
# Windows post-install hooks that do more than this port's plain extract.
set -euo pipefail
cd "$(dirname "$0")/.."
api=https://api.sdkman.io/2
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

grep -v '^#' UPSTREAM | while read -r repo sha path; do
	git clone -q --filter=blob:none --no-checkout "https://github.com/sdkman/$repo.git" "$tmp/$repo"
	echo "== $repo: commits touching $path since ${sha:0:7}"
	git -C "$tmp/$repo" log --oneline "$sha..HEAD" -- "$path"
	echo "   head is $(git -C "$tmp/$repo" rev-parse HEAD)"
done

echo "== Windows hooks for default versions that are not a plain move or tar repack"
for c in $(curl -sf "$api/candidates/all" | tr ',' ' '); do
	v=$(curl -sf "$api/candidates/default/$c") || continue
	[ "$(curl -sf "$api/candidates/validate/$c/$v/windowsx64")" = valid ] || continue
	hook=$(curl -sf "$api/hooks/post/$c/$v/windowsx64" | grep -v -e '^\s*#' -e '__sdkman_echo' -e '^\s*$')
	case "$hook" in
	*'mv -f "$binary_input" "$zip_output"'*) [ "$(wc -l <<<"$hook")" -le 3 ] && continue ;;
	*'tar zxf "$binary_input"'*'zip -qyr "$zip_output"'*) continue ;;
	esac
	echo "   $c $v: $api/hooks/post/$c/$v/windowsx64"
done
