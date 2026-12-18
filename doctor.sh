#!/usr/bin/env bash
# Only print fixed labels and status. Never include raw subprocess output.
set -u
dir="$(cd "$(dirname "$0")" && pwd)"
prefix="${FREEBUFF_PREFIX:-${PREFIX:-/data/data/com.termux/files/usr}}"
bin="$HOME/.config/manicode/freebuff"
failures=0
check() {
  local label="$1"
  shift
  if "$@" </dev/null >/dev/null 2>&1; then
    printf '[ok]   %s\n' "$label"
  else
    printf '[fail] %s\n' "$label"
    failures=$((failures+1))
  fi
}
deps() {
  local cmd
  for cmd in node npm curl git tar xz dpkg-deb patchelf rg timeout; do
    command -v "$cmd" || return 1
  done
  patchelf --version
}
revision() {
  local current
  current=$(git -C "$dir" rev-parse HEAD) || return 1
  [[ $(cat "$dir/.installed_revision") == "$current" ]]
}
launcher() {
  local package="$prefix/lib/node_modules/freebuff"
  test -f "$package/index.js" && grep -q FREEBUFF_NATIVE_HOOK "$package/launcher.js"
}
binary() {
  local digest
  digest=$(md5sum "$bin") || return 1
  [[ ${digest%% *} == "$(cat "$dir/freebuff.md5")" ]] &&
    timeout 30 "$bin" --version
}
unset LD_PRELOAD LD_LIBRARY_PATH LD_AUDIT LD_DEBUG LD_BIND_NOW
printf 'Freebuff Native / local checks\n'
check 'Termux dependencies' deps
check 'Patch revision' revision
check 'Launcher hook' launcher
check 'CLI checksum and startup' binary
check 'Command wrapper' test -x "$HOME/.local/bin/freebuff"
if ((failures)); then
  if [[ ${1:-} != --report ]]; then
    echo 'Run freebuff repair. If the wrapper is missing, rerun the installer.'
  fi
  exit 1
fi
