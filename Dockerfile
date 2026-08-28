# syntax=docker/dockerfile:1
#
# Static FFmpeg artifact for Mariner. Ships ffmpeg + ffprobe with the codec and
# hwaccel set Mariner needs. VAAPI (AMD/Intel) uses Debian's libva + Mesa VA
# driver — a distro-QA'd, matched pair (no source build, no fragile ABI math).
# NVENC encode AND CUVID/NVDEC decode work via nv-codec-headers (talks to host
# /dev/nvidia* fds — no CUDA SDK needed at build time, the driver libs come
# from the host at runtime, same as NVENC).
#
# Pinned from upstream, sha256-verified : ffmpeg, dav1d, nv-codec-headers.
# Build/publish: docker build -t ghcr.io/mariner-hq/mariner-ffmpeg:9.0.1 . && push
#
# Known gaps: vdpau not linked; CUDA *filters* (scale_cuda/tonemap_cuda) need
# the CUDA SDK at build time and are out of scope.

FROM debian:trixie-slim AS builder

ENV FFMPEG_VERSION=9.0.1
# sha256 of https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz (bump together)
ENV FFMPEG_SHA256=cf38e0e28c7e5605942c4a77755349b0145804a397af37eb1fb4c77cb237f635
# AV1 decoder — built from source (Debian ships no static libdav1d).
ENV DAV1D_VERSION=1.5.4
ENV DAV1D_SHA256=a1d5b63d2d38ec9bd03acf643caa51fa22edd1e89c5a109c4807717216bbec07
# NVENC headers (FFmpeg's repo); driver libs come from the host at runtime.
ENV NV_CODEC_HEADERS_VERSION=13.1.15.0

# Toolchain + codec libs. x264/x265/dav1d link static; libva links shared.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential pkg-config nasm yasm meson ninja-build python3 \
        libx264-dev libx265-dev libnuma-dev \
        libmp3lame-dev libopus-dev libvorbis-dev \
        libva-dev libdrm-dev libvpl-dev \
        ca-certificates curl \
    && sed -i 's/-lgcc_s/-lgcc/g' /usr/lib/x86_64-linux-gnu/pkgconfig/x265.pc \
    && rm -rf /var/lib/apt/lists/*

# dav1d — static AV1 decode.
RUN curl -fsSL \
        "https://code.videolan.org/videolan/dav1d/-/archive/${DAV1D_VERSION}/dav1d-${DAV1D_VERSION}.tar.gz" \
        -o /tmp/dav1d.tar.gz \
    && echo "${DAV1D_SHA256}  /tmp/dav1d.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/dav1d.tar.gz -C /tmp \
    && meson setup /tmp/dav1d-build "/tmp/dav1d-${DAV1D_VERSION}" \
        --prefix=/ffbuild/prefix --libdir=lib \
        --default-library=static --buildtype=release \
    && ninja -C /tmp/dav1d-build install

RUN curl -fsSL \
        "https://github.com/FFmpeg/nv-codec-headers/releases/download/n${NV_CODEC_HEADERS_VERSION}/nv-codec-headers-${NV_CODEC_HEADERS_VERSION}.tar.gz" \
        -o /tmp/nvch.tar.gz \
    && tar -xzf /tmp/nvch.tar.gz -C /tmp \
    && make -C "/tmp/nv-codec-headers-${NV_CODEC_HEADERS_VERSION}" install

# Upstream ffmpeg, integrity-checked.
RUN curl -fsSL "https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz" \
        -o /tmp/ffmpeg.tar.xz \
    && echo "${FFMPEG_SHA256}  /tmp/ffmpeg.tar.xz" | sha256sum -c - \
    && tar -xJf /tmp/ffmpeg.tar.xz -C /tmp

WORKDIR /tmp/ffmpeg-${FFMPEG_VERSION}
# Codecs static; libva/libdrm shared from the distro (matched to runtime Mesa).
RUN PKG_CONFIG_PATH=/ffbuild/prefix/lib/pkgconfig:/usr/lib/x86_64-linux-gnu/pkgconfig ./configure \
        --prefix=/ffbuild/prefix \
        --disable-doc --disable-debug --disable-ffplay \
        --enable-gpl --enable-version3 \
        --enable-libx264 --enable-libx265 \
        --enable-libdav1d --enable-libmp3lame --enable-libopus --enable-libvorbis \
        --enable-nvenc --enable-ffnvcodec \
        --enable-cuvid --enable-nvdec \
        --enable-libvpl \
        --enable-vaapi --enable-libdrm --enable-pic \
    && make -j"$(nproc)" \
    && make install \
    && cp COPYING.GPLv3 /ffbuild/COPYING.GPLv3

# ── Runtime: binaries + Debian's matched libva/Mesa VA driver (the same
#    distro-verified pair the builder linked against -> no ABI drift).
FROM debian:trixie-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
        libva2 libva-drm2 mesa-va-drivers libdrm2 libvpl2 \
        libmp3lame0 libopus0 libvorbis0a libvorbisenc2 libx264-164 libx265-215 \
    && rm -rf /var/lib/apt/lists/*

COPY --from=builder /ffbuild/prefix/bin/ffmpeg /usr/local/bin/ffmpeg
COPY --from=builder /ffbuild/prefix/bin/ffprobe /usr/local/bin/ffprobe
COPY --from=builder /ffbuild/COPYING.GPLv3 /usr/local/share/licenses/ffmpeg/COPYING.GPLv3
