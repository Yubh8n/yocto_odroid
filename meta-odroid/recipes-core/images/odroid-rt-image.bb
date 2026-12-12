SUMMARY = "ODROID-N2 real-time image: PREEMPT_RT kernel, read-only root, persistent /data"
LICENSE = "MIT"

require recipes-core/images/core-image-base.bb

# Read-only root; everything that must survive a reboot goes in /data
IMAGE_FEATURES += "read-only-rootfs ssh-server-dropbear"

IMAGE_INSTALL += "avahi-daemon rt-tests e2fsprogs-e2fsck"

# Partition layout: boot + root + 1 GiB /data (see wic/odroid-n2-rt.wks)
WKS_FILE = "odroid-n2-rt.wks"

# Kernel command line for low latency:
#   cpu0-1 = Cortex-A53, cpu2-5 = Cortex-A73.
#   cpu4-5 are reserved for real-time work: no load balancing, no timer tick,
#   no RCU callbacks, no device IRQs. Everything else runs on cpu0-3.
#   Fixed max CPU clock avoids firmware frequency switches (latency spikes).
APPEND += "cpufreq.default_governor=performance \
           isolcpus=nohz,domain,managed_irq,4,5 nohz_full=4,5 rcu_nocbs=4,5 \
           irqaffinity=0-3"
