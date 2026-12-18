# Sourced by install.sh. Only snapshot files managed by this installer.
begin_install() {
  local conf="$HOME/.config/manicode" i file
  managed=("$NATIVE_DIR/lib" "$NATIVE_DIR/bak" "$NATIVE_DIR/freebuff.md5"
    "$NATIVE_DIR/freebuff.patch-version" "$HOME/.local/bin/freebuff"
    "$PREFIX/lib/node_modules/freebuff" "$PREFIX/bin/freebuff"
    "$conf/freebuff" "$conf/tree-sitter.wasm" "$conf/freebuff-metadata.json" "$conf/rg")
  snapshot="$(mktemp -d "$NATIVE_DIR/cache/rollback.XXXXXXXX")"
  for i in "${!managed[@]}"; do
    file="${managed[i]}"
    if [[ -e "$file" || -L "$file" ]]; then
      cp -a "$file" "$snapshot/$i" || {
        rm -rf "$snapshot"
        die "cannot back up installed files. Check available space."
      }
    fi
  done
  trap 'finish_install $?' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
}
finish_install() {
  local status="$1" i file failed=0
  trap - EXIT INT TERM
  if ((status != 0)); then
    for i in "${!managed[@]}"; do
      file="${managed[i]}"
      if [[ -e "$snapshot/$i" || -L "$snapshot/$i" ]]; then
        rm -rf "$file" && cp -a "$snapshot/$i" "$file" || failed=1
      else
        rm -rf "$file" || failed=1
      fi
    done
    if ((failed)); then
      echo "Recovery incomplete. Backup retained at $snapshot" >&2
      exit "$status"
    fi
    echo "Restored pre-install files. Rerun the installer to retry." >&2
  fi
  rm -rf "$snapshot"
  exit "$status"
}
