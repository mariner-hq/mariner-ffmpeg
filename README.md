<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/logo.svg">
    <img src=".github/logo-light.svg" width="96" alt="Port Light, the Mariner lighthouse">
  </picture>
</p>
<h1 align="center">Mariner FFmpeg</h1>

The FFmpeg and ffprobe distribution used by the [Mariner Server](https://github.com/mariner-hq/mariner) Docker image.

This repository builds FFmpeg from pinned upstream sources with the codecs, filters and hardware acceleration support required by Mariner.

**Installing Mariner?** The [Docker image](https://github.com/mariner-hq/mariner-docs/blob/main/docs/guide/docker.md) already includes everything you need.

## Distribution

```text
ghcr.io/mariner-hq/mariner-ffmpeg
```

| Architecture | Availability |
|---|---|
| Linux amd64 | Supported |
| Linux arm64 | Supported |

The binaries use Debian shared libraries and matching runtime dependencies, allowing hardware drivers to load at runtime.

## Capabilities

- H.264, HEVC and AV1 encoding and decoding
- NVIDIA NVENC and NVDEC
- Intel Quick Sync and VAAPI
- AMD VAAPI
- V4L2 M2M
- HDR tone mapping and subtitle rendering

Hardware availability depends on the architecture, host drivers and physical device.

## Building and publishing

FFmpeg is built independently of the Mariner server so application releases can reuse a tested media toolchain.

[Build instructions](BUILD.md#local-build) · [Codec support](BUILD.md#feature-set) · [Runtime dependencies](BUILD.md#runtime-dependencies-consumer-image) · [Publishing](BUILD.md#publish)

---

*Every movie night depends on a lot of work nobody should have to think about.*

[Behind the lighthouse](https://github.com/mariner-hq#behind-the-lighthouse)
