#!/usr/bin/env bash
# Flash an odroid-rt-image onto the ODROID-N2's eMMC over SSH, verify it, reboot, and check the result.
#
#   scripts/flash-emmc.sh [-y] [image.wic.bz2]
#
#   -y   don't ask for confirmation
#   Environment: BOARD (default root@odroid-n2.local), DEV (default /dev/mmcblk1 = eMMC on mainline)
#
# !! KNOWN PROBLEM (2026-12-12): when the board runs from the eMMC being overwritten, the old root
# !! filesystem (still mounted ro) can write its old ext4 superblock over the new one after dd
# !! (ext4 saves error info even on ro mounts), leaving an unbootable root. See CLAUDE.md.
# !! Until that is solved, flash from an SD-booted system or use A/B slots.
#
# Why it works this way: the board is running from the eMMC we overwrite. As soon as the new image
# is on it, the old system can no longer start programs from disk (no `head`, no new SSH logins,
# no `reboot`). So before writing, we copy BusyBox and the three libraries it needs into a RAM
# disk on the board and do everything (write, verify, reboot) in one SSH session from that copy.
set -euo pipefail

BOARD=${BOARD:-root@odroid-n2.local}
DEV=${DEV:-/dev/mmcblk1}
HOST=${BOARD#*@}
REPO=$(cd "$(dirname "$0")/.." && pwd)
R=/dev/shm/flash          # RAM disk on the board

YES=0
while getopts yh opt; do
    case $opt in
        y) YES=1 ;;
        *) sed -n '2,8p' "$0"; exit 1 ;;
    esac
done
shift $((OPTIND - 1))

if [ $# -ge 1 ]; then
    IMG=$1
else
    IMG=
    for d in /work/build "$REPO/build-native"; do
        f=$d/tmp/deploy/images/hardkernel-odroidn2/odroid-rt-image-hardkernel-odroidn2.wic.bz2
        [ -e "$f" ] && { IMG=$f; break; }
    done
    [ -n "$IMG" ] || { echo "No image found; pass the .wic.bz2 path." >&2; exit 1; }
fi
IMG=$(readlink -f "$IMG")
BMAP=${IMG%.bz2}.bmap
[ -f "$IMG" ] && [ -f "$BMAP" ] || { echo "Need both $IMG and $BMAP" >&2; exit 1; }

SSH_OPTS=(-o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 -o BatchMode=yes -o StrictHostKeyChecking=accept-new)
ssh_b() { ssh "${SSH_OPTS[@]}" "$BOARD" "$@"; }
step() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }

# --- 1. Checksums on the PC ------------------------------------------------------------------
step "Checksums of $(basename "$IMG")"
SIZE=$(grep -oP '<ImageSize>\s*\K[0-9]+' "$BMAP")
SUM_BZ2=$(sha256sum "$IMG" | cut -d' ' -f1)
echo "compressed file: $SUM_BZ2"
echo "uncompressing to checksum the first $SIZE bytes (what ends up on the eMMC)..."
SUM_RAW=$(bzcat "$IMG" | head -c "$SIZE" | sha256sum | cut -d' ' -f1)
echo "disk contents:   $SUM_RAW"

# --- 2. Look at the board --------------------------------------------------------------------
step "Checking $BOARD"
ssh_b "set -e
    uname -r
    test -b $DEV || { echo '$DEV is not a block device'; exit 1; }
    dev_bytes=\$((\$(cat /sys/class/block/${DEV#/dev/}/size) * 512))
    echo \"target:  $DEV, \$((dev_bytes / 1048576)) MiB\"
    [ \$dev_bytes -ge $SIZE ] || { echo 'image is larger than $DEV'; exit 1; }
    echo \"root fs: \$(grep ' / ' /proc/mounts | cut -d' ' -f1-4)\"
    grep -q 'mmcblk0' /proc/partitions && echo 'WARNING: an SD card (mmcblk0) is inserted: it shares PARTUUIDs with the eMMC; remove it.' || true"

if [ $YES -ne 1 ]; then
    echo
    echo "This ERASES $DEV on $HOST and replaces it with $(basename "$IMG")."
    read -r -p "Type 'yes' to continue: " answer
    [ "$answer" = yes ] || { echo "Aborted, nothing changed."; exit 1; }
fi

# --- 3. Copy image, RAM BusyBox and the on-board script --------------------------------------
step "Preparing a RAM disk with BusyBox on the board"
ssh_b "set -e
    grep -q ' $R ' /proc/mounts && umount $R
    mkdir -p $R && mount -t tmpfs -o size=256m tmpfs $R
    cp \$(readlink -f /bin/busybox) $R/busybox
    for l in ld-linux-aarch64.so.1 libc.so.6 libm.so.6; do cp -L /lib/\$l $R/; done
    $R/ld-linux-aarch64.so.1 --library-path $R $R/busybox true && echo 'RAM BusyBox works'"

BOARD_SCRIPT=$(mktemp)
trap 'rm -f "$BOARD_SCRIPT"' EXIT
cat > "$BOARD_SCRIPT" <<'EOF'
# Runs on the board, in the RAM BusyBox shell. Never execute anything from the eMMC in here:
# every command goes through bb(), which starts BusyBox from the RAM disk.
R=$1; DEV=$2; SIZE=$3; SUM_BZ2=$4; SUM_RAW=$5
PATH=/nonexistent
set -o pipefail
bb() { "$R/ld-linux-aarch64.so.1" --library-path "$R" "$R/busybox" "$@"; }

got=$(bb sha256sum "$R/image.wic.bz2"); got=${got%% *}
if [ "$got" != "$SUM_BZ2" ]; then
    echo "[board] uploaded image is corrupt ($got). Nothing written."; exit 1
fi
echo "[board] uploaded image OK"

echo "[board] remounting all filesystems read-only"
bb sync; echo u > /proc/sysrq-trigger; bb sleep 2

for attempt in 1 2 3; do
    echo "[board] writing $DEV (attempt $attempt), takes a minute or two..."
    bb bzcat "$R/image.wic.bz2" | bb dd of="$DEV" bs=4M || echo "[board] dd reported an error"
    bb sync
    echo 3 > /proc/sys/vm/drop_caches      # make the read-back come from the eMMC, not RAM
    # (this BusyBox's head has no -c; wic image sizes are whole 512-byte sectors)
    got=$(bb dd if="$DEV" bs=512 count=$((SIZE / 512)) 2>/dev/null | bb sha256sum); got=${got%% *}
    if [ "$got" = "$SUM_RAW" ]; then
        echo "[board] VERIFIED: eMMC matches the image. Rebooting."
        bb sleep 1
        echo b > /proc/sysrq-trigger
        bb sleep 10
        exit 0
    fi
    echo "[board] read-back mismatch ($got)"
done
echo "[board] FAILED after 3 attempts. NOT rebooting: the board would probably not boot."
exit 1
EOF

step "Uploading image ($(du -h "$IMG" | cut -f1))"
# (plain ssh + cat: newer scp needs an SFTP server, which dropbear doesn't have)
ssh_b "cat > $R/image.wic.bz2" < "$IMG"
ssh_b "cat > $R/flash.sh" < "$BOARD_SCRIPT"

# --- 4. Write, verify, reboot (one session, all from RAM) ------------------------------------
step "Flashing $DEV"
LOG=$(mktemp)
trap 'rm -f "$BOARD_SCRIPT" "$LOG"' EXIT
ssh_b "exec $R/ld-linux-aarch64.so.1 --library-path $R $R/busybox sh $R/flash.sh $R $DEV $SIZE $SUM_BZ2 $SUM_RAW" \
    2>&1 | tee "$LOG" || true   # the connection drops when the board reboots: expected

if ! grep -q VERIFIED "$LOG"; then
    if grep -q 'Nothing written' "$LOG" || ! grep -q 'remounting' "$LOG"; then
        echo; echo "Nothing was written; the board still runs the old image."
    else
        echo; echo "The eMMC could not be verified and the board was NOT rebooted."
        echo "Don't power-cycle it yet: ask for help, or flash the eMMC module on the PC (balenaEtcher)."
    fi
    exit 1
fi

# --- 5. Wait for the new system --------------------------------------------------------------
step "Waiting for $HOST to come back (new image, new SSH host key)"
ssh-keygen -R "$HOST" >/dev/null 2>&1 || true
for i in $(seq 1 36); do
    sleep 5
    if out=$(ssh -o ConnectTimeout=5 -o BatchMode=yes -o StrictHostKeyChecking=accept-new "$BOARD" \
            'echo "kernel:  $(uname -r)"; echo "cmdline: $(cat /proc/cmdline)"; df -h / /data' 2>/dev/null); then
        echo "$out"
        echo; echo "Done: $HOST is running the new image."
        exit 0
    fi
    printf '.'
done
echo; echo "Flashed and verified, but $HOST didn't answer within 3 minutes."
echo "It may still be booting, or mDNS is slow: try again, or scan the LAN for MAC prefix 00:1e:06."
exit 1
