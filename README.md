# macos9.sh

[한국어](README.ko.md)

One script that runs Mac OS 9.2.2 on QEMU on a Mac, in a native full screen
Space that covers the whole display (notch included) at an exact 2x scale.

The first run builds a patched QEMU, downloads the Mac OS 9.2.2 Universal
Install CD from Macintosh Garden and boots the installer. After the one-time
install, every run boots straight into Mac OS 9.

## Requirements

- macOS on a Retina display (made for notched MacBooks)
- [Homebrew](https://brew.sh)
- Xcode or the Command Line Tools (`xcode-select --install`)
- About 2 GB of free disk space

The script installs whichever of these Homebrew packages are missing; it does
not upgrade packages you already have:

`ninja` `pkgconf` `glib` `pixman` `libslirp` `dtc` `capstone` `netatalk`

## Install

```sh
git clone https://github.com/rainygirl/macos9-sh.git
cd macos9-sh
./macos9.sh
```

The installer CD boots. Then:

1. Open the MacOS9Lives CD > Applications > Drive Setup, select the blank ATA
   disk and click Initialize.
2. Run Apple Software Restore from the CD and restore MacOS9Lives.img onto that
   disk.
3. Choose Special > Shut Down.

Run `./macos9.sh` again to boot Mac OS 9. Ctrl+Alt+G releases the mouse and
Cmd+F leaves full screen.

## Shared folder

The `shared` folder next to the script is shared with Mac OS 9 while it runs
(AFP via netatalk, reachable only from the VM). In Mac OS 9:

1. Apple menu > Chooser, then click AppleShare.
2. Click Server IP Address, enter `10.0.2.2:5480` and click Connect.
3. Choose Guest and click Connect.
4. In "Select the items you want to use", click `shared` to select it and click
   OK. Ticking its checkbox only mounts it at every startup; it must also be
   selected.
5. Close Chooser. The `shared` volume appears on the desktop below the startup
   disk; double-click it to open the host's `shared` folder.

## License

MIT. The files in `patches/` modify QEMU 11.1.3 and remain under the licenses
of the QEMU files they change.

## AI Disclaimer

This application was produced by a human working with Claude.
