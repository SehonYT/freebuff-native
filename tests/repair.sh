#!/usr/bin/env bash
# Exercise the real bootstrap and updater against a disposable local origin.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" FREEBUFF_UPDATE_INTERVAL=0
mkdir -p "$HOME"
repo="$tmp/origin"
clone="$HOME/freebuff-native"
git init -q -b main "$repo"
cd "$repo"
git config user.name Test
git config user.email test@example.invalid
cp "$root/update.sh" .
touch install-binary.mjs
cat > install.sh <<'SCRIPT'
set -eu
cd "$(dirname "$0")"
[ "$1" = --apply ]
[ ! -e "$HOME/fail" ] || exit 42
git rev-parse HEAD > .installed_revision
SCRIPT
git add .
git commit -qm initial
sed "s|^REPO=.*|REPO=\"file://$repo\"|" "$root/install.sh" > "$tmp/bootstrap"
bash < "$tmp/bootstrap"
cd "$clone"
touch keep
git -C "$repo" commit --allow-empty -qm next
touch "$HOME/fail"
if bash < "$tmp/bootstrap"; then exit 1; fi
[ "$(git rev-parse HEAD)" = "$(git -C "$repo" rev-parse HEAD)" ]
[ "$(cat .installed_revision)" != "$(git rev-parse HEAD)" ]
if bash update.sh --manual; then exit 1; fi
if bash update.sh --background; then exit 1; fi
grep -q 'Update failed' .update_notice
rm "$HOME/fail"
bash update.sh --background
grep -q 'Patch updated' .update_notice
[ "$(cat .installed_revision)" = "$(git rev-parse HEAD)" ]
git -C "$repo" commit --allow-empty -qm final
bash update.sh --manual
[ "$(cat .installed_revision)" = "$(git -C "$repo" rev-parse HEAD)" ]
[ -f keep ]
echo 'Repair tests passed'
