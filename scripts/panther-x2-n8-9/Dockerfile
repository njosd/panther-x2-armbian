FROM --platform=linux/arm64 debian:bookworm-slim

ARG SNAPSHOT=20261201T000000Z
ENV DEBIAN_FRONTEND=noninteractive

RUN rm -f /etc/apt/sources.list.d/* /etc/apt/sources.list && \
    printf 'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian/%s bookworm main\n' "$SNAPSHOT" > /etc/apt/sources.list && \
    apt-get -o Acquire::Check-Valid-Until=false update && \
    apt-get install -y --no-install-recommends \
      bash coreutils findutils grep sed gawk diffutils procps psmisc util-linux \
      file less xxd unzip zip xz-utils zstd bzip2 gzip tar \
      iproute2 ethtool tcpdump trace-cmd strace iperf3 \
      isc-dhcp-client iputils-ping bind9-dnsutils netcat-openbsd \
      device-tree-compiler binutils kmod pciutils usbutils libdrm-tests mmc-utils \
      python3 python3-serial bsdextrautils ca-certificates && \
    apt-get clean && rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/* /usr/share/doc/* /usr/share/man/* /usr/share/locale/*

COPY 3e/ /3e/

RUN chmod 0755 /3e/enter-3e.sh /3e/boot-baseline.sh /3e/profiles/platform-readonly.sh && \
    mkdir -p /evidence/baseline /evidence/platform /archive /tmp/3e && \
    printf '%s\n' \
      'project=Panther-X2-Project-A-N8-9' \
      'mode=interactive-manual-network-test' \
      'automatic_eth0_up=no' \
      'automatic_eee_change=no' \
      'automatic_dhcp=no' \
      'automatic_arp_ping_or_test_frames=no' \
      'eMMC_mount=no' \
      'target_data=SU08G_TF_3E_DATA' \
      > /3e/N8-9-SCOPE.txt && \
    dpkg-query -W > /3e/TOOL-INVENTORY.tsv && \
    for t in bash chroot ip ethtool tcpdump trace-cmd strace iperf3 dhclient ping dig nc \
             file less xxd unzip zip xz zstd dtc fdtget fdtput modetest mmc lsusb lspci \
             readelf objdump nm python3; do command -v "$t" || true; done \
      > /3e/TOOL-PATHS.txt
