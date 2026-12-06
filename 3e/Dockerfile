FROM --platform=linux/arm64 debian:bookworm-slim

ARG SNAPSHOT=20261201T000000Z
ENV DEBIAN_FRONTEND=noninteractive
RUN rm -f /etc/apt/sources.list.d/* /etc/apt/sources.list && \
    printf 'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian/%s bookworm main\n' "$SNAPSHOT" > /etc/apt/sources.list && \
    apt-get -o Acquire::Check-Valid-Until=false update && \
    apt-get install -y --no-install-recommends \
      bash coreutils findutils grep sed gawk diffutils procps psmisc util-linux \
      file less xxd unzip zip xz-utils zstd bzip2 gzip tar \
      util-linux \
      iproute2 ethtool tcpdump trace-cmd strace iperf3 \
      device-tree-compiler binutils kmod pciutils usbutils libdrm-tests mmc-utils python3 python3-serial bsdextrautils \
      ca-certificates && \
    apt-get clean && rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/* /usr/share/doc/* /usr/share/man/* /usr/share/locale/*


RUN mkdir -p /3e /run /tmp
RUN dpkg-query -W > /3e/TOOL-INVENTORY.tsv
RUN for t in bash chroot ip ethtool tcpdump trace-cmd strace iperf3 file less xxd unzip zip xz zstd dtc fdtget fdtput modetest mmc lsusb lspci readelf objdump nm python3; do command -v "$t" || true; done > /3e/TOOL-PATHS.txt
