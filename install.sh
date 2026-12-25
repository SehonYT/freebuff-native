#!/usr/bin/env bash
# freebuff-native installer — run the Freebuff CLI natively on unsupported
# platforms (Termux/Android: 32-bit userland arm64, aarch64, x86_64).
# One-liner: curl -fsSL <repo>/install.sh | bash
set -eu

REPO="https://github.com/SehonYT/freebuff-native"
NATIVE_DIR_DEFAULT="$HOME/freebuff-native"
GLIBC_VERSION="2.31-13+deb11u11"
GLIBC_ARM64_SHA256="baaa9aa184e2f21738c5819055e6740cc5b22f198e3f416e33f82b40ff6933d8"
GLIBC_AMD64_SHA256="05f7264da867b37f4c5ce49266b558ea1e81e05a9464f623152fca70f3550282"
GLIBC_MIRROR="https://deb.debian.org/debian/pool/main/g/glibc"

say() { printf "\033[1;32m[freebuff-native]\033[0m %s\n" "$*"; }
die() { printf "\033[1;31m[freebuff-native] %s\033[0m\n" "$*" >&2; exit 1; }

if [ "${1:-}" = "--interactive" ]; then
  echo "Freebuff Native   /   Termux"
  printf '1  Install or update\n2  Rebuild CLI and launcher\n3  Check existing installation\nq  Cancel\n'
  read -r -p "Choose [1] " choice </dev/tty || die "interactive mode needs a terminal"
  case "$choice" in
    1|"") ;;
    2) export FREEBUFF_REPATCH=1 FREEBUFF_REPAIR=1 ;;
    3) exec bash "$NATIVE_DIR_DEFAULT/doctor.sh" ;;
    q|Q) exit 0 ;;
    *) die "unknown choice" ;;
  esac
fi

# --- bootstrap: curl|bash runs from stdin; fetch the project first ---
if [ -z "${BASH_SOURCE[0]:-}" ] || [ ! -f "$(dirname "$0")/install-binary.mjs" ]; then
  command -v git >/dev/null 2>&1 || die "install git with pkg install git and retry"
  if [ -d "$NATIVE_DIR_DEFAULT/.git" ]; then
    say "refreshing existing checkout..."
    git -C "$NATIVE_DIR_DEFAULT" fetch "$REPO" main &&
      git -C "$NATIVE_DIR_DEFAULT" merge --ff-only FETCH_HEAD ||
      die "could not refresh the checkout. Check your connection and local changes."
  else
    git clone --depth 1 --branch main "$REPO" "$NATIVE_DIR_DEFAULT" ||
      die "clone failed. Check your connection and whether $NATIVE_DIR_DEFAULT contains other files."
  fi
  exec bash "$NATIVE_DIR_DEFAULT/install.sh" --apply
fi

cd "$(dirname "$0")"
NATIVE_DIR="$(pwd)"
if [ "${1:-}" != "--apply" ] && [ -d .git ] && [ -f update.sh ]; then
  exec bash "$NATIVE_DIR/update.sh" --manual
fi
REVISION="$(git rev-parse HEAD 2>/dev/null || echo local)"
if [ "$(cat .installed_revision 2>/dev/null || true)" != "$REVISION" ]; then
  export FREEBUFF_REPATCH=1
fi

# --- platform detection ---
UNAME_M="$(uname -m)"
PREFIX="${FREEBUFF_PREFIX:-${PREFIX:-/data/data/com.termux/files/usr}}"
IS_TERMUX=0
case "$PREFIX" in *com.termux*) IS_TERMUX=1 ;; esac
if [ -n "${TERMUX_VERSION:-}" ]; then IS_TERMUX=1; fi

if [ "$IS_TERMUX" -ne 1 ]; then
  case "$UNAME_M" in
    x86_64|aarch64)
      say "native glibc Linux on $UNAME_M: the official install works directly:"
      say "  npm install -g freebuff"
      say "nothing to patch here; exiting."
      exit 0
      ;;
    *)
      die "unsupported architecture for native installs: $UNAME_M"
      ;;
  esac
fi

TARGET=""; LOADER=""
case "$UNAME_M" in
  aarch64|armv8l)
    TARGET="linux-arm64"; LOADER="ld-linux-aarch64.so.1"
    ;;
  x86_64)
    TARGET="linux-x64"; LOADER="ld-linux-x86-64.so.2"
    say "NOTE: x86_64 Termux is best-effort (loader fix only); arm64 is the tested path."
    ;;
  armv7l|armv7|arm)
    die "this device has a 32-bit ARM kernel; the freebuff binary is 64-bit and cannot run natively (qemu-user would be required, which is out of scope)"
    ;;
  *)
    die "unsupported Termux architecture: $UNAME_M (no matching freebuff release)"
    ;;
esac
export CODEBUFF_BINARY_TARGET="$TARGET"
say "platform: Termux ($UNAME_M), release target: $TARGET"

say "[1/5] Checking dependencies"

# --- dependencies ---
MISSING=""
for t in node npm curl tar xz dpkg-deb patchelf rg; do
  command -v "$t" >/dev/null 2>&1 || MISSING="$MISSING $t"
done
if [ -n "$MISSING" ]; then
  say "installing missing packages:$MISSING"
  pkg install -y nodejs-lts patchelf xz-utils binutils dpkg ripgrep 2>/dev/null || pkg install -y nodejs patchelf xz-utils binutils dpkg ripgrep
fi
# Auto-heal Termux patchelf libc++ symbol mismatch if present
if command -v patchelf >/dev/null 2>&1; then
  if ! patchelf --version >/dev/null 2>&1; then
    say "patchelf is broken on this device (Termux libc++ issue); running pkg upgrade..."
    pkg upgrade -y patchelf libc++ 2>/dev/null || true
  fi
fi
for t in node npm curl tar xz dpkg-deb patchelf rg; do
  command -v "$t" >/dev/null 2>&1 || die "missing dependency even after pkg install: $t"
done


mkdir -p "$NATIVE_DIR/cache"
# Hold a lock across file changes, but never pass its fd to a proxy daemon.
if command -v flock >/dev/null; then
  exec 9>"$NATIVE_DIR/cache/install.lock"
  flock -n 9 || die "another install is running"
fi
# Leave no success marker if this attempt is interrupted.
rm -f .installed_revision
source "$NATIVE_DIR/rollback.sh"
begin_install
say "[2/5] Verifying native runtime"
# --- patched glibc runtime ---
LIBDIR="$NATIVE_DIR/lib"
mkdir -p "$NATIVE_DIR/cache" "$LIBDIR"
if [ "$TARGET" = "linux-arm64" ]; then
  # Deterministic: the prebuilt patched set ships in the repo as a bundle;
  # every file is md5-verified after writing. No device extraction tools.
  node "$NATIVE_DIR/extract-libs.mjs" \
    || die "glibc bundle verification failed; please report the output above"
  DEB_ARCH="arm64"
else
  # Experimental x64 path: plain (unpatched) glibc set from the pinned deb.
  DEB_ARCH="amd64"
  DEB_SHA="$GLIBC_AMD64_SHA256"
  DEB="libc6_${GLIBC_VERSION}_${DEB_ARCH}.deb"
  if [ ! -f "$LIBDIR/.patched" ]; then
    if [ ! -f "$NATIVE_DIR/cache/$DEB" ]; then
      say "downloading glibc ($DEB) from Debian..."
      curl -fsSL --retry 5 --retry-delay 3 -o "$NATIVE_DIR/cache/$DEB" "$GLIBC_MIRROR/$DEB"
    fi
    echo "$DEB_SHA  $NATIVE_DIR/cache/$DEB" | sha256sum -c - >/dev/null 2>&1 \
      || die "glibc package checksum mismatch; please report this with your device details"
    WORK="$(mktemp -d)"
    dpkg-deb -x "$NATIVE_DIR/cache/$DEB" "$WORK"
    for f in "$LOADER" libc.so.6 libpthread.so.0 libdl.so.2 libm.so.6 libresolv.so.2; do
      SRCF="$(find "$WORK" -name "$f" | head -1)"
      [ -n "$SRCF" ] || die "glibc file missing from package: $f"
      cp -L "$SRCF" "$LIBDIR/$f"
    done
    rm -f "$LIBDIR/libc.so"
    chmod 755 "$LIBDIR"/*
    touch "$LIBDIR/.patched"
    rm -rf "$WORK"
    say "glibc set installed in $LIBDIR"
  else
    say "glibc set already present in $LIBDIR"
  fi
fi

# --- check the bundled loader before installing the launcher ---
[ -f "$LIBDIR/$LOADER" ] || die "dynamic loader missing at $LIBDIR/$LOADER; re-run install.sh"
chmod u+rx "$LIBDIR" 2>/dev/null || true
chmod 755 "$LIBDIR/$LOADER" 2>/dev/null || true
case "$(head -c 4 "$LIBDIR/$LOADER" | od -An -tx1 | tr -d ' \n')" in
  7f454c46) : ;;
  *) die "$LIBDIR/$LOADER is not an ELF file; re-run install.sh" ;;
esac

# env itself can already have termux-exec preloaded. Start a second env
# without the hook so the kernel executes glibc directly, as the CLI needs.
# Start Node clean too, since it later execs the patched CLI for verification.
clean_exec() {
  env -u LD_PRELOAD -u LD_LIBRARY_PATH -u LD_AUDIT -u LD_DEBUG -u LD_BIND_NOW "$@"
}

# glibc 2.31 prints usage and exits 127 when --list has no executable.
KERNEL_PROBE_RC=0
KERNEL_PROBE="$(clean_exec env "$LIBDIR/$LOADER" --list 2>&1)" || KERNEL_PROBE_RC=$?
case "$KERNEL_PROBE_RC:$KERNEL_PROBE" in
  127:*"Usage: ld.so"*|0:*"Usage: ld.so"*) : ;;
  *)
    TERMUX_REL="${TERMUX_APK_RELEASE:-unknown}"
    ANDROID_REL="$(getprop ro.build.version.release 2>/dev/null || echo unknown)"
    ANDROID_SDK="$(getprop ro.build.version.sdk 2>/dev/null || echo unknown)"
    say "64-bit execution probe failed (exit $KERNEL_PROBE_RC). Diagnostics:"
    say "  uname -m:   $(uname -m)"
    say "  kernel:     $(uname -r)"
    say "  android:    $ANDROID_REL (sdk $ANDROID_SDK)"
    say "  termux:     ${TERMUX_VERSION:-unknown} ($TERMUX_REL)"
    say "  abilist:    $(getprop ro.product.cpu.abilist 2>/dev/null || echo unknown)"
    say "  abilist64:  $(getprop ro.product.cpu.abilist64 2>/dev/null || echo unknown)"
    say "  loader:     $(ls -ld "$LIBDIR" "$LIBDIR/$LOADER" 2>&1 | tr '\n' ' ' || echo missing)"
    say "  probe out:  ${KERNEL_PROBE:-<none>}"
    case "$KERNEL_PROBE" in
      *"Could not find a PHDR"*)
        die "Android's linker could not load $LOADER. This does not establish a 64-bit CPU limitation. Report the diagnostics above and your Termux version and install source."
        ;;
      *"Permission denied"*)
        if [ "$TERMUX_REL" = "GOOGLE_PLAY" ]; then
          die "Google Play Termux blocks direct execution of $LOADER from app storage (Android 10+ W^X). Back up your Termux files, uninstall the Play Store build, and install Termux from F-Droid or GitHub Releases."
        fi
        die "direct execution of $LOADER was denied. If you use Termux from Google Play (or a build targeting Android 10+ / API 29+), switch to the F-Droid or GitHub Releases build. Otherwise check file permissions and whether $LIBDIR is mounted noexec."
        ;;
      *) die "could not verify the $TARGET loader ($LOADER). Report the diagnostics above and your Termux version and install source." ;;
    esac
    ;;
esac

say "[3/5] Preparing launcher"
# --- official npm launcher package (npm refuses android/arm) ---
LAUNCHER_DIR="$PREFIX/lib/node_modules/freebuff"
mkdir -p "$NATIVE_DIR/cache"
curl -fsSL --max-time 60 https://registry.npmjs.org/freebuff/latest -o "$NATIVE_DIR/cache/freebuff-latest.json"
LATEST_VER="$(sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$NATIVE_DIR/cache/freebuff-latest.json" | head -1)"
INSTALLED_VER="$(sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$LAUNCHER_DIR/package.json" 2>/dev/null | head -1)"
say "launcher package: installed=${INSTALLED_VER:-none} latest=$LATEST_VER"
[ -n "$LATEST_VER" ] || die "cannot resolve latest freebuff version from npm"
if [ "${FREEBUFF_REPAIR:-0}" = 1 ] || [ "$INSTALLED_VER" != "$LATEST_VER" ] || [ ! -f "$LAUNCHER_DIR/index.js" ] || [ ! -f "$LAUNCHER_DIR/.native-ready" ]; then
  say "installing the freebuff npm launcher package (npm blocks android/arm, doing it manually)..."
  VER="$LATEST_VER"
  curl -fsSL --retry 3 -o "$NATIVE_DIR/cache/freebuff-npm.tgz" "https://registry.npmjs.org/freebuff/-/freebuff-$VER.tgz"
  rm -rf "$LAUNCHER_DIR"
  mkdir -p "$LAUNCHER_DIR"
  tar -xzf "$NATIVE_DIR/cache/freebuff-npm.tgz" -C "$LAUNCHER_DIR" --strip-components=1
  (cd "$LAUNCHER_DIR" && npm install --omit=dev --force --no-audit --no-fund >/dev/null 2>&1) \
    || (cd "$LAUNCHER_DIR" && npm install --omit=dev --force --no-audit --no-fund)
fi
node "$NATIVE_DIR/fix-launcher.mjs" || {
  rm -f "$LAUNCHER_DIR/.native-ready"
  die "launcher patch failed"
}
touch "$LAUNCHER_DIR/.native-ready"

# --- the binary itself (official release, patched for this device) ---
say "[4/5] Checking CLI release and applying patches"
clean_exec node "$NATIVE_DIR/install-binary.mjs" || die "binary install/patch failed"

# --- ripgrep setup for code_search ---
mkdir -p "$HOME/.config/manicode"
ln -sf "$PREFIX/bin/rg" "$HOME/.config/manicode/rg"

# --- wrapper ---
mkdir -p "$HOME/.local/bin"
sed -e "s|@NATIVE_DIR@|$NATIVE_DIR|g" -e "s|@PREFIX@|$PREFIX|g" \
    -e "s|@TARGET@|$TARGET|g" -e "s|@LOADER@|$LOADER|g" \
    "$NATIVE_DIR/wrapper.sh" > "$HOME/.local/bin/freebuff"
chmod 755 "$HOME/.local/bin/freebuff"
bash -n "$HOME/.local/bin/freebuff" || die "generated wrapper failed syntax check"
if [ -d "$PREFIX/bin" ]; then
  ln -sf "$HOME/.local/bin/freebuff" "$PREFIX/bin/freebuff"
fi

case ":$PATH:" in
  *":$HOME/.local/bin:"*|*":$PREFIX/bin:"*) ;;
  *) say "NOTE: add ~/.local/bin to PATH to use the freebuff command" ;;
esac

# --- final verification through the real entry point ---
say "[5/5] Testing the installed command"
export FREEBUFF_AUTO_UPDATE=0
if ! VER="$("$HOME/.local/bin/freebuff" --version 9>&- 2>/dev/null)" || [ -z "$VER" ]; then
  die "verification failed: the patched CLI did not run; please report this"
fi
VER="${VER##*$'\n'}"
printf "%s\n" "$REVISION" > .installed_revision
say "installed: freebuff $VER ($TARGET, native, patched)"
say "sign in with: freebuff login   — then start it in a project with: freebuff"
