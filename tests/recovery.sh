#!/usr/bin/env bash
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/private-user" PREFIX="$tmp/prefix" NATIVE_DIR="$tmp/native"
export FREEBUFF_PREFIX="$PREFIX"
mkdir -p "$NATIVE_DIR/cache" "$PREFIX/lib/node_modules/freebuff" "$HOME/.config/manicode"
echo previous > "$HOME/.config/manicode/freebuff"
echo private-token > "$HOME/.config/manicode/auth.json"
echo original > "$PREFIX/lib/node_modules/freebuff/index.js"
set +e
(
  set -e
  source "$root/rollback.sh"
  begin_install
  echo replacement > "$HOME/.config/manicode/freebuff"
  echo new > "$NATIVE_DIR/freebuff.md5"
  echo broken > "$PREFIX/lib/node_modules/freebuff/index.js"
  exit 42
)
rc=$?
set -e
[[ $rc = 42 ]]
grep -qx previous "$HOME/.config/manicode/freebuff"
grep -qx private-token "$HOME/.config/manicode/auth.json"
grep -qx original "$PREFIX/lib/node_modules/freebuff/index.js"
[[ ! -e "$NATIVE_DIR/freebuff.md5" ]]
(
  source "$root/rollback.sh"
  begin_install
  echo success > "$NATIVE_DIR/freebuff.md5"
)
grep -qx success "$NATIVE_DIR/freebuff.md5"
if report=$(bash "$root/doctor.sh" --report 2>&1); then exit 1; fi
[[ "$report" == *'[fail]'* && "$report" != *private* && "$report" != *"$tmp"* ]]
echo "Rollback and report checks passed"
