<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/logo.svg">
    <img src=".github/logo-light.svg" width="96" alt="Port Light, the Mariner lighthouse">
  </picture>
</p>
<h1 align="center">Mariner FFmpeg</h1>

<p align="center"><strong>Your media. Your server. Your rules, forever.</strong></p>
<p align="center"><a href="https://github.com/mariner-hq">Mariner</a> · <a href="https://github.com/mariner-hq/mariner-docs">Documentation</a> · <a href="https://github.com/mariner-hq/mariner/releases">Releases</a> · <a href="https://github.com/mariner-hq/mariner-docs/blob/main/docs/roadmap.md">Roadmap</a></p>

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

[Contribute](CONTRIBUTING.md) · [Build instructions](BUILD.md#local-build) · [Codec support](BUILD.md#feature-set) · [Runtime dependencies](BUILD.md#runtime-dependencies-consumer-image) · [Publishing](BUILD.md#publish)

---

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/logo.svg">
    <img src=".github/logo-light.svg" width="40" alt="">
  </picture>
</p>
<p align="center"><strong>Built by one Mariner, for the rest of us.</strong></p>
<p align="center"><a href="https://github.com/mariner-hq#behind-the-lighthouse">Behind the Lighthouse</a> · <a href="https://github.com/mariner-hq/.github/blob/main/CONTRIBUTING.md">Contribute</a> · <a href="https://github.com/sponsors/mariner-hq">Support Mariner</a> · <a href="https://github.com/mariner-hq/.github/blob/main/SECURITY.md">Security</a></p>
