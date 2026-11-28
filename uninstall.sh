#!/usr/bin/env bash
# Remove the fix and roll back to the stock driver.
# Usage: sudo ./uninstall.sh
set -euo pipefail

PACKAGE="huawei-matebook-audio-fix"

[ "$EUID" -ne 0 ] && { echo "Run as root: sudo ./uninstall.sh" >&2; exit 1; }

# Remove every version DKMS knows about; this restores the in-tree modules.
versions="$(dkms status "$PACKAGE" 2>/dev/null | sed -n "s|^$PACKAGE/\([^,:]*\)[,:].*|\1|p" | sort -u)"
if [ -n "$versions" ]; then
    for v in $versions; do
        echo "Removing DKMS module $PACKAGE/$v..."
        dkms remove "$PACKAGE/$v" --all
    done
else
    echo "Module is not installed."
fi

depmod -a
echo "Done. Reboot to return to the stock driver."
