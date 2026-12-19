# syntax=docker/dockerfile:1
#
# FFmpeg artifact for Mariner. Ships ffmpeg + ffprobe with the codec and
# hwaccel set Mariner needs. Not a fully static binary: codec/system libs link
# against the distro (VAAPI's libva, libass, libaom, …) and the runtime stage
# carries the matching Debian libs. That is deliberate — see the libva note
# below (a distro-QA'd, matched pair beats a hand-built static closure).
# NVENC encode AND CUVID/NVDEC decode work via nv-codec-headers (talks to host
# /dev/nvidia* fds — no CUDA SDK needed at build time, the driver libs come
# from the host at runtime, same as NVENC).
#
# Pinned from upstream, sha256-verified : ffmpeg, dav1d, nv-codec-headers.
# Multi-arch artifact: linux/amd64 and linux/arm64 share this Dockerfile and
# are published as one manifest list at the version tag. Build locally with
# `docker buildx build --platform linux/arm64 .` (native on Apple Silicon).
# Intel QSV/oneVPL packages are amd64-only; the arm64 build carries VAAPI,
# V4L2-M2M, NVENC, and the software codecs instead.
#
# NVENC API floor: the compiled nv-codec-headers version IS the minimum host
# driver for *every* NVENC codec (the check runs at encoder-session open, before
# codec selection). 12.1 -> driver >= 530.41.03, and it still has AV1 encode.
# Do not bump to 13.x: 13.1 requires driver 610 and would break H.264/HEVC on
# the far more common 535/550/570/580 hosts. Newer drivers accept older NVENC
# APIs, never the reverse.
#
# Known gaps: vdpau not linked; Vulkan decode not built (no shipped use case);
# CUDA *filters* (scale_cuda/tonemap_cuda) need the CUDA SDK at build time.
# HDR tone mapping uses the CPU zscale (libzimg) + tonemap chain; GPU filters
# (libplacebo/CUDA) are deliberately not built yet.

FROM debian:trixie-slim AS builder
ARG TARGETARCH

ENV FFMPEG_VERSION=9.0.1
# sha256 of https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz (bump together)
ENV FFMPEG_SHA256=cf38e0e28c7e5605942c4a77755349b0145804a397af37eb1fb4c77cb237f635
# AV1 decoder — built from source (Debian ships no static libdav1d).
ENV DAV1D_VERSION=1.5.4
ENV DAV1D_SHA256=a1d5b63d2d38ec9bd03acf643caa51fa22edd1e89c5a109c4807717216bbec07
# NVENC headers (FFmpeg's repo); driver libs come from the host at runtime.
# 12.1 keeps the driver floor at 530 and includes AV1 encode (12.2 would raise
# the floor to 550; 13.1 to 610). See the header comment before bumping.
ENV NV_CODEC_HEADERS_VERSION=12.1.14.1
# sha256 of the GitHub release tarball above (bump together with the version).
ENV NV_CODEC_HEADERS_SHA256=043e46265517855f13bcb98b3a225b2761b2a83983b1645fa1d05876f1c3a781

# Toolchain + codec libs. dav1d is source-built static (Debian ships no
# archive); x264/x265/libva/libass/libaom link shared, and the runtime stage
# below installs the matching Debian runtime packages.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential pkg-config nasm yasm meson ninja-build python3 \
        libx264-dev libx265-dev libnuma-dev \
        libmp3lame-dev libopus-dev libvorbis-dev \
        libva-dev libdrm-dev \
        libass-dev libaom-dev libzimg-dev \
        ca-certificates curl \
    && if [ "$TARGETARCH" = "amd64" ]; then \
        apt-get install -y --no-install-recommends libvpl-dev; \
    fi \
    && MULTIARCH="$(dpkg-architecture -qDEB_HOST_MULTIARCH)" \
    && sed -i 's/-lgcc_s/-lgcc/g' "/usr/lib/${MULTIARCH}/pkgconfig/x265.pc" \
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
    && echo "${NV_CODEC_HEADERS_SHA256}  /tmp/nvch.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/nvch.tar.gz -C /tmp \
    && make -C "/tmp/nv-codec-headers-${NV_CODEC_HEADERS_VERSION}" install

# Upstream ffmpeg, integrity-checked.
RUN curl -fsSL "https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz" \
        -o /tmp/ffmpeg.tar.xz \
    && echo "${FFMPEG_SHA256}  /tmp/ffmpeg.tar.xz" | sha256sum -c - \
    && tar -xJf /tmp/ffmpeg.tar.xz -C /tmp

WORKDIR /tmp/ffmpeg-${FFMPEG_VERSION}
# libva/libdrm link shared from the distro (matched to the runtime Mesa/iHD
# driver). libass is the `ass`/`subtitles` filters (subtitle burn-in);
# libaom-av1 is the software AV1 encoder Mariner's AV1 decode probe needs
# (it encodes a 10-bit clip to test that the GPU can surface-decode AV1).
RUN MULTIARCH="$(dpkg-architecture -qDEB_HOST_MULTIARCH)" \
    && QSV="" \
    && if [ "$TARGETARCH" = "amd64" ]; then QSV="--enable-libvpl"; fi \
    && PKG_CONFIG_PATH="/ffbuild/prefix/lib/pkgconfig:/usr/lib/${MULTIARCH}/pkgconfig" ./configure \
        --prefix=/ffbuild/prefix \
        --disable-doc --disable-debug --disable-ffplay \
        --enable-gpl --enable-version3 \
        --enable-libx264 --enable-libx265 \
        --enable-libdav1d --enable-libmp3lame --enable-libopus --enable-libvorbis \
        --enable-libaom \
        --enable-libass \
        --enable-libzimg \
        --enable-nvenc --enable-ffnvcodec \
        --enable-cuvid --enable-nvdec \
        $QSV \
        --enable-vaapi --enable-libdrm --enable-pic \
    && make -j"$(nproc)" \
    && make install \
    && cp COPYING.GPLv3 /ffbuild/COPYING.GPLv3

# ── Runtime: binaries + Debian's matched codec/driver libs. The same distro
#    the builder linked against -> no ABI drift.
#
#    • libva2/libdrm2      VAAPI API + DRM backend
#    • mesa-va-drivers     AMD radeonsi VAAPI driver
#    • intel-media-va-driver (iHD)  Intel VAAPI (Gen9+) — the `vaapi` mechanism
#      (amd64 only)
#    • libvpl2             oneVPL *dispatcher* (QSV, amd64 only)
#    • libmfx-gen1.2       oneVPL GPU implementation the dispatcher loads
#      (QSV, amd64 only)
#    • libass9 + fontconfig + fonts-dejavu-core  the `ass`/`subtitles` filters
#      need a real font on disk; libass alone cannot render burn-in.
#    • libzimg2            HDR tone mapping (`zscale` filter; paired with tonemap)
#    • libaom3             software AV1 encode (10-bit probe clip + API path)
#    • x264/x265/lame/opus/vorbis runtime libs for the shared builds
FROM debian:trixie-slim
ARG TARGETARCH

RUN apt-get update && apt-get install -y --no-install-recommends \
        libva2 libva-drm2 mesa-va-drivers libdrm2 \
        libass9 fontconfig fonts-dejavu-core libaom3 libzimg2 \
        libmp3lame0 libopus0 libvorbis0a libvorbisenc2 libx264-164 libx265-215 \
    && if [ "$TARGETARCH" = "amd64" ]; then \
        apt-get install -y --no-install-recommends \
            intel-media-va-driver libvpl2 libmfx-gen1.2; \
    fi \
    && rm -rf /var/lib/apt/lists/*

COPY --from=builder /ffbuild/prefix/bin/ffmpeg /usr/local/bin/ffmpeg
COPY --from=builder /ffbuild/prefix/bin/ffprobe /usr/local/bin/ffprobe
COPY --from=builder /ffbuild/COPYING.GPLv3 /usr/local/share/licenses/ffmpeg/COPYING.GPLv3
