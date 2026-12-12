# Yocto (scarthgap) build host: Ubuntu 24.04 + the Yocto host packages. Nothing else.
# Inside: source poky/oe-init-build-env /work/build && bitbake odroid-rt-image
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      gawk wget git diffstat unzip texinfo gcc build-essential chrpath socat \
      cpio python3 python3-pip python3-pexpect xz-utils debianutils iputils-ping \
      python3-git python3-jinja2 python3-subunit zstd lz4 file locales libacl1 \
      ca-certificates sudo bmap-tools openssh-client less vim-tiny \
 && locale-gen en_US.UTF-8 \
 && rm -rf /var/lib/apt/lists/* \
 # BitBake refuses to run as root: use the image's "ubuntu" user (uid 1000)
 && echo "ubuntu ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/ubuntu \
 # Build dir lives on a Docker volume at /work (Linux filesystem, not NTFS)
 && mkdir -p /work && chown ubuntu:ubuntu /work \
 # Repo is bind-mounted with a different owner on Windows
 && git config --system --add safe.directory '*'

ENV LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
USER ubuntu
WORKDIR /repo
