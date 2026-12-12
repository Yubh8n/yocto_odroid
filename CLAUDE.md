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
- The image's userland is BusyBox: no `pkill`, minimal `ip`, `ps` without `-eo`.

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
  Ubuntu 26.04 isn't a validated host for scarthgap; the warning is harmless so far.
  Host package `liblz4-tool` is now called `lz4`.
- **Windows / Docker**: Dev Container (see README). The build dir lives in the Docker
  volume **`odroid-yocto-work`** at `/work/build`. **Never build on NTFS** (case-insensitive, slow).
  `.gitattributes` forces LF: CRLF breaks sh scripts (e.g. `dropbear.default`) and BitBake files.
- Parallelism: **8 threads / `-j 8`** (in local.conf; never edit layer.conf of a submodule: the user once put it in meta-meson's layer.conf). The default (12 x 12 on the 12-core PC) froze the desktop.
- Shell is **zsh** on the Linux PC: unquoted `$VAR` doesn't word-split; wrap multi-arg scripts in `bash`.
- Timing reference: first full build ~1.5 h (12 cores, 8 threads); kernel-only rebuilds ~15-30 min.

## Deploying to the board
- First flash: write `*.wic.bz2` to SD/eMMC from a PC (`bmaptool copy`, or balenaEtcher on Windows).
- **Re-flashing the eMMC over the network** (no screwdriver), done 2026-12-12 and it worked:
  copy `.wic.bz2` into `/dev/shm` on the board, verify the sha256, `sync; echo u > /proc/sysrq-trigger`
  (remounts everything read-only), `bzcat | dd of=/dev/mmcblkX bs=4M conv=fsync`, read back and
  compare the sha256 of the first `ImageSize` bytes (from the `.bmap`), then `echo b > /proc/sysrq-trigger`.
  Always confirm with the user first: it erases the eMMC.
- The SD and eMMC copies of an image share PARTUUIDs; don't leave both inserted.

## Status (2026-12-12)
- eMMC runs `core-image-base` + RT kernel + read-only root (verified: `PREEMPT_RT`, `/` ro, mDNS, SSH).
- Baseline `cyclictest` (60 s, hackbench load, *before* isolation/tuning): max 28-51 us on 4 CPUs,
  ~1.7 ms spikes on cpu0 and cpu4 (suspected schedutil/firmware DVFS).
- `odroid-rt-image` (isolation, governor, /data, persistent SSH key) is written and parse/config-checked
  but **not yet built or flashed**. Next: build, flash over network, `cyclictest -a 4,5` for 5+ min, compare.

## Working with the user
- The user wants to **run builds themselves**: prepare and verify config (parse, short tasks like
  `kernel_configcheck`), then hand them the `bitbake` command instead of starting long builds.
- Fine for Claude to SSH to the board, inspect, and flash it when asked; confirm destructive steps first.
- Explain the why briefly; the user is learning Yocto hands-on.
