ARG DEBIAN_BASE=debian:bookworm-slim
FROM --platform=$TARGETPLATFORM ${DEBIAN_BASE}
ARG DEBIAN_SNAPSHOT=20261201T000000Z
ENV DEBIAN_FRONTEND=noninteractive
RUN rm -f /etc/apt/sources.list.d/* /etc/apt/sources.list && \
    printf 'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian/%s bookworm main\n' "$DEBIAN_SNAPSHOT" > /etc/apt/sources.list && \
    apt-get -o Acquire::Check-Valid-Until=false update && \
    apt-get install -y --no-install-recommends systemd-sysv udev dbus ifupdown iproute2 isc-dhcp-client ca-certificates kmod sudo vim-tiny less && \
    apt-get clean && rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/*
RUN printf 'auto lo\niface lo inet loopback\n\nallow-hotplug eth0\niface eth0 inet dhcp\n' > /etc/network/interfaces && \
    printf 'panther-x2\n' > /etc/hostname && \
    printf '127.0.0.1 localhost\n127.0.1.1 panther-x2\n' > /etc/hosts && \
    ln -sf /lib/systemd/system/multi-user.target /etc/systemd/system/default.target && \
    touch /etc/machine-id && \
    test -x /sbin/init
STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
