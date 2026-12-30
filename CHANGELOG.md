# Changelog

## 1.0.1

- On Debian and Fedora, offer to add the Adoptium repository and install
  Eclipse Temurin 8, instead of only printing a link.
- Install OpenWebStart on Fedora and on Arch without an AUR helper by unpacking
  the official package. OpenWebStart publishes no .rpm, so the Fedora install
  previously failed.
- `uninstall.sh` says how to remove the Adoptium repository and an unpacked
  OpenWebStart.
- Tested with EBS 12.2 on Arch, Debian 12 and Fedora 45, and with Firefox.
- Document the Java security prompt and using the EBS home page URL.

## 1.0.0

First release.

- `forms-launcher` command: open an EBS instance, wait for the Forms download
  and start it with Java 8 and the OpenWebStart engine.
- Fixes for the `clientBrowser` check, OpenWebStart closing Forms after a few
  seconds, and the accessibility-bridge freeze on dialogs.
- Stops Java when a Forms session ends, instead of leaving it running.
- Recognises `frmservlet` downloads by name, so browsers open them with
  forms-launcher instead of a text editor.
- Installer for Debian/Ubuntu, Arch and Fedora families; uninstaller.
- `doctor`, `list`, `last`, `wait`, `run` and `clean` subcommands.
