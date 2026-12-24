# Original upstream 1.2.0 release (Chroma)

Assets from https://github.com/skopevoj/spoti.pw/releases/tag/v1.2.0, for Spotify 9.2.4 only.
The SHA-256 matches GitHub's release asset digest:

- Kit: `b40cc2d6f1c08e2e8e74e65c714f29960c9fe5630f890c47ba4cb477d28932fe` (118,084,424 bytes)

The kit is larger than the 100 MB GitHub allows for one file, so it is not committed.
`scripts/fetch-official-kit.sh` (or `make kit`) downloads it from the release into this folder once
and refuses anything with another checksum. To build offline, put the file here yourself.
Upstream published no DEB for this release.

The kit is the input to `make release-optimized` and `make release-official`. Our performance
add-on is built separately and does not modify it. The 0.51.0 and 0.50.0 assets in the neighboring
directories are kept for provenance; the current scripts and add-on do not build them.
