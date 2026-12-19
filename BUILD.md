# Building FFmpeg for Mariner

FFmpeg artifact for the [Mariner](https://github.com/mariner-hq/mariner)
distribution pipeline.

Builds `ffmpeg` + `ffprobe` from upstream source (ffmpeg.org tarball,
sha256-pinned) with the codec/hwaccel set Mariner needs, and publishes them
as a multi-arch GHCR image: `ghcr.io/mariner-hq/mariner-ffmpeg:<ffmpeg
version>` with `linux/amd64` and `linux/arm64` manifests.

The binaries are **not fully static**. Codecs and system libraries link
against Debian trixie (`libva`, `libass`, `libaom`, x264/x265, …), and the
image's runtime stage carries the matching runtime packages. That is
deliberate: this repo's first VAAPI implementation hand-built a static
`libva`/Mesa closure and was replaced with Debian's distro-QA'd matched pair
(see git history). A static binary cannot be combined with a distro driver
anyway: `libva` and oneVPL `dlopen` their drivers at runtime.

Mariner's root `Dockerfile` pulls the binaries out of this image via a
`COPY --from` pass-through stage, so the ffmpeg compile never runs during
app publishes. The app runtime image must install this build's runtime
libraries (list below); it does not inherit this image's layers.

## Feature set

| Area | Built |
|---|---|
| Software encode | `libx264`, `libx265`, `libaom-av1`, `aac`, `libmp3lame`, `libopus`, `libvorbis` |
| NVIDIA | `h264_nvenc`, `hevc_nvenc`, `av1_nvenc`; `h264/hevc/av1/vp9` cuvid decode |
| VAAPI (AMD + Intel) | `h264_vaapi`, `hevc_vaapi`, `av1_vaapi`; VAAPI decode |
| Intel QSV | `h264_qsv`, `hevc_qsv` (encode + decode): **amd64 only** |
| V4L2 M2M | `h264_v4l2m2m` (ARM / Raspberry Pi) |
| Subtitles | `ass` + `subtitles` filters (libass, for burn-in) |
| HDR tone mapping | `zscale` (libzimg) + `tonemap` filters for HDR -> SDR |
| AV1 decode | `libdav1d` (software) + native |

Deliberately not built: Vulkan decode (no shipped use case yet), `libvpx`
(VP8/VP9 encode is exposed by the API but runs with default settings that are
too slow for live streaming: the server should reject those codecs rather
than spawn a doomed encode), vdpau, libplacebo/CUDA filters. HDR tone mapping
uses the CPU `zscale`/`tonemap` chain; full-GPU tone mapping remains a future
investigation.

### NVENC driver floor (important)

The compiled `nv-codec-headers` version is the **minimum host driver for every
NVENC codec**: the check happens when the encoder session opens, before any
codec is selected. This artifact is built against **12.1**, so NVENC requires
**driver ≥ 530.41.03** on Linux.

- 12.1 still includes AV1 encode; AV1 encoding additionally needs an Ada/RTX 40
  or newer GPU (Mariner probes and fails closed elsewhere).
- Older *cards* are fine on driver 530+ (Maxwell 2 / GTX 900 and later). The
  floor excludes old *drivers*, not old hardware. The one real case is a host
  on Debian 12's stock 525 driver: it needs NVIDIA's repository (535+).
- Do not bump to 13.x: 13.1 requires driver 610 and breaks H.264/HEVC on the
  common 535/550/570/580 hosts. Newer drivers accept older NVENC APIs, never
  the reverse.

The GHCR tag is derived from `ENV FFMPEG_VERSION`, so re-publishing replaces
the tag's contract. Document any floor change in the [Docker guide](https://github.com/mariner-hq/mariner-docs/blob/main/docs/guide/docker.md).

## Runtime dependencies (consumer image)

The app image copies only the two binaries, so it must install:

```
libva2 libva-drm2 mesa-va-drivers libdrm2      # VAAPI: AMD (Mesa) + Intel (iHD)
intel-media-va-driver                          #   Intel VAAPI driver (main, no non-free)
libvpl2 libmfx-gen1.2                          # QSV: dispatcher + GPU implementation
libass9 fontconfig fonts-dejavu-core           # libass filters + a real font
libaom3                                        # software AV1 encode
libzimg2                                       # HDR tone mapping (zscale filter)
libmp3lame0 libopus0 libvorbis0a libvorbisenc2 libx264-164 libx265-215
```

`intel-media-va-driver` and `intel-media-va-driver-non-free` conflict (both
ship `iHD_drv_video.so`); this project uses the main one only. NVIDIA needs
no runtime packages: driver libraries come from the host via the container
toolkit. On `linux/arm64`, Debian has no Intel VAAPI/QSV packages, so the
Dockerfile gates `intel-media-va-driver`, `libvpl-dev`, `libvpl2`,
`libmfx-gen1.2`, and `--enable-libvpl` to `TARGETARCH=amd64`; arm64 ships
VAAPI, V4L2-M2M, NVENC/NVDEC, and the software codecs.

## Publish

Run the **Publish FFmpeg Artifact** workflow manually
(`Actions → Publish FFmpeg Artifact → Run workflow`). It builds each
architecture on its native GitHub-hosted runner (`ubuntu-latest` for amd64,
`ubuntu-24.04-arm` for arm64), loads the image locally, runs
`scripts/smoke.sh` (binaries load, encoder/decoder/filter/hwaccel surface,
software encodes, libass burn-in; QSV checks only on amd64), pushes each
arch by digest, and merges the two digests into the version tag's
multi-arch manifest list.

The smoke test is GPU-free by design. Hardware init/encode checks need a GPU
host and stay manual:

```sh
# one real encode per available encoder, on a GPU machine
docker exec mariner ffmpeg -f lavfi -i testsrc=d=0.2:s=320x180 -pix_fmt yuv420p \
  -c:v h264_nvenc -frames:v 1 -f null -
```

This runs rarely: per ffmpeg version, or when the version/headers pins in the
`Dockerfile` change. There are no build args: every pin (ffmpeg version + sha,
dav1d, nv-codec-headers) is a hardcoded `ENV` value, so changing one is a code
change, never a build input.

## Local build

```sh
# Native Apple Silicon / ARM host
docker buildx build --platform linux/arm64 \
  -t ghcr.io/mariner-hq/mariner-ffmpeg:9.0.1 --load .
./scripts/smoke.sh ghcr.io/mariner-hq/mariner-ffmpeg:9.0.1

# amd64 host (or cross-build with QEMU for a local check)
docker buildx build --platform linux/amd64 \
  -t ghcr.io/mariner-hq/mariner-ffmpeg:9.0.1 --load .
./scripts/smoke.sh ghcr.io/mariner-hq/mariner-ffmpeg:9.0.1
```

The build fails loudly if a tarball doesn't match its pinned digest.

## Why source-built?

Debian's ffmpeg package drags in ~430MB of codec libraries and is configured
for the distro's own feature set. Third-party static builds (johnvansickle,
BtbN) either lack the encoders we need or hand the supply chain to someone
else. Building from the pinned upstream tarball keeps the binary
origin-trusted with exactly the feature set we need; the distro supplies the
shared driver libraries.
