SUMMARY = "ODROID-N2 real-time image: PREEMPT_RT kernel, ROS 2 Jazzy, read-only root, A/B updates (RAUC), persistent /data"
LICENSE = "MIT"

require recipes-core/images/core-image-base.bb

# Read-only root; everything that must survive a reboot goes in /data
IMAGE_FEATURES += "read-only-rootfs ssh-server-dropbear"

IMAGE_INSTALL += "avahi-daemon rt-tests e2fsprogs-e2fsck"

# A/B updates:
#   rauc            installs update bundles into the inactive slot; pulls in
#                   rauc-mark-good (marks the slot good after a successful boot)
#                   and fw_printenv/fw_setenv (to talk to U-Boot's environment)
#   u-boot-env      /etc/fw_env.config: where U-Boot's environment is
#   kernel-image    the fitImage in /boot: U-Boot loads the kernel from the slot,
#                   so kernel and userland are updated together
IMAGE_INSTALL += "rauc u-boot-env kernel-image-${@d.getVar('KERNEL_IMAGETYPE').lower()}"

# USB WiFi stick (07d1:3c0a, rt2800usb). The network is baked into /etc/wpa_supplicant.conf
# from ODROID_WIFI_SSID / ODROID_WIFI_PSK in local.conf (wpa-supplicant_%.bbappend).
IMAGE_INSTALL += "kernel-module-rt2800usb linux-firmware-ralink wpa-supplicant iw"

# ROS 2 Jazzy (meta-ros), installed in /opt/ros/jazzy like on Ubuntu:
#   ros-core          rclcpp, rclpy, launch, the ros2 CLI, Fast DDS (default RMW)
#   demo-nodes-*      talker/listener, to check that ROS works
#   odroid-ros-env    /etc/profile.d/ros2.sh: sources the setup, ROS_HOME on /data
IMAGE_INSTALL += "ros-core demo-nodes-cpp demo-nodes-py odroid-ros-env"

# The rootfs must fit into a slot (wic/odroid-n2-ab.wks), or RAUC would reject
# the bundle on the board. Fail the build instead. (In KiB.)
IMAGE_ROOTFS_MAXSIZE = "2097152"

# Partition layout: boot.scr + rootfs A + rootfs B (2 GiB each) + 4 GiB /data (see wic/odroid-n2-ab.wks)
WKS_FILE = "odroid-n2-ab.wks"
# The boot partition only holds the A/B boot script. The kernel is in each rootfs.
# (The kernel command line is in the boot script: odroid-boot-script.bb)
IMAGE_BOOT_FILES = "boot.scr"
do_image_wic[depends] += "odroid-boot-script:do_deploy"

# The ext4 image is what goes into an update bundle (odroid-rt-bundle.bb)
IMAGE_FSTYPES += "ext4"

# /data: mount point and fstab line, both in the rootfs itself. On a read-only root
# the mount point can't be created at boot. The fstab line must not come from wic:
# wic only patches the copies in the .wic file, not the .ext4 that goes into update
# bundles, and its UUIDs change with every build. So mount by label.
setup_data_partition() {
    install -d -m 0755 ${IMAGE_ROOTFS}/data
    printf 'LABEL=data\t/data\text4\tdefaults,noatime\t0\t0\n' >> ${IMAGE_ROOTFS}${sysconfdir}/fstab
}
ROOTFS_POSTPROCESS_COMMAND += "setup_data_partition;"
