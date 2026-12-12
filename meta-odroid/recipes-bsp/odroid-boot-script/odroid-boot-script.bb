SUMMARY = "U-Boot A/B boot script (boot.scr) for RAUC on the ODROID-N2"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"

DEPENDS = "u-boot-mkimage-native"

SRC_URI = "file://boot.cmd.in"
S = "${WORKDIR}"

# Kernel command line (root= and rauc.slot= are added by the script).
#   console=tty0: kernel messages on HDMI too (handy without a UART cable).
#   panic=5: reboot 5 s after a kernel panic, so a broken slot costs one boot
#     attempt instead of hanging the board.
#   cpu0-1 = Cortex-A53, cpu2-5 = Cortex-A73. cpu4-5 are reserved for real-time
#     work: no load balancing, no timer tick, no RCU callbacks, no device IRQs.
#     Fixed max CPU clock avoids firmware frequency switches (latency spikes).
ODROID_KERNEL_ARGS ?= "console=tty0 console=ttyAML0,115200 panic=5 \
    cpufreq.default_governor=performance \
    isolcpus=nohz,domain,managed_irq,4,5 nohz_full=4,5 rcu_nocbs=4,5 irqaffinity=0-3"

inherit deploy nopackages

PACKAGE_ARCH = "${MACHINE_ARCH}"

do_compile() {
    args="$(echo '${ODROID_KERNEL_ARGS}' | tr -s ' ')"
    sed -e "s|@@KERNEL_ARGS@@|$args|" ${S}/boot.cmd.in > ${B}/boot.cmd
    mkimage -A arm64 -O linux -T script -C none -n "ODROID-N2 A/B boot" \
        -d ${B}/boot.cmd ${B}/boot.scr
}

do_deploy() {
    install -m 0644 ${B}/boot.scr ${DEPLOYDIR}/boot.scr
}
addtask deploy after do_compile before do_build
