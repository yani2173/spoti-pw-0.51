# Original upstream 1.3.0 release (Chroma)

The official kit of Chroma 1.3.0 (stable, 2026-12-17) for Spotify 9.2.8 only, as chroma.pw/patch serves it:
https://chroma.pw/api/patcher/v1.3.0. Upstream has not published this release on GitHub.

- Kit: `d79893ad48f82318141a09ca8e24c719e3468fbed5ffaf9c05ae917577e8c921` (17,304,025 bytes)

The SHA-256 matches the ETag the site sends with the file. It is pinned from that download; there is no
second published source to compare it with. For 1.2.0 the site's kit and the GitHub one were compared: the
files are identical, except that the site's leaves out the separate files for choosing a different main icon,
which this builder does not use. That is why this kit is 17 MB and the earlier one 118 MB.

The kit is not committed, because upstream's licence does not allow redistributing it.
`scripts/fetch-official-kit.sh` (or `make kit`) downloads it into this folder once and refuses anything with
another checksum. If upstream ever repacks the file, the download is refused until the new one has been
checked and pinned. To build offline, put the file here yourself as `spoti.pw-1.3.0-kit.zip`.

The kit is the input to `make release-optimized` and `make release-official`. Our performance
add-on is built separately and does not modify it. The assets and checksums of earlier releases in the
neighboring directories are kept for provenance; the current scripts and add-on do not build them.
