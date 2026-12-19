#!/usr/bin/env bash
# Smoke-test the built artifact image before it is pushed.
#
# This runs without a GPU, so it proves what a hosted runner can prove:
#   * ffmpeg/ffprobe start and every shared library resolves;
#   * every encoder / decoder / filter / hwaccel Mariner expects is compiled
#     in for this build's contract;
#   * the software paths (x264/x265/libaom) and the libass burn-in path
#     actually execute, and a font is visible to fontconfig.
#
# It deliberately does NOT test hardware init/encode: there is no GPU on the
# runner. Those stay on a GPU host (a real `testsrc -> null` encode per
# encoder, as described in mariner-server's docs/deployment.md).
set -euo pipefail

IMAGE="${1:?usage: scripts/smoke.sh <image>}"
EXPECTED_FFMPEG_VERSION="${EXPECTED_FFMPEG_VERSION:-9.0.1}"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
ok()   { printf 'ok: %s\n' "$*"; }
in_image() { docker run --rm --entrypoint bash "$IMAGE" -lc "$1"; }
ARCH="$(docker image inspect --format '{{.Architecture}}' "$IMAGE")"
echo "image architecture: $ARCH"

# ── 1. binaries load (a missing runtime lib fails here, before the lists) ────
in_image 'ffmpeg -version >/dev/null && ffprobe -version >/dev/null' \
    || fail "ffmpeg/ffprobe do not start (missing runtime library?)"
for bin in ffmpeg ffprobe; do
    if in_image "ldd /usr/local/bin/$bin | grep -q 'not found'"; then
        in_image "ldd /usr/local/bin/$bin"
        fail "$bin has unresolved shared libraries"
    fi
done
ok "binaries start, runtime libraries resolve"

in_image 'ffmpeg -version | head -n1' | grep -q "version $EXPECTED_FFMPEG_VERSION" \
    || fail "unexpected ffmpeg version (want $EXPECTED_FFMPEG_VERSION)"
ok "ffmpeg version $EXPECTED_FFMPEG_VERSION"

in_image 'ffmpeg -hide_banner -buildconf' | sed 's/^/    /'

# ── 2. compiled-in surface ──────────────────────────────────────────────────
# `ffmpeg -encoders` prints " V....D <name>  <description>"; match the exact
# token so a prefix (e.g. `av1_nvenc` vs `av1_qsv`) can't false-positive.
check_list() {
    local label="$1" cmd="$2"
    shift 2
    local out
    out="$(in_image "$cmd")"
    for token in "$@"; do
        grep -q " $token " <<<"$out" \
            || { printf '%s\n' "$out" | head -n 40 >&2; fail "$label: missing '$token'"; }
    done
    ok "$label: $*"
}

encoders=(libx264 libx265 libaom-av1
    h264_nvenc hevc_nvenc av1_nvenc
    h264_vaapi hevc_vaapi av1_vaapi
    h264_v4l2m2m)
decoders=(h264_cuvid hevc_cuvid av1_cuvid vp9_cuvid)
hwaccels_expected=(cuda vaapi)
if [ "$ARCH" = "amd64" ]; then
    encoders+=(h264_qsv hevc_qsv)
    decoders+=(h264_qsv hevc_qsv av1_qsv)
    hwaccels_expected+=(qsv)
fi

check_list "encoders" 'ffmpeg -hide_banner -encoders' "${encoders[@]}"
check_list "decoders" 'ffmpeg -hide_banner -decoders' "${decoders[@]}"

check_list "filters" 'ffmpeg -hide_banner -filters' ass subtitles zscale tonemap

# `-hwaccels` prints one bare name per line (no surrounding columns).
hwaccels="$(in_image 'ffmpeg -hide_banner -hwaccels')"
for token in "${hwaccels_expected[@]}"; do
    grep -qx "$token" <<<"$hwaccels" || {
        printf '%s\n' "$hwaccels" >&2
        fail "hwaccels: missing '$token'"
    }
done
ok "hwaccels: ${hwaccels_expected[*]}"

# ── 3. software encode paths (no GPU needed) ────────────────────────────────
in_image 'ffmpeg -v error -f lavfi -i testsrc=d=0.2:s=320x180:r=30 \
    -c:v libx264 -pix_fmt yuv420p -f null -' || fail "libx264 encode"
ok "libx264 encode"

in_image 'ffmpeg -v error -f lavfi -i testsrc=d=0.2:s=320x180:r=30 \
    -c:v libx265 -pix_fmt yuv420p -f null -' || fail "libx265 encode"
ok "libx265 encode"

# Exactly the shape Mariner's AV1 GPU-ladder gate uses: a 10-bit clip from
# libaom-av1. Without libaom this probe silently fails and AV1 sources never
# reach the GPU ladder.
in_image 'ffmpeg -v error -f lavfi -i testsrc=d=0.2:s=320x180:r=30 \
    -c:v libaom-av1 -cpu-used 8 -b:v 200k -pix_fmt yuv420p10le -f null -' \
    || fail "libaom-av1 10-bit encode"
ok "libaom-av1 10-bit encode"

# HDR -> SDR tone-map chain: generate a tiny 10-bit BT.2020/PQ clip and run
# it through the same zscale + tonemap shape Mariner uses. This proves both
# libzimg linkage and the filter graph execute together.
in_image 'ffmpeg -v error -f lavfi -i testsrc=d=0.2:s=320x180:r=30 \
    -vf "format=yuv420p10le,setparams=color_primaries=bt2020:color_trc=smpte2084:colorspace=bt2020nc:range=tv,zscale=t=linear:npl=100,format=gbrpf32le,zscale=p=bt709,tonemap=tonemap=hable:desat=0,zscale=t=bt709:m=bt709:r=tv:dither=error_diffusion,format=yuv420p" \
    -frames:v 5 -f null -' || fail "HDR zscale/tonemap chain"
ok "HDR zscale/tonemap chain"

# ── 4. libass burn-in (the `subtitles` filter + a real font) ────────────────
in_image 'fc-match -f "%{file}\n" sans | grep -qi dejavu' \
    || fail "fontconfig cannot find a font (fonts-dejavu-core missing)"
ok "fontconfig resolves a font"

in_image 'printf "1\n00:00:00,000 --> 00:00:00,800\nMariner smoke\n" > /tmp/burn.srt
    ffmpeg -v error -f lavfi -i testsrc=d=1:s=320x180:r=30 \
    -vf "subtitles=filename=/tmp/burn.srt" -frames:v 5 -f null -' \
    || fail "subtitles (libass) burn-in"
ok "subtitles (libass) burn-in"

printf '\nAll artifact smoke tests passed for %s\n' "$IMAGE"
