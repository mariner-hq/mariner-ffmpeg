# Contributing to Mariner FFmpeg

Use this repository for changes to the FFmpeg image, codec support and driver requirements. For playback decisions or server settings, use [Mariner Server](https://github.com/mariner-hq/mariner/issues/new/choose).

## Report a build or hardware issue

Include the image tag or digest, CPU architecture, GPU model, driver version and the failing operation. Share a short, redacted log and a synthetic example when possible.

## Change the build

1. Branch from `main`. Review the [codec list and driver floor](BUILD.md#feature-set).
2. Pin upstream versions and checksums in the Dockerfile. Explain the source, licensing and driver impact of new dependencies.
3. Follow the [local build and smoke test](BUILD.md#local-build) for your architecture. Update `scripts/smoke.sh` when the expected codec or filter list changes.
4. Check [runtime dependencies](BUILD.md#runtime-dependencies-consumer-image) against the server image. Document any change to the host requirements or minimum driver.

In the pull request, state which architectures you tested and whether you ran an actual hardware encode. A passing software smoke test does not verify drivers. Leave publishing to maintainers.

[Community guidelines](https://github.com/mariner-hq/.github/blob/main/CODE_OF_CONDUCT.md) · [Support](https://github.com/mariner-hq/.github/blob/main/SUPPORT.md) · [Security](https://github.com/mariner-hq/.github/blob/main/SECURITY.md)
