# A/B boot with RAUC: U-Boot must be able to keep variables (boot order and
# remaining attempts per slot) across resets, and count them down (setexpr).
FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI:append:hardkernel-odroidn2 = " \
    file://odroid-ab-env.cfg \
    file://fw_env.config \
"
# fw_env.config ends up in the u-boot-env package (/etc/fw_env.config),
# which fw_printenv/fw_setenv (and so RAUC) read on the board.
