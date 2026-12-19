<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/logo.svg">
    <img src=".github/logo-light.svg" width="96" alt="Port Light, the Mariner lighthouse">
  </picture>
</p>
<h1 align="center">FFmpeg for Mariner</h1>

When a film plays on one screen but won’t open on another, these are the tools Mariner reaches for. `ffprobe` reads the tracks. `ffmpeg` converts what the player needs, from audio to burnt-in subtitles.

**Installing Mariner?** The [Docker image](https://github.com/mariner-hq/mariner-docs/blob/main/docs/guide/docker.md) includes both tools. For the [standalone server](https://github.com/mariner-hq/mariner-docs/blob/main/docs/guide/binary.md), install FFmpeg on the host instead.

## For maintainers

We build from a checksum-pinned source archive for `linux/amd64` and `linux/arm64`. The binaries use Debian shared libraries so the video drivers can load at runtime. The server image copies the binaries and installs the matching libraries.

[Build and test locally](BUILD.md#local-build) · [Codec support](BUILD.md#feature-set) · [Runtime libraries](BUILD.md#runtime-dependencies-consumer-image) · [Publish](BUILD.md#publish)
