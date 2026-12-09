ARG DEBIAN_BASE=debian:bookworm-slim
FROM --platform=$TARGETPLATFORM ${DEBIAN_BASE}

ARG DEBIAN_SNAPSHOT=20261201T000000Z
ENV DEBIAN_FRONTEND=noninteractive

RUN rm -f /etc/apt/sources.list.d/* /etc/apt/sources.list && \
    printf 'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian/%s bookworm main\n' "$DEBIAN_SNAPSHOT" > /etc/apt/sources.list && \
    apt-get -o Acquire::Check-Valid-Until=false update && \
    apt-get install -y --no-install-recommends \
      systemd-sysv udev busybox-static dbus iproute2 isc-dhcp-client \
      ca-certificates kmod passwd && \
    apt-get clean && rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/* /usr/share/doc/* /usr/share/man/* /usr/share/locale/*

COPY panther-x2-network.sh /usr/local/sbin/panther-x2-network.sh
COPY panther-x2-network.service /etc/systemd/system/panther-x2-network.service

# This is a controlled kernel-screening image: permit passwordless root autologin only
# on the serial test console (ttyS2). Do not enable passwordless login on tty1.
RUN passwd -d root && \
    printf 'ttyS2\n' > /etc/securetty && \
    mkdir -p /etc/systemd/system/serial-getty@ttyS2.service.d && \
    printf '[Service]\nExecStart=\nExecStart=-/sbin/agetty --autologin root --keep-baud 1500000,115200,38400 %%I $TERM\n' \
      > /etc/systemd/system/serial-getty@ttyS2.service.d/autologin.conf

# BuildKit bind-mounts /etc/hosts and /etc/hostname read-only during RUN.
# Configure these files after exporting the rootfs in the host workflow instead.
RUN chmod 0755 /usr/local/sbin/panther-x2-network.sh && \
    mkdir -p /etc/systemd/system/multi-user.target.wants /var/log/journal /var/lib/dhcp && \
    ln -sf ../panther-x2-network.service /etc/systemd/system/multi-user.target.wants/panther-x2-network.service && \
    ln -sf /lib/systemd/system/multi-user.target /etc/systemd/system/default.target && \
    touch /etc/machine-id && \
    awk -F: '$1 == "root" && $2 == "" { ok=1 } END { exit !ok }' /etc/shadow && \
    grep -Fxq ttyS2 /etc/securetty && \
    grep -Fq -- '--autologin root' /etc/systemd/system/serial-getty@ttyS2.service.d/autologin.conf && \
    busybox --list | grep -Fxq switch_root && \
    busybox --list | grep -Fxq mount && \
    busybox --list | grep -Fxq chroot && \
    busybox --list | grep -Fxq sh && \
    test -x /sbin/init

STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
