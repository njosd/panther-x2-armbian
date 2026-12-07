ARG DEBIAN_BASE=debian:bookworm-slim@sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e
FROM --platform=linux/arm64 ${DEBIAN_BASE}

ARG SNAPSHOT=20261201T000000Z
ENV DEBIAN_FRONTEND=noninteractive

RUN rm -f /etc/apt/sources.list.d/* /etc/apt/sources.list && \
    printf 'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian/%s bookworm main\n' "$SNAPSHOT" > /etc/apt/sources.list && \
    apt-get -o Acquire::Check-Valid-Until=false update && \
    apt-get install -y --no-install-recommends \
      bash coreutils findutils grep sed gawk procps util-linux \
      iproute2 ethtool tcpdump iperf3 isc-dhcp-client iputils-ping bind9-dnsutils \
      ca-certificates && \
    apt-get clean && rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/* /usr/share/doc/* /usr/share/man/* /usr/share/locale/*

RUN mkdir -p /3e /dev /proc /sys /evidence/network /archive /tmp/3e
COPY 3e/enter-3e.sh /3e/enter-3e.sh

RUN chmod 0755 /3e/enter-3e.sh && \
    printf '%s\\n' \
      'project=Panther-X2-Project-A-N8-9' \
      'mode=interactive-manual-network-test' \
      'scope=onboard-Ethernet-and-SU08G-TF-only' \
      'automatic_eth0_up=no' \
      'automatic_eee_change=no' \
      'automatic_dhcp=no' \
      'automatic_arp_ping_or_test_frames=no' \
      'eMMC_mount=no' \
      'target_data=SU08G_TF_3E_DATA' \
      > /3e/N8-9-SCOPE.txt && \
    dpkg-query -W > /3e/TOOL-INVENTORY.tsv && \
    for t in bash chroot ip ethtool tcpdump iperf3 dhclient ping dig; do command -v "$t" || true; done \
      > /3e/TOOL-PATHS.txt
