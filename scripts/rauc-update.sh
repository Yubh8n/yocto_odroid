#!/usr/bin/env bash
# Install a RAUC update bundle on the ODROID-N2 over SSH, reboot into it, and check.
#
#   scripts/rauc-update.sh [-n] [bundle.raucb]
#
#   -n   install only, don't reboot
#   Environment: BOARD (default root@odroid-n2.local)
#
# RAUC writes the bundle into the slot that is NOT running and makes U-Boot try it
# first on the next boot. If the new slot doesn't come up 3 times in a row, U-Boot
# goes back to the old one. The running system is never touched, so this is safe
# to run against the board it updates.
set -euo pipefail

BOARD=${BOARD:-root@odroid-n2.local}
HOST=${BOARD#*@}
REBOOT=1
while getopts nh opt; do
    case $opt in
        n) REBOOT=0 ;;
        *) sed -n '2,8p' "$0"; exit 1 ;;
    esac
done
shift $((OPTIND - 1))

if [ $# -ge 1 ]; then
    BUNDLE=$1
else
    REPO=$(cd "$(dirname "$0")/.." && pwd)
    BUNDLE=
    for d in /work/build "$REPO/build-native"; do
        f=$d/tmp/deploy/images/hardkernel-odroidn2/odroid-rt-bundle-hardkernel-odroidn2.raucb
        [ -e "$f" ] && { BUNDLE=$f; break; }
    done
    [ -n "$BUNDLE" ] || { echo "No bundle found; pass the .raucb path." >&2; exit 1; }
fi
BUNDLE=$(readlink -f "$BUNDLE")

SSH_OPTS=(-o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 -o BatchMode=yes -o StrictHostKeyChecking=accept-new)
ssh_b() { ssh "${SSH_OPTS[@]}" "$BOARD" "$@"; }
step() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }

step "Board status before the update"
ssh_b 'rauc status'

step "Uploading $(basename "$BUNDLE") ($(du -h "$BUNDLE" | cut -f1)) to /data"
ssh_b 'cat > /data/update.raucb' < "$BUNDLE"

step "Installing into the inactive slot"
ssh_b 'rauc install /data/update.raucb; rc=$?; rm -f /data/update.raucb; exit $rc'

if [ $REBOOT -ne 1 ]; then
    echo; echo "Installed. Reboot the board to start the new slot."
    exit 0
fi

step "Rebooting"
BEFORE=$(ssh_b 'cat /proc/sys/kernel/random/boot_id')
ssh_b 'reboot' || true

for i in $(seq 1 36); do
    sleep 5
    if now=$(ssh "${SSH_OPTS[@]}" -o ConnectTimeout=5 "$BOARD" 'cat /proc/sys/kernel/random/boot_id' 2>/dev/null) \
            && [ "$now" != "$BEFORE" ]; then
        step "Board status after the update"
        ssh_b 'rauc status; echo; tr " " "\n" < /proc/cmdline | grep rauc.slot'
        exit 0
    fi
    printf '.'
done
echo; echo "$HOST didn't come back within 3 minutes. If the new slot fails 3 times,"
echo "U-Boot boots the old slot again: wait a few more minutes and check 'rauc status'."
exit 1
