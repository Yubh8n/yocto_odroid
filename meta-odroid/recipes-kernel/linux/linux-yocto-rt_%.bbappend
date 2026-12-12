# meta-meson only describes a "standard" kernel for meson-gx boards.
# Add a preempt-rt description so linux-yocto-rt gets the N2 hardware config.
FILESEXTRAPATHS:prepend := "${THISDIR}:"

SRC_URI:append:meson-gx = " file://odroid-kmeta;type=kmeta;destsuffix=odroid-kmeta"
