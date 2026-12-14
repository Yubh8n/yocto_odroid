# CLAUDE.md: project knowledge for ODROID-N2 Yocto

This file is the shared memory for this project across machines (Linux PC and Windows).
Update it when something non-obvious is learned or decided.

## Goal
Real-time (PREEMPT_RT), read-only Linux for a Hardkernel **ODROID-N2** built with Yocto,
for running real-time workloads on dedicated CPU cores.

## Hardware (the user's board)
- **Plain ODROID-N2** (not N2+): Amlogic S922X, cpu0-1 = Cortex-A53, cpu2-5 = Cortex-A73, 4 GB RAM.
  Machine `hardkernel-odroidn2` (N2+ would be `hardkernel-odroidn2plus`).
- 12 V / 4 A supply (5.5/2.1 mm barrel, centre positive). Board cannot be powered/reached over USB.
- **eMMC module fitted** (hidden by the case). With the boot switch on **MMC**, the boot ROM tries
  **eMMC before SD**, so an SD card is ignored while the eMMC holds a bootloader.
  The eMMC's `boot0` hardware partition has stale ODROID-XU4 (Exynos) bootloader data: the S922X ignores it. Leave it.
- **No UART cable.** Access is Ethernet + SSH only: `ssh root@odroid-n2.local` (mDNS, empty root password).
  If mDNS fails, scan the LAN for MAC prefix `00:1e:06` (Hardkernel).
- On the mainline kernel the eMMC is `mmcblk1`, the SD card `mmcblk0`
  (Hardkernel's 4.9 kernel used the opposite numbering).
- The image's userland is BusyBox: no `pkill`, minimal `ip`, `ps` without `-eo`, `head` without `-c`
  (use `dd bs=4M count=N`), `od` without `-A`, `dd` without `conv=fsync`.
- LAN is `192.168.73.0/24`, router/DNS `192.168.73.1`. `odroid-rt-image` has **fixed IPs**: eth0 `192.168.73.116`,
  wlan0 `192.168.73.117` (eth0 preferred by route metric; `ignore_routes_with_linkdown` falls back to WiFi when
  unplugged). mDNS does **not** resolve inside the
  Linux PC's Dev Container: use the IP, or scan port 22 for the `dropbear` banner. The host key persists in
  /data, but the Linux PC container's known_hosts has an older key for .116 (stale, not an attack).
- **USB WiFi stick** (added 2026-12-14): `07d1:3c0a` D-Link/Ralink "11n Adapter" -> kernel driver `rt2800usb`
  (`CONFIG_RT2800USB`, not in meta-meson's config) + firmware `rt2870.bin` (`linux-firmware-ralink`).
  `iw` and `wpa_supplicant` are already in the image. WiFi network baked into `/etc/wpa_supplicant.conf`
  from `ODROID_WIFI_SSID` / `ODROID_WIFI_PSK` in **local.conf only (never in git)**; hashing doesn't help, the
  WPA2 hash itself joins the network. IPs: `ODROID_*` vars in `init-ifupdown_%.bbappend`.
  BitBake ends a shell function at a column-0 `}` (even in a heredoc), and its shell parser chokes on secrets
  with backticks/quotes: hence the Python postfunc (+ `vardeps`, since postfuncs aren't in the signature).
  **local.conf is per build dir and not in git**: every build dir (WSL `/work/build`, `build-native`) needs
  its own `ODROID_WIFI_SSID` / `ODROID_WIFI_PSK` lines, or the image has no WiFi network (bitbake warns).
  **Built in WSL and installed via RAUC 2026-12-14** (slot B, together with ROS): eth0 .116 and wlan0 .117 both
  answer SSH, wlan0 associated (-25 dBm, 144 Mbit/s), routes metric 10/20. Cable-pull failover verified: eth0 routes
  go `dead`, traffic (gateway, internet, DNS) moves to wlan0.
  `rauc-update.sh`/`flash-emmc.sh` use `StrictHostKeyChecking=accept-new` (BatchMode can't prompt for a new key).
  mDNS can take a few seconds after boot: `rauc-update.sh`'s final status may fail to resolve; use the IP.
- The **CP2102 USB-UART** on the board's USB (1-1.3) is the user's NodeMCU energy monitor, only powered from
  the N2. **Not ours: never touch it** (no console, no driver changes for it).

## Repository layout
- **Plain BitBake only, no kas** (user's choice: must match their Yocto setup at work).
- `poky/`, `meta-meson/`: **git submodules** pinned to commits, branch **scarthgap** (newest meta-meson branch).
- `meta-odroid/conf/templates/default/`: `local.conf.sample` (poky's + N2 block), `bblayers.conf.sample`;
  new build dir: `TEMPLATECONF=<repo>/meta-odroid/conf/templates/default source poky/oe-init-build-env <dir>`.
  Target `odroid-rt-image`.
- `meta-odroid/`: our layer.
  - `recipes-core/images/odroid-rt-image.bb`: core-image-base + read-only rootfs, dropbear, avahi, rt-tests.
    Kernel cmdline via `APPEND` (wic reads it): `cpufreq.default_governor=performance
    isolcpus=nohz,domain,managed_irq,4,5 nohz_full=4,5 rcu_nocbs=4,5 irqaffinity=0-3`.
  - `wic/odroid-n2-rt.wks`: boot (vfat) + root (ext4, ro) + `/data` (ext4, 1 GiB, rw).
    meta-meson's `image_types_meson` dd's U-Boot into the first 4 MiB, so partitions must start at >= 4 MiB.
  - `recipes-kernel/linux/`: **meta-meson only defines a `standard` ktype for `meson-gx`**; with
    `linux-yocto-rt` there would be no BSP description. `odroid-kmeta/bsp/meson-gx-preempt-rt.scc`
    adds it, reusing meta-meson's `bsp/meson-gx.cfg`, plus `odroid-rt-tuning.cfg`
    (NO_HZ_FULL, RCU_NOCB_CPU, default governor performance).
  - `recipes-core/dropbear/`: `DROPBEAR_RSAKEY_DIR` -> `/data/dropbear` (falls back to `/var/lib/dropbear`
    in RAM if /data is not mounted). Works because poky's `read_only_rootfs_hook` only sets the
    key dir when `/etc/default/dropbear` doesn't already have a `DROPBEAR_RSAKEY_DIR=` line.
- `.devcontainer/`: Ubuntu 24.04 + Yocto host packages only (user `ubuntu`, uid 1000). Build dir `/work/build`.
- Not in git: `build-*/`, `out/`.

## Build environments
- **Linux PC (Ubuntu 26.04)**: native build in `build-native/` (`source poky/oe-init-build-env build-native;
  bitbake odroid-rt-image`). It predates the templates; its local.conf was edited by hand.
  **Only usable from the host shell**, not the Dev Container: bblayers.conf and tmp/ hold the host path
  `/home/cbm/Documents/github/odroid_yocto`, and the container mounts the repo at `/repo`.
  Ubuntu 26.04 isn't a validated host for scarthgap; the warning is harmless so far.
  Host package `liblz4-tool` is now called `lz4`.
- **Windows / Docker**: Dev Container (see README). The build dir lives in the Docker
  volume **`odroid-yocto-work`** at `/work/build`. **Never build on NTFS** (case-insensitive, slow).
  `.gitattributes` forces LF: CRLF breaks sh scripts (e.g. `dropbear.default`) and BitBake files.
  That `.gitattributes` does **not** cover the submodules: a Windows checkout left every file in
  `poky/` and `meta-meson/` CRLF/mode-changed ("-dirty"). Check with
  `git -C meta-meson -c core.fileMode=false diff --ignore-cr-at-eol --stat` (empty = only EOL/mode),
  then fix with `git submodule foreach 'git config core.autocrlf false; git config core.fileMode false; git checkout -- .'`
  (done 2026-12-12; discards real edits in the submodules too, so check first).
  The same checkout had `core.symlinks=false`: poky's 26 symlinks were plain text files, and
  binutils-cross failed with `configure: error: could not determine ar interface`
  (`scripts/cross-intercept/ar` -> `../native-intercept/ar`). Fixed 2026-12-12 with
  `git -C poky config core.symlinks true` and re-checking out the mode-120000 files. The repo is on
  C: (9p/drvfs with `metadata`), where symlinks do work.
  WSL is limited to 6 CPUs / 12 GB via `%UserProfile%\.wslconfig` (so the PC stays usable for gaming);
  the template uses 4 threads / `-j 6` for that. Run bitbake under `nice -n 19 ionice -c3`.
- Parallelism: **8 threads / `-j 8`** on the Linux PC (its hand-edited local.conf); the template now has
  4 / `-j 6` for WSL (see above). Set it in local.conf, never in the layer.conf of a submodule (the user once put it in meta-meson's layer.conf). The default (12 x 12 on the 12-core PC) froze the desktop.
- Shell is **zsh** on the Linux PC: unquoted `$VAR` doesn't word-split; wrap multi-arg scripts in `bash`.
- Timing reference: first full build ~1.5 h (12 cores, 8 threads); kernel-only rebuilds ~15-30 min.

## Deploying to the board
- First flash: write `*.wic.bz2` to SD/eMMC from a PC (`bmaptool copy`, or balenaEtcher on Windows).
- **Re-flashing the eMMC over the network** (no screwdriver), done 2026-12-12 and it worked:
  copy `.wic.bz2` into `/dev/shm` on the board, verify the sha256, `sync; echo u > /proc/sysrq-trigger`
  (remounts everything read-only), `bzcat | dd of=/dev/mmcblkX bs=4M; sync`, then
  `echo 3 > /proc/sys/vm/drop_caches` (so the read-back hits the eMMC, not the page cache), read back and
  compare the sha256 of the first `ImageSize` bytes (from the `.bmap`), then `echo b > /proc/sysrq-trigger`.
  The board's BusyBox `dd` rejects `conv=fsync` (prints usage, writes nothing): use `; sync` instead.
  **When overwriting the eMMC the board is running from** (2026-12-12): once `dd` is done (and the caches
  are dropped), every new command lookup hits the *new* filesystem, so `head`, `sha256sum` and even new SSH logins fail
  ("command not found", "Connection closed"), and `echo b` can't be sent: a 12 V power-cycle is needed.
  Fix: run everything from a RAM copy of BusyBox in **one** SSH session, including
  `echo b > /proc/sysrq-trigger` (the shell's `echo` is a builtin).
  **`scripts/flash-emmc.sh [-y] [image.wic.bz2]`** does all of this (written 2026-12-12, not yet run on
  the board): BusyBox is dynamic, so it copies `busybox` + `ld-linux-aarch64.so.1`, `libc.so.6`, `libm.so.6`
  into a tmpfs at `/dev/shm/flash` and runs it via the loader. It uploads with `ssh "cat > …"`, because
  OpenSSH's scp uses SFTP, which dropbear lacks. It verifies, reboots, and waits for the board to come back.
  Always confirm with the user first: it erases the eMMC.
- The SD and eMMC copies of an image share PARTUUIDs; don't leave both inserted.

## Status (2026-12-12)
- The previous eMMC image was `core-image-base` + RT kernel + read-only root (verified: `PREEMPT_RT`, `/` ro, mDNS, SSH).
- 2026-12-12: `odroid-rt-image` was built (in WSL) and dd'd to the eMMC over SSH. dd completed
  (`0+64325 records`, source sha verified), but after the power-cycle the board showed **no SSH on the LAN
  and no mDNS**, and the **blue LED stays off**. The kernel has LEDS_TRIGGER_HEARTBEAT and the N2 DT uses
  heartbeat on the blue LED, so off means the kernel never ran or crashed early. The kernel has DRM_MESON +
  FRAMEBUFFER_CONSOLE, so `console=tty0` in extlinux.conf shows boot messages on HDMI. The image itself looked
  fine on inspection (partitions, extlinux.conf with RT cmdline, U-Boot in first 4 MiB, fstab, interfaces).
  **Root cause (found by booting the same image from SD):** the eMMC was byte-identical to the image except
  for the root partition's ext4 superblock (block 0), which held the **old** filesystem's superblock
  (UUID aff6cda3…, old size). The old root fs, still mounted ro while dd overwrote it, hit errors once the
  caches were dropped. ext4 saves error info to the superblock even on ro mounts, so it wrote the old superblock back
  (same partition offset in both images). Result: "journal superblock is corrupt", kernel can't mount root, LED off.
  **So scripts/flash-emmc.sh as written can hit the same problem** when flashing the eMMC the board runs from.
  Safe way: flash the eMMC from an SD-booted system (unmount the eMMC's /boot first, see PARTUUID clash).
  The eMMC's U-Boot boot order is `mmc0 mmc1` = **SD first**, so an inserted SD card wins (pull it to boot the eMMC).
  The SD-booted image (2026-12-12) verified: PREEMPT_RT, isolated 4-5, nohz_full 4-5, governor performance.
  Then the eMMC was re-flashed **from the SD-booted system** (after `umount /boot`): full sha256 matched, e2fsck clean.
  **eMMC now runs `odroid-rt-image`** (verified: PREEMPT_RT, isolated 4-5, nohz_full 4-5, performance governor,
  HDMI console works). `/data` not mounted yet (missing mount point, fix not built yet).
- `cyclictest -m -p 95 -i 200 -t 2 -a 4,5 -D 300 -h 400`, hackbench loop on cpu0-3 (2026-12-12):
  **min 3, avg 7, max 44 / 48 us, no overflows >400 us**. The ~1.7 ms spikes of the baseline are gone.
- Bug found: the rootfs had no `/data` mount point (wic adds the fstab line only). Fixed in
  `odroid-rt-image.bb` (ROOTFS_POSTPROCESS_COMMAND), **not yet rebuilt**.
- Baseline `cyclictest` (60 s, hackbench load, *before* isolation/tuning): max 28-51 us on 4 CPUs,
  ~1.7 ms spikes on cpu0 and cpu4 (suspected schedutil/firmware DVFS).
- Next: rebuild with the /data fix and flash it safely (from SD, or after A/B is in place).
- **A/B updates with RAUC: built and running since 2026-12-12** (flashed from the SD-booted system, sha verified).
  Verified on the board: boots slot A via boot.scr (`rauc.slot=A`), `rauc status` A booted + good, B good,
  `fw_printenv` BOOT_ORDER=A B, A_LEFT=3 after rauc-mark-good (U-Boot env read/write works both ways),
  `/data` mounted (mmcblk1p4), SSH host key persists in /data/dropbear, RT isolation + governor unchanged.
  **First real update worked (2026-12-12):** `scripts/rauc-update.sh` installed the 41 MB bundle into B
  (signature verified), rebooted by itself into B (`BOOT_ORDER=B A`, both good). /data and the SSH host key
  survived (no host-key warning). Not yet tested: the fallback to the other slot after 3 failed boots.
  - `meta-rauc` submodule (scarthgap). `DISTRO_FEATURES += rauc`; keys via `scripts/rauc-dev-keys.sh` in
    `${TOPDIR}/../rauc-keys` (= /work/rauc-keys, outside git; local.conf RAUC_KEY_FILE/RAUC_CERT_FILE).
  - U-Boot (`recipes-bsp/u-boot`): env raw on the boot medium at 0x300000 + redundant 0x380000, size 0x2000
    (`mmc_get_env_dev`: eMMC -> mmc 1, SD -> mmc 0). Adds `setexpr`. `/etc/fw_env.config` -> /dev/mmcblk1.
  - `boot.scr` (`recipes-bsp/odroid-boot-script`): BOOT_ORDER / BOOT_A_LEFT / BOOT_B_LEFT, loads
    `/boot/fitImage` from the slot's ext4, `rauc.slot=A|B`. **The kernel cmdline now lives there**
    (ODROID_KERNEL_ARGS, adds `panic=5 console=tty0`); `APPEND` in the image recipe is gone.
  - `wic/odroid-n2-ab.wks`: 1 boot vfat 32M (boot.scr only) | 2 rootfs A 512M | 3 rootfs B 512M | 4 data 1G.
    MBR (Amlogic needs sector 1), so exactly 4 primaries. `/data` mounted via `LABEL=data` from the image
    recipe's fstab, not by wic (wic doesn't patch the bundle's ext4, and its UUIDs change per build).
  - Kernel: `odroid-kmeta/bsp/odroid-rauc.cfg` (loop, squashfs, dm-verity): meta-rauc's fragment only
    applies to linux-yocto, not linux-yocto-rt.
  - RAUC `system.conf`: slots /dev/mmcblk1p2 (A), p3 (B), `mountprefix=/run/rauc`, `data-directory=/data/rauc`,
    verity bundles only. Bundle recipe `odroid-rt-bundle` -> `.raucb`. Install: `scripts/rauc-update.sh`.
  - Changing to the A/B layout needs ONE full flash of the .wic, done from an SD-booted system (see above).
  - Later: hardware watchdog daemon (driver MESON_GXBB_WATCHDOG=y already built in) for hangs without a panic.
- The **Linux PC** Dev Container has an empty `/work` volume: no `rauc-keys` (they're only in the Windows
  Docker volume). Don't run `rauc-dev-keys.sh` there: a new CA means the board rejects bundles (full re-flash).
  Copy `/work/rauc-keys` over instead if building there.
- **ROS 2 Jazzy (user's choice 2026-12-12: Jazzy, `ros-core` + own nodes later): built and running since 2026-12-13.** Flashed from the SD-booted system (full sha256 + e2fsck verified). Verified: boots slot A, `rauc status` A+B good, /data mounted, `ros2 run demo_nodes_py talker` + `demo_nodes_cpp listener` exchange messages on the board. Rootfs ~315 MB of 2 GiB. The clock is wrong (2018: no RTC battery/NTP), so log timestamps are off; NTP not added yet.
  - Submodules `meta-ros` and `meta-openembedded` (scarthgap; meta-ros scarthgap+jazzy supported to Apr 2028).
    Layers: meta-oe, meta-python, meta-multimedia, meta-networking, meta-ros-common, meta-ros2, meta-ros2-jazzy
    (that's all LAYERDEPENDS needs; meta-ros CI's qt/clang/realsense/lts-mixins layers are optional).
    Including meta-ros2-jazzy selects Jazzy (no ROS_DISTRO variable). ROS lives in /opt/ros/jazzy.
  - Image: `ros-core demo-nodes-cpp demo-nodes-py odroid-ros-env`. `ros-core` also pulls build tools
    (cmake, gtest, linters) onto the target. A slimmer set (rclcpp, rclpy, ros2cli, launch-ros, rmw-fastrtps)
    is possible later.
  - `odroid-ros-env`: /etc/profile.d/ros2.sh sources /opt/ros/jazzy/setup.sh; ROS_HOME=/data/ros,
    ROS_LOG_DIR=/var/log/ros (tmpfs), because the root is read-only.
  - Slots grown to **2 GiB each, /data 4 GiB** (was 512M/512M/1G): flashed 2026-12-13. The eMMC is 31 GB; ~23 GB is still unpartitioned (could grow /data later).
    `IMAGE_ROOTFS_MAXSIZE` = 2 GiB fails the build if the rootfs wouldn't fit a slot.
  - RT: DDS/ROS threads run on cpu0-3 (isolcpus). Real-time nodes must be pinned to 4-5 (taskset/affinity).
- `bitbake -e`/parse are slow in the container: the layers are on C: (9p mount), each run re-stats all recipes.

## Working with the user
- The user wants to **run builds themselves**: prepare and verify config (parse, short tasks like
  `kernel_configcheck`), then hand them the `bitbake` command instead of starting long builds.
- Fine for Claude to SSH to the board, inspect, and flash it when asked; confirm destructive steps first.
- Explain the why briefly; the user is learning Yocto hands-on.
