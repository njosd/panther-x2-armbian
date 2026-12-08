ARG DEBIAN_BASE=debian:bookworm-slim@sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e
FROM --platform=linux/amd64 ${DEBIAN_BASE}

ARG DEBIAN_SNAPSHOT=20261201T000000Z
ARG TOOLCHAIN_SHA256=ea12d99f87848009270277afe5d03fac873cb869784a39387183835f743014d9
ARG TOOLCHAIN_URL=https://github.com/ophub/kernel/releases/download/toolchain/arm-gnu-toolchain-15.3.rel1-x86_64-aarch64-none-linux-gnu.tar.xz

ENV DEBIAN_FRONTEND=noninteractive
ENV ARCH=arm64
ENV CROSS_COMPILE=aarch64-none-linux-gnu-
ENV PATH=/opt/arm-gnu-toolchain-15.3.rel1-x86_64-aarch64-none-linux-gnu/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

RUN rm -f /etc/apt/sources.list.d/* /etc/apt/sources.list && \
    printf 'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian/%s bookworm main\n' "$DEBIAN_SNAPSHOT" > /etc/apt/sources.list && \
    printf 'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian-security/%s bookworm-security main\n' "$DEBIAN_SNAPSHOT" >> /etc/apt/sources.list && \
    apt-get -o Acquire::Check-Valid-Until=false update && \
    apt-get install -y --no-install-recommends \
      build-essential make bc bison flex \
      libssl-dev libelf-dev libncurses-dev zlib1g-dev libzstd-dev liblz4-dev \
      dwarves device-tree-compiler rsync git curl ca-certificates \
      python3 python3-yaml python3-pyelftools perl pkg-config \
      gawk patch diffutils file xz-utils zstd cpio tar gzip bzip2 unzip \
      e2fsprogs gdisk util-linux parted u-boot-tools udev \
      && apt-get clean && rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/*

RUN curl --fail --location --retry 5 --retry-delay 2 "$TOOLCHAIN_URL" -o /tmp/toolchain.tar.xz && \
    echo "$TOOLCHAIN_SHA256  /tmp/toolchain.tar.xz" | sha256sum --check --status && \
    mkdir -p /opt && tar -xJf /tmp/toolchain.tar.xz -C /opt && \
    rm -f /tmp/toolchain.tar.xz && \
    aarch64-none-linux-gnu-gcc --version | head -n 1 && \
    aarch64-none-linux-gnu-ld --version | head -n 1

WORKDIR /work
CMD ["/bin/bash"]
