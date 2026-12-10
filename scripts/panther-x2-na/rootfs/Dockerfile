ARG DEBIAN_BASE=debian:bookworm-slim@sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e
FROM --platform=$TARGETPLATFORM ${DEBIAN_BASE}
ARG DEBIAN_SNAPSHOT=20261201T000000Z
ENV DEBIAN_FRONTEND=noninteractive
RUN rm -f /etc/apt/sources.list.d/* /etc/apt/sources.list && \
    printf 'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian/%s bookworm main\n' "$DEBIAN_SNAPSHOT" > /etc/apt/sources.list && \
    printf 'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian/%s bookworm-updates main\n' "$DEBIAN_SNAPSHOT" >> /etc/apt/sources.list && \
    printf 'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian-security/%s bookworm-security main\n' "$DEBIAN_SNAPSHOT" >> /etc/apt/sources.list && \
    apt-get -o Acquire::Check-Valid-Until=false update && \
    apt-get install -y --no-install-recommends systemd systemd-sysv udev dbus iproute2 ca-certificates kmod sudo vim-tiny less && \
    apt-get clean && rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/*
RUN mkdir -p /etc/systemd/network /etc/systemd/system/multi-user.target.wants && \
    printf '[Match]\nName=en* eth*\n\n[Network]\nDHCP=yes\n' > /etc/systemd/network/20-wired.network && \
    printf 'panther-x2\n' > /etc/hostname && \
    ln -sf /lib/systemd/system/multi-user.target /etc/systemd/system/default.target && \
    ln -sf /lib/systemd/system/systemd-networkd.service /etc/systemd/system/multi-user.target.wants/systemd-networkd.service && \
    touch /etc/machine-id && \
    test -x /sbin/init && \
    test -x /lib/systemd/systemd-networkd && \
    test -e /lib/systemd/system/systemd-networkd.service
STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
