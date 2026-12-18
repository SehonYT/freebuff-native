#!/usr/bin/env bash
# update.sh - update the freebuff-native patch from GitHub, then re-apply it.
#
# Two modes:
#   --manual      check, pull and reinstall; prints what it is doing
#   --background  cheap throttled check used on launch; silent unless it updates
#
# git on Termux is a bionic binary and resolves DNS natively, so it must NOT be
# forced through the local CONNECT proxy (that proxy only serves glibc CLIs and
# may not even be running yet). Direct first, proxy only as a retry.
set -u

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODE="${1:---manual}"
PORT="${FREEBUFF_PROXY_PORT:-8975}"

say()  { printf "\033[1;32m[freebuff-native]\033[0m %s\n" "$*"; }
warn() { printf "\033[1;33m[freebuff-native]\033[0m %s\n" "$*" >&2; }
die()  { printf "\033[1;31m[freebuff-native] %s\033[0m\n" "$*" >&2; exit 1; }
quiet() { [ "$MODE" = "--manual" ] || return 0; "$@"; }

# --- prerequisites -----------------------------------------------------------
command -v git >/dev/null 2>&1 || die "git is not installed (pkg install git)"

if [ ! -d "$DIR/.git" ]; then
  if [ "$MODE" = "--manual" ]; then
    die "$DIR is not a git checkout, so it cannot self-update.
Reinstall it with:
  curl -fsSL https://raw.githubusercontent.com/SehonYT/freebuff-native/main/install.sh | bash"
  fi
  exit 0
fi

# --- throttling (background mode only) ---------------------------------------
if [ "$MODE" = "--background" ]; then
  CHECK_FILE="$DIR/.last_update_check"
  INTERVAL="${FREEBUFF_UPDATE_INTERVAL:-21600}"
  NOW="$(date +%s 2>/dev/null || echo 0)"
  if [ -f "$CHECK_FILE" ] && [ "$NOW" -gt 0 ]; then
    LAST="$(cat "$CHECK_FILE" 2>/dev/null || echo 0)"
    case "$LAST" in ""|*[!0-9]*) LAST=0 ;; esac
    if [ $((NOW - LAST)) -lt "$INTERVAL" ] 2>/dev/null; then exit 0; fi
  fi
  [ "$NOW" -gt 0 ] 2>/dev/null && printf "%s" "$NOW" > "$CHECK_FILE" 2>/dev/null
fi

# --- fetch, direct first then via the local proxy ----------------------------
# Report the real git error instead of a bare exit code.
git_fetch() {
  # $1 = "" for direct, "proxy" to force the local CONNECT proxy
  if [ "$1" = "proxy" ]; then
    HTTPS_PROXY="http://127.0.0.1:$PORT" HTTP_PROXY="http://127.0.0.1:$PORT" \
      GIT_TERMINAL_PROMPT=0 timeout 45 git -C "$DIR" fetch --quiet origin main
  else
    env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy \
      -u ALL_PROXY -u all_proxy GIT_TERMINAL_PROMPT=0 \
      timeout 45 git -C "$DIR" fetch --quiet origin main
  fi
}

FETCH_LOG="$(mktemp 2>/dev/null || echo "${TMPDIR:-/tmp}/fb-fetch.$$")"
FETCH_OK=0
if git_fetch "" 2>"$FETCH_LOG"; then
  FETCH_OK=1
elif (exec 3<>/dev/tcp/127.0.0.1/$PORT) 2>/dev/null && git_fetch proxy 2>>"$FETCH_LOG"; then
  # proxy path only matters when direct DNS is unavailable
  FETCH_OK=1
fi

if [ "$FETCH_OK" -ne 1 ]; then
  ERRTXT="$(tail -n 3 "$FETCH_LOG" 2>/dev/null)"
  rm -f "$FETCH_LOG"
  if [ "$MODE" = "--background" ]; then exit 0; fi
  warn "could not reach GitHub to check for patch updates."
  [ -n "$ERRTXT" ] && printf "  git said: %s\n" "$ERRTXT" >&2

  die "update failed. The local checkout was left unchanged."
fi
rm -f "$FETCH_LOG"

LOCAL="$(git -C "$DIR" rev-parse HEAD 2>/dev/null || echo none)"
REMOTE="$(git -C "$DIR" rev-parse FETCH_HEAD)" || die "cannot read fetched revision"
if [ "$LOCAL" != "$REMOTE" ]; then
  git -C "$DIR" merge --ff-only --quiet "$REMOTE" ||
    die "cannot fast-forward. Check local changes with git -C $DIR status."
fi
REVISION="$(git -C "$DIR" rev-parse HEAD)" || die "cannot read checkout revision"
if [ "$MODE" = "--background" ] && [ "$(cat "$DIR/.installed_revision" 2>/dev/null)" = "$REVISION" ]; then
  exit 0
fi

# A successful fetch is not a successful install. Retry until verified.
quiet say "applying patch and checking the CLI release..."
if ! bash "$DIR/install.sh" --apply; then
  if [ "$MODE" = "--background" ]; then
    printf '%s\n' '[freebuff-native] Update failed. Run freebuff update to retry.' > "$DIR/.update_notice"
  fi
  die "installation failed. Run freebuff update to retry."
fi
if [ "$MODE" = "--background" ]; then
  printf '[freebuff-native] Patch updated to %.8s.\n' "$REVISION" > "$DIR/.update_notice"
else
  rm -f "$DIR/.update_notice"
  say "updated to ${REVISION:0:8}."
fi
