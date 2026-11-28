#!/usr/bin/env bash
# Remove a module installed by scripts/build-local.sh (never touches DKMS).
#
# Usage: sudo scripts/uninstall-local.sh [-k <kernel-release> | --all] [--dry-run]
set -euo pipefail

MODULE="snd-acp-legacy-mach"
KVERS=("$(uname -r)")
DRY=0
while [ $# -gt 0 ]; do
    case "$1" in
        -k) KVERS=("${2:?-k needs a kernel release}"); shift 2 ;;
        --all) mapfile -t KVERS < <(ls /lib/modules); shift ;;
        -n|--dry-run) DRY=1; shift ;;
        -h|--help) sed -n '2,4p' "$0"; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
done

found=0
for k in "${KVERS[@]}"; do
    for f in /lib/modules/"$k"/updates/"$MODULE".ko*; do
        [ -e "$f" ] || continue
        found=1
        echo "remove: $f  (then depmod -a $k)"
        if [ "$DRY" -eq 0 ]; then
            [ "$EUID" -eq 0 ] || { echo "[FAIL] Needs root: sudo $0" >&2; exit 1; }
            rm -f -- "$f"
            depmod -a "$k"
        fi
    done
done

[ "$found" -eq 1 ] || { echo "Nothing installed by build-local.sh for: ${KVERS[*]}"; exit 0; }
[ "$DRY" -eq 1 ] && echo "(dry run: nothing done)" ||
    echo "Done. Reboot to load the in-tree driver (speakers work, pops return, jack silent)."
