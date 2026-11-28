#!/usr/bin/env bash
# Build and install the fixed snd-acp-legacy-mach module WITHOUT DKMS.
#
# Usage: sudo scripts/build-local.sh [-k <kernel-release>] [--dry-run]
#
# The module is built from dkms/src-<series>/ matching the target kernel
# (e.g. 7.3.6-200.fc44.x86_64 -> src-7.3). If no snapshot exists for that
# series it refuses: building from another series' headers can corrupt memory
# (see CHANGELOG.md, "ABI rule"). The module goes to
# /lib/modules/<kver>/updates/, which depmod searches before the in-tree
# modules, compressed the same way as the in-tree modules.
set -euo pipefail

MODULE="snd-acp-legacy-mach"
PACKAGE="huawei-matebook-audio-fix"
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

KVER="$(uname -r)"
DRY=0
while [ $# -gt 0 ]; do
    case "$1" in
        -k) KVER="${2:?-k needs a kernel release}"; shift 2 ;;
        -n|--dry-run) DRY=1; shift ;;
        -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
done

die() { echo "[FAIL] $*" >&2; exit 1; }

SERIES="$(echo "$KVER" | cut -d. -f1-2)"
SRC="$REPO/dkms/src-$SERIES"
KBUILD="/lib/modules/$KVER/build"
DEST="/lib/modules/$KVER/updates"

[ -f "$SRC/acp-legacy-mach.c" ] ||
    die "No source snapshot dkms/src-$SERIES for kernel $KVER. Not building; the in-tree driver stays in use."
[ -d "$KBUILD" ] || die "Kernel headers missing: $KBUILD (install kernel-devel-$KVER)."

# Two copies (DKMS in extra/ and ours in updates/) would be confusing.
if command -v dkms >/dev/null && dkms status -k "$KVER" 2>/dev/null | grep -q "^$PACKAGE/.*installed"; then
    die "DKMS already has $PACKAGE installed for $KVER. Use DKMS (install.sh) or this script, not both. Run uninstall.sh first to switch."
fi

# Match the in-tree compression, using a sibling module that DKMS never moves.
REF="$(ls "/lib/modules/$KVER/kernel/sound/soc/amd/acp/"snd-acp-mach.ko* 2>/dev/null | head -1)" ||
    true
[ -n "$REF" ] || die "Cannot find the in-tree snd-acp-mach module for $KVER to detect compression."
case "$REF" in
    *.ko.xz)  EXT=".xz";  COMPRESS=(xz --check=crc32 --lzma2=dict=1MiB -f) ;;
    *.ko.zst) EXT=".zst"; COMPRESS=(zstd -q -f --rm) ;;
    *.ko.gz)  EXT=".gz";  COMPRESS=(gzip -n -f) ;;
    *.ko)     EXT="";     COMPRESS=() ;;
    *) die "Unknown module compression: $REF" ;;
esac

echo "Plan:"
echo "  kernel:      $KVER (series $SERIES)"
echo "  source:      $SRC"
echo "  build with:  make -C $KBUILD M=<temp copy of dkms/> modules"
echo "  install to:  $DEST/$MODULE.ko$EXT"
echo "  then:        depmod -a $KVER"
[ "$DRY" -eq 1 ] && { echo "(dry run: nothing done)"; exit 0; }
[ "$EUID" -eq 0 ] || die "Installing needs root: sudo $0 $*"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cp -a "$REPO/dkms/." "$WORK/"
make -C "$KBUILD" M="$WORK" modules
[ -f "$WORK/$MODULE.ko" ] || die "Build did not produce $MODULE.ko"

[ ${#COMPRESS[@]} -gt 0 ] && "${COMPRESS[@]}" "$WORK/$MODULE.ko"
install -D -m 0644 "$WORK/$MODULE.ko$EXT" "$DEST/$MODULE.ko$EXT"
depmod -a "$KVER"

echo
echo "[ OK ] Installed $DEST/$MODULE.ko$EXT"
echo "Next steps:"
echo "  1. Check which file the kernel will load:  modinfo -k $KVER -F filename $MODULE"
echo "     (must point into updates/)"
echo "  2. Reboot (or, on the running kernel: sudo modprobe -r snd_acp_legacy_mach && sudo modprobe snd_acp_legacy_mach)"
echo "  3. Verify:  sudo dmesg | grep -i 'active low'"
echo "Undo with: sudo scripts/uninstall-local.sh -k $KVER"
