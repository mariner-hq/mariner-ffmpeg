# mariner-ffmpeg

Static FFmpeg artifact for the [Mariner](https://github.com/mariner-hq/mariner)
distribution pipeline.

Builds `ffmpeg` + `ffprobe` from upstream source (ffmpeg.org tarball,
sha256-pinned) with the codec/hwaccel set Mariner needs — `libx264` (HLS
ladder), NVENC (`h264_nvenc`/`hevc_nvenc`), VAAPI (`h264_vaapi`, Intel/AMD iGPU), AV1 decode (`dav1d`), broad
decode (h264/hevc/vp9/mpeg2…) — and publishes them as a scratch image on
GHCR: `ghcr.io/mariner-hq/mariner-ffmpeg:<version>`.

Mariner's root `Dockerfile` pulls the binaries out of this image via a
`COPY --from` pass-through stage, so the ffmpeg compile never runs during
app publishes. The same artifact later feeds the single-binary tarball
(MAR-040).

## Publish

Run the **Publish FFmpeg Artifact** workflow manually
(`Actions → Publish FFmpeg Artifact → Run workflow`). The workflow just
builds the `Dockerfile` and pushes `ghcr.io/mariner-hq/mariner-ffmpeg:<version>`.
This runs rarely — per ffmpeg version, or whenever the version/sha256 pins
in the `Dockerfile` are bumped. There are no build args: every pin (ffmpeg
version + sha, dav1d, nv-codec-headers, libva) is a hardcoded `ENV` value in
the Dockerfile, so changing any of them is a code change, never a build input.

## Local build

```sh
docker build -t ghcr.io/mariner-hq/mariner-ffmpeg:9.0.1 .
```
No build args — every version/sha256 pin is an `ENV` in the `Dockerfile`.
Change a pin by editing the Dockerfile; the build then fails loudly if a
tarball doesn't match its pinned digest.

## Why source-built?

Debian's ffmpeg package drags in ~430MB of codec libraries; third-party
static builds (johnvansickle, BtbN) either lack NVENC or hand the supply
chain to someone else. Building from the pinned upstream tarball keeps the
binary fully origin-trusted with exactly the feature set we need.

Known gaps (follow-ups, not blockers): cuda hwaccel decode — needs the CUDA
SDK at build time (NVENC *encode* works via nv-codec-headers); vdpau is
not linked. VAAPI is now bundled via source-built libva (static, because
Debian trixie ships no static libva).
