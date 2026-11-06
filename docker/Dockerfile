FROM debian:bookworm

RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    build-essential bash bc binutils bison bzip2 ca-certificates ccache cpio diffutils dosfstools \
    fdisk file findutils flex g++ gcc genimage git gzip libelf-dev libgnutls28-dev libssl-dev lz4 \
    make mtools patch perl python3 python3-dev python3-pil librsvg2-bin rsync sed squashfs-tools swig tar unzip wget which xz-utils \
    && rm -rf /var/lib/apt/lists/*

RUN useradd -m -u 501 builder \
    && mkdir -p /buildroot /output /dl /ccache /out \
    && chown builder:builder /buildroot /output /dl /ccache /out

USER builder
ENV BR2_DL_DIR=/dl BR2_CCACHE_DIR=/ccache
WORKDIR /src
