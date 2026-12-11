#!/bin/sh
# One-shot Mac OS 9 on QEMU for notched MacBooks.
#   First run : installs build deps, downloads + patches + builds QEMU,
#               downloads the Mac OS 9.2.2 installer (Macintosh Garden),
#               creates a disk and boots the installer.
#   After the one-time install: boots straight into Mac OS 9.
#
# The patched QEMU shows the guest at exactly 2x over the whole panel
# (notch included) inside a native macOS full screen Space.
set -eu

DIR=$(cd "$(dirname "$0")" && pwd)
QEMU_VER=11.1.3
QEMU_SHA256=5a8289c7940dc77d3873c81a6c29ba3afe1446fc9d36e77fa1658cdbecb84b22
PATCH="$DIR/patches/qemu-$QEMU_VER-macos9.patch"
PREFIX="$DIR/qemu"
BUILD="$DIR/.build"
QEMU="$PREFIX/bin/qemu-system-ppc"
STAMP="$PREFIX/.patch-sha256"

IMG="$DIR/macos9.img"
ISO="$DIR/Mac_OS_9.2.2_Universal_Install.iso"
ISO_SIZE=521435136
# Macintosh Garden mirrors of "Mac OS 9.2.2 Universal Install 2014".
ISO_URLS="https://gardenmirror.oldapplestuff.com/apps/Mac_OS_9.2.2_Universal_Install.iso
https://old.mac.gdn/apps/Mac_OS_9.2.2_Universal_Install.iso"
DISK_SIZE=${DISK_SIZE:-8g}
INSTALLING="$DIR/.installing"

# Host folder shared with Mac OS 9 over AFP (netatalk, localhost only).
# In Mac OS 9: Chooser > AppleShare > Server IP Address: 10.0.2.2:5480
SHARE="$DIR/shared"
AFP_DIR="$DIR/.afp"
AFP_PORT=5480

# Guest resolution = screen size in points (shown at 2x on Retina). The width
# is rounded up to a multiple of 32: Mac OS 9 draws skewed with row sizes that
# are not 32-byte aligned. The extra pixel or so is cropped at the edges.
screen_points() {
  osascript -l JavaScript -e \
    'ObjC.import("AppKit"); var f=$.NSScreen.mainScreen.frame; Math.round(f.size.width)+"x"+Math.round(f.size.height)'
}
if [ -z "${RES:-}" ]; then
  RES=$(screen_points)
  RES="$(( (${RES%x*} + 31) / 32 * 32 ))x${RES#*x}"
fi

log() { printf '\033[1m==> %s\033[0m\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }
sha256() { shasum -a 256 "$1" | cut -d' ' -f1; }

# ---------------------------------------------------------------- QEMU build
pick_sdk() {
  # Some Command Line Tools SDKs cannot be linked by the installed ld;
  # use the first SDK that can build a trivial program.
  t=$(mktemp -d)
  printf 'int main(void){return 0;}\n' > "$t/t.c"
  for sdk in "$(xcrun --show-sdk-path 2>/dev/null || true)" \
             $(ls -d /Applications/Xcode*.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX[0-9]*.sdk \
                     /Library/Developer/CommandLineTools/SDKs/MacOSX[0-9]*.sdk 2>/dev/null | sort -rV); do
    [ -d "$sdk" ] || continue
    if SDKROOT="$sdk" cc "$t/t.c" -o "$t/t" 2>/dev/null; then
      rm -rf "$t"; echo "$sdk"; return 0
    fi
  done
  rm -rf "$t"; return 1
}

build_qemu() {
  command -v brew >/dev/null || die "Homebrew is required (https://brew.sh)"
  xcode-select -p >/dev/null 2>&1 || die "install Xcode or run: xcode-select --install"

  # Install only what is missing (never upgrade the user's packages).
  missing=""
  for f in ninja pkgconf glib pixman libslirp dtc capstone; do
    brew list --formula "$f" >/dev/null 2>&1 || missing="$missing $f"
  done
  if [ -n "$missing" ]; then
    log "Installing build dependencies:$missing"
    # shellcheck disable=SC2086
    HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1 brew install --quiet $missing
  fi

  SDK=$(pick_sdk) || die "no usable macOS SDK found"
  log "Using SDK $SDK"
  export SDKROOT="$SDK"

  mkdir -p "$BUILD"
  tarball="$BUILD/qemu-$QEMU_VER.tar.xz"
  if [ ! -f "$tarball" ] || [ "$(sha256 "$tarball")" != "$QEMU_SHA256" ]; then
    log "Downloading QEMU $QEMU_VER"
    curl -fL --progress-bar -o "$tarball" "https://download.qemu.org/qemu-$QEMU_VER.tar.xz"
    [ "$(sha256 "$tarball")" = "$QEMU_SHA256" ] || die "QEMU tarball checksum mismatch"
  fi

  src="$BUILD/qemu-$QEMU_VER"
  rm -rf "$src"
  log "Extracting and patching"
  tar -xf "$tarball" -C "$BUILD"
  patch -d "$src" -p1 -s < "$PATCH"

  # Mac OS 9's VGA driver only knows a fixed table of modes: turn its three
  # 1440x900 entries into the screen size. QEMU then advertises only 1440x900
  # (-device VGA,xmax=1440,ymax=900), so that is the one mode Mac OS 9 sees.
  python3 -I -c '
import struct, sys
p, w, h = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
d = bytearray(open(p, "rb").read())
for o in (16956, 16964, 16972):
    if d[o:o+8] != struct.pack(">II", 1440, 900):
        sys.exit("unexpected qemu_vga.ndrv layout at %d" % o)
    d[o:o+8] = struct.pack(">II", w, h)
open(p, "wb").write(d)
' "$src/pc-bios/qemu_vga.ndrv" "${RES%x*}" "${RES#*x}"

  log "Configuring"
  mkdir -p "$src/build"
  (cd "$src/build" && ../configure --prefix="$PREFIX" --target-list=ppc-softmmu \
      --enable-cocoa --disable-docs --disable-gtk --disable-sdl --disable-vnc \
      --disable-tools --disable-guest-agent >/dev/null)

  log "Building (a few minutes)"
  make -C "$src/build" -j"$(sysctl -n hw.ncpu)" >/dev/null
  rm -rf "$PREFIX"
  make -C "$src/build" install >/dev/null
  printf '%s %s\n' "$(sha256 "$PATCH")" "$RES" > "$STAMP"
  rm -rf "$src"
}

if [ ! -x "$QEMU" ] || [ "$(cat "$STAMP" 2>/dev/null)" != "$(sha256 "$PATCH") $RES" ]; then
  build_qemu
fi

# ---------------------------------------------------------------- disk image
fetch_iso() {
  for url in $ISO_URLS; do
    log "Downloading Mac OS 9.2.2 installer from $url"
    if curl -fL --progress-bar -A "Mozilla/5.0" -C - -o "$ISO.part" "$url" &&
       [ "$(stat -f %z "$ISO.part")" = "$ISO_SIZE" ]; then
      mv "$ISO.part" "$ISO"
      return 0
    fi
  done
  die "could not download the Mac OS 9 installer"
}

if [ ! -f "$IMG" ]; then
  [ -f "$ISO" ] || fetch_iso
  log "Creating a blank $DISK_SIZE disk"
  mkfile -n "$DISK_SIZE" "$IMG"
  touch "$INSTALLING"
fi

case "$(file -b "$IMG")" in
  *QCOW*) FMT=qcow2 ;;
  *)      FMT=raw ;;
esac

# ---------------------------------------------------------------- shared folder
start_share() {
  if ! command -v brew >/dev/null || ! brew list --formula netatalk >/dev/null 2>&1; then
    log "Installing netatalk (shared folder)"
    HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1 brew install --quiet netatalk ||
      { echo "  netatalk unavailable: no shared folder this time."; return 0; }
  fi
  if lsof -nP -iTCP:"$AFP_PORT" -sTCP:LISTEN >/dev/null 2>&1; then
    echo "  Port $AFP_PORT is in use: no shared folder this time."; return 0
  fi
  mkdir -p "$SHARE" "$AFP_DIR/db"
  # Listen on loopback only; QEMU's user network maps the guest's 10.0.2.2
  # to the host's 127.0.0.1, so only the guest can reach it.
  cat > "$AFP_DIR/afp.conf" <<EOF
[Global]
afp listen = 127.0.0.1
afp port = $AFP_PORT
uam list = uams_guest.so
guest account = $(id -un)
server name = macos9-host
zeroconf = no
log file = $AFP_DIR/afpd.log
vol dbpath = $AFP_DIR/db

[shared]
path = $SHARE
EOF
  "$(brew --prefix netatalk)/sbin/netatalk" -d -F "$AFP_DIR/afp.conf" >/dev/null 2>&1 &
  AFP_PID=$!
  trap 'kill "$AFP_PID" 2>/dev/null' EXIT INT TERM
  echo "  Shared folder: $SHARE"
  echo "  In Mac OS 9: Chooser > AppleShare > Server IP Address: 10.0.2.2:$AFP_PORT, Guest."
}

run_qemu() {
  "$QEMU" -M mac99 -m 1G -cpu G4 \
    -device usb-mouse -device usb-kbd \
    -prom-env "vga-ndrv?=true" -g "${RES}x32" \
    -vga none -device VGA,xmax=1440,ymax=900 \
    -display cocoa,full-screen=on \
    -nic user,model=sungem \
    -drive file="$IMG",format="$FMT" "$@"
}

# ---------------------------------------------------------------- install
if [ -f "$INSTALLING" ]; then
  [ -f "$ISO" ] || fetch_iso
  log "One-time installation: the Mac OS 9 installer CD is booting"
  echo "  1. MacOS9Lives CD > Applications > Drive Setup: select the blank ATA disk, Initialize."
  echo "  2. MacOS9Lives CD > Apple Software Restore: restore MacOS9Lives.img onto that disk"
  echo "     (choose the disk as destination, then Restore)."
  echo "  3. Special > Shut Down. The next ./macos9.sh boots the installed system."
  echo "  Ctrl+Alt+G releases the mouse, Cmd+F leaves full screen."
  run_qemu -cdrom "$ISO" -boot d || true
  # The blank disk is sparse: a real install allocates hundreds of MB.
  if [ "$(du -k "$IMG" | cut -f1)" -gt 300000 ]; then
    rm -f "$INSTALLING"
    log "Installation detected. Run ./macos9.sh again to boot Mac OS 9."
  else
    log "Nothing installed yet. ./macos9.sh will boot the installer again."
  fi
  exit 0
fi

# ---------------------------------------------------------------- boot
log "Booting Mac OS 9 at $RES (2x). Ctrl+Alt+G releases the mouse, Cmd+F leaves full screen."
start_share
run_qemu -boot c
