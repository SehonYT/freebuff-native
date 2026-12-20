<img src="docs/mark.svg" width="68" alt="Freebuff Native logo">

# Freebuff Native

[![Checks](https://github.com/SehonYT/freebuff-native/actions/workflows/checks.yml/badge.svg)](https://github.com/SehonYT/freebuff-native/actions/workflows/checks.yml)
[![Release](https://img.shields.io/github/v/release/SehonYT/freebuff-native)](https://github.com/SehonYT/freebuff-native/releases)
[![License](https://img.shields.io/badge/license-MIT-c1ff68)](LICENSE)

**AI coding in Termux, without root or emulation.** [Quick start](https://sehonyt.github.io/freebuff-native/) · [Changelog](CHANGELOG.md)

Run the Freebuff CLI in Termux on Android. This unofficial installer downloads
the CLI, checks the release archive against the published checksum, and
patches it to run with a private glibc runtime.

## Install or repair

Use Termux from **F-Droid or GitHub Releases** (not Google Play) with an
ARM64 kernel that permits direct execution of 64-bit binaries. A 32-bit
Termux shell can work on a compatible kernel. Android x86_64 support is
experimental. On regular ARM64 or x86_64 Linux with glibc, use
`npm install -g freebuff` instead.

Run these commands in Termux. The installer uses Git, installs missing
dependencies with `pkg`, and sets up the launcher under `~/.local/bin`.

```bash
pkg install git curl
curl -fsSL https://raw.githubusercontent.com/SehonYT/freebuff-native/main/install.sh | bash
```

**If an install or update fails, repeat the same install command.** It
refreshes the checkout at `~/freebuff-native` and retries the installation.
Keep the folder and your sign-in state. If Git reports a conflict, review
`git -C ~/freebuff-native status` and save your edits before retrying.

If your shell cannot find `freebuff`, add `export PATH="$HOME/.local/bin:$PATH"`
to your shell profile and restart the shell.

For a guided menu, use this command after installing Git and curl.

```bash
curl -fsSL https://raw.githubusercontent.com/SehonYT/freebuff-native/main/install.sh | bash -s -- --interactive
```

## Use and update

```bash
freebuff --version
freebuff login
freebuff
```

Run `freebuff` from a project directory. Run `freebuff update` to check for
patches and the latest CLI release immediately. If the launcher itself is
broken, use the install command above.

The launcher checks for patch updates in the background every six hours.
Set `FREEBUFF_AUTO_UPDATE=0` to disable background checks or set
`FREEBUFF_UPDATE_INTERVAL` to the interval in seconds.

## Check and recover

<img src="docs/demo.gif" width="520" alt="Terminal demo of all five local diagnostic checks passing">

| Command | What it does |
| --- | --- |
| `freebuff doctor` | Checks tools, patch revision, launcher hook, CLI startup and wrapper presence. |
| `freebuff doctor --report` | Prints fixed labels and results for a bug report. Nothing is uploaded. |
| `freebuff repair` | Fetches patches and rebuilds the launcher and binary, even at the current version. |

Before replacing files the installer makes a temporary local backup. Allow
space for an extra copy of the installed binary and launcher. On an ordinary
installer error it restores the managed files. This does not roll back Git
history or system packages. After an abrupt device shutdown, rerun the
installer. Sign-in files are outside the backup and restore list.

## How it works

The installer patches the binary for Android syscall compatibility and
checks that it starts. The wrapper configures Termux ripgrep, starts a
local HTTP proxy on loopback for DNS resolution, and hooks the npm launcher
to patch staged CLI updates. The default proxy port is 8975. Override it
with `FREEBUFF_PROXY_PORT`.

Runtime files, backups and download caches live in the checkout. Freebuff
keeps its binary and configuration under `~/.config/manicode`.

## Troubleshooting

- **`Permission denied` on `ld-linux-aarch64.so.1`** — usually caused by
  the Google Play build of Termux, which targets Android 10+ (API 29+) where
  SELinux W^X blocks direct execution of native binaries from app storage.
  Back up your files, uninstall the Play Store build, and install Termux
  from F-Droid or GitHub Releases. If you are already on F-Droid or GitHub,
  check that `~/freebuff-native/lib/ld-linux-aarch64.so.1` is executable and
  not on a `noexec` mount.
- **PHDR errors** — retry with the latest installer. Android's linker cannot
  load the bundled glibc loader directly.
- **Bad system call** — run the repair command. A new CLI release may
  require a patch for an additional syscall.
- **Reporting a problem** — include the failed step and error text. Remove
  account details, private paths, credentials and other sensitive data
  before posting logs.

## License

Project code is licensed under the [MIT License](LICENSE). This project is
independent of Freebuff and CodebuffAI.

The ARM64 runtime contains modified and unmodified libraries from Debian
`libc6_2.31-13+deb11u11_arm64.deb` (LGPL-2.1+). The package source and
checksum are specified in `install.sh`. The runtime patches are in
`patch-robust.mjs` and `patch-libc-syscall.mjs`.
