SUMMARY = "RAUC update bundle for the ODROID-N2: the root filesystem of odroid-rt-image"
LICENSE = "MIT"

inherit bundle

# Must match "compatible" in /etc/rauc/system.conf on the board
RAUC_BUNDLE_COMPATIBLE = "odroid-n2-rt"
RAUC_BUNDLE_FORMAT = "verity"
RAUC_BUNDLE_DESCRIPTION = "odroid-rt-image"

# One slot class: the root filesystem (it contains the kernel in /boot too)
RAUC_BUNDLE_SLOTS = "rootfs"
RAUC_SLOT_rootfs = "odroid-rt-image"
RAUC_SLOT_rootfs[fstype] = "ext4"

# Signing key and certificate: set in local.conf (RAUC_KEY_FILE, RAUC_CERT_FILE),
# created by scripts/rauc-dev-keys.sh. They are not in git.
