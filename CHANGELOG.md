# Freebuff Native v1.0.0

This is the first tagged release of the Termux installer. The Freebuff CLI
has its own version number and is downloaded separately.

- Run `freebuff doctor` for five local checks or add `--report` for a short result you can review and share.
- Run `freebuff repair` to rebuild a broken launcher and CLI without deleting the checkout.
- Choose a guided install with `--interactive` or use the unattended installer with five progress stages.
- Failed installs restore managed files from a temporary backup. Git revisions and system packages are outside rollback.
- Automated checks cover patching, runtime extraction, retry behavior, rollback and diagnostic output.

## Install or upgrade

```bash
pkg install git curl
curl -fsSL https://raw.githubusercontent.com/SehonYT/freebuff-native/main/install.sh | bash
```

ARM64 Android is the primary target. Android x86_64 remains experimental.
