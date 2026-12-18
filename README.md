# freebuff-native

Run the Freebuff CLI in Termux on Android. This unofficial installer downloads
the CLI, checks the release archive against the published checksum, and
patches it to run with a private glibc runtime.

## Install or repair

Use Termux with an ARM64 kernel that permits direct execution of 64-bit
binaries. A 32-bit Termux shell can work on a compatible kernel. Android
x86_64 support is experimental. On regular ARM64 or x86_64 Linux with glibc,
use `npm install -g freebuff` instead.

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

## How it works

The installer patches the binary for Android syscall compatibility and
checks that it starts. The wrapper configures Termux ripgrep, starts a
local HTTP proxy on loopback for DNS resolution, and hooks the npm launcher
to patch staged CLI updates. The default proxy port is 8975. Override it
with `FREEBUFF_PROXY_PORT`.

Runtime files, backups and download caches live in the checkout. Freebuff
keeps its binary and configuration under `~/.config/manicode`.

## Troubleshooting

- **PHDR or permission errors** — retry with the latest installer. Android
  may restrict direct execution even on a 64-bit device.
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
