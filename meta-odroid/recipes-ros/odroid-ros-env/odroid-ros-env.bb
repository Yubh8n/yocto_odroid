SUMMARY = "ROS 2 environment for login shells on the read-only ODROID-N2 image"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"

SRC_URI = "file://ros2.sh"
S = "${WORKDIR}"

inherit allarch

do_install() {
    install -D -m 0644 ${S}/ros2.sh ${D}${sysconfdir}/profile.d/ros2.sh
}

FILES:${PN} = "${sysconfdir}/profile.d/ros2.sh"
RDEPENDS:${PN} = "ros-workspace"
