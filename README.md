# ODROID-N2 Yocto: real-time, read-only Linux

Yocto scarthgap (5.0) for the Hardkernel ODROID-N2: PREEMPT_RT kernel (CPUs 4-5 isolated),
read-only root + writable `/data`, SSH as `root@odroid-n2.local`.
Plain BitBake: layers are git submodules, build config comes from `meta-odroid/conf/templates/default/`.

## Get the source
```sh
git clone --recurse-submodules <repo-url>
```

## Build: VS Code Dev Container (Windows or Linux)
Needs Docker (Docker Desktop with WSL 2 on Windows) and the *Dev Containers* extension.
Ctrl+Shift+P → **Dev Containers: Reopen in Container**, then in the terminal:
```sh
TEMPLATECONF=/repo/meta-odroid/conf/templates/default source poky/oe-init-build-env /work/build
bitbake odroid-rt-image
```
The build dir `/work/build` is a Docker volume (`odroid-yocto-work`): Yocto doesn't work on NTFS.
New terminal later: `source poky/oe-init-build-env /work/build`.
Copy the image out: `mkdir -p out && cp -L /work/build/tmp/deploy/images/hardkernel-odroidn2/odroid-rt-image-hardkernel-odroidn2.wic.{bz2,bmap} out/`

On Windows, give WSL enough resources in `%UserProfile%\.wslconfig` (`[wsl2]` `memory=16GB`, `processors=8`)
and keep ~60 GB free. First build: 1-2 h.

## Build: Linux, natively
Install the Yocto host packages (see `.devcontainer/Dockerfile`), then the same two commands with
`build-native` instead of `/work/build`.

## Flash and boot
`sudo bmaptool copy odroid-rt-image-hardkernel-odroidn2.wic.bz2 /dev/sdX` (or balenaEtcher on Windows).
Boot switch on **MMC**; the N2 boots **eMMC before SD**. Ethernet + power, then `ssh root@odroid-n2.local`
(empty password, dev setting: remove from `local.conf.sample` for production).

## Real-time use
```sh
taskset -c 4 chrt -f 80 ./myapp                  # CPU 4, SCHED_FIFO 80
cyclictest -m -p 90 -a 4,5 -t 2 -i 200 -D 5m     # latency on the isolated cores
```
