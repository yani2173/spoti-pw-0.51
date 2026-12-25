<p align="center">
  <img src="docs/icon.png" width="96" alt="">
</p>

<h1 align="center">Chroma</h1>

<p align="center">Spotify, in glass.</p>

<p align="center">
  <a href="https://chroma.pw/patch"><img src="https://img.shields.io/badge/Chroma-1.3.0-2F5BFF?style=for-the-badge" alt="Chroma 1.3.0"></a>
  <img src="https://img.shields.io/badge/iOS-000000?style=for-the-badge&logo=ios&logoColor=white" alt="iOS">
  <img src="https://img.shields.io/badge/Spotify-9.2.8-1ED760?style=for-the-badge&logo=spotify&logoColor=white" alt="Spotify 9.2.8">
  <img src="https://img.shields.io/badge/License-PolyForm_Strict_1.0.0-blue?style=for-the-badge" alt="PolyForm Strict 1.0.0">
</p>

<p align="center">
  <a href="https://chroma.pw">chroma.pw</a> ·
  <a href="#build-it">Build it</a> ·
  <a href="docs/tweaks.md">Hack on it</a> ·
  <a href="https://discord.gg/9e4GR8TKMj">Discord</a>
</p>

<p align="center">
  <img src="docs/media/player.webp" width="24%" alt="The player">
  <img src="docs/media/lyrics.webp" width="24%" alt="Lyrics word by word">
  <img src="docs/media/covers.webp" width="24%" alt="An album page with its animated cover">
  <img src="docs/media/tab-bar-shader.webp" width="24%" alt="A shader around the tab bar">
</p>

This fork packages the original Chroma (spoti.pw) 1.3.0 release with an independent performance add-on
by Yani, injected into your own decrypted Spotify IPA and signed with your own certificate.

The official **1.3.0** kit supports **Spotify 9.2.8** only. Use a clean decrypted IPA of that version;
older and newer ones, such as 9.2.4 or 9.2.10, have different classes and are rejected by the builder.
Chroma unlocks nothing Spotify charges for: your account keeps exactly what its plan gives it.

| | |
|---|---|
| The redesign | **iOS 26+** |
| Spotify's own look, with Chroma's extras | iOS 16.1+ |

## What this fork adds

All of it is in **Chroma Settings**, in sections of its own:

- **Performance → Light mode** keeps moving backgrounds and shaders still, shows the song's still
  artwork instead of animated player covers and shortens transitions. Off by default, applies at once and is
  remembered. Music controls and synchronized lyrics stay available.
- **Performance → Automatic Light mode** uses it during Low Power Mode or serious heat, and gives the
  effects back once power saving ends and the phone has cooled. Off by default; the **Status** row
  shows the current mode and reason.
- **Lyrics → Word effects** (on by default) themes matching words while they are sung: fire, ice, water,
  love, shine, electric, night, sky, money, bloom, blood, party, toxic, purple and drip words get a soft
  tint, a matching glow, a gentle lift and a few small particles drawn for the mod. The vocabulary
  includes hip-hop words chosen around A$AP Rocky's catalogue. Light mode turns them off; Reduce
  Motion keeps only the colors.
- Without any switch, lyrics and decorative rendering stop while the app is inactive, and backgrounds,
  covers and the player's visualizer pause while a list scrolls or the player opens. The shader around
  the tab bar keeps moving then.
- **Modified by Yani** at the bottom of the page opens https://yaniminchev.eu.

Light mode does not reach every Chroma effect. The shader behind the full-screen lyrics, the CD, the
ambient background and covers on Home and in Search have their own switches in Chroma, and so do most of
the song-change animations 1.3.0 added (**Better animations**, **Animated song changes**); Light mode only
takes the player's animated cover out of them. Chroma's own **Light theme** is something else: it changes
colours, not workload.

## What's in Chroma

### Lyrics, word by word

Each word lights up as it's sung, and the lines around it blur. Tap a line to jump there.

- Translations under each line, and romanised or furigana lines
- Pick the song's lyrics source and adjust its timing by holding the lyrics button
- Right-to-left scripts the right way round
- Lyrics on the lock screen, in a style you pick

<p align="center">
  <img src="docs/media/translation.webp" width="30%" alt="Lyrics translated line by line">
  <img src="docs/media/lock-screen.webp" width="30%" alt="Picking a lock screen lyrics style">
</p>

### Covers that move

Animated covers play in the player, on album pages, in lists, on Home and in Search.

- Hold a cover to pick what shows there: an animated cover from another edition, or your own picture
  or clip
- Songs change in one smooth move in the player and the mini player, and the title follows your finger
  as you swipe the cover
- Your own logos in place of album and artist names, with an editor
- A CD that slides out of its case

<p align="center">
  <img src="docs/media/cd.webp" width="30%" alt="A CD sliding out of the album cover">
</p>

### Shaders

Moving pictures behind the player and around the tab bar, from built-in ones or ones shared on
chroma.pw.

<p align="center">
  <img src="docs/media/shaders.webp" width="30%" alt="Picking a shader behind the player">
</p>

### The tab bar

The Music app style tab bar and mini player. Pick the tabs, their order and the mini player's
controls, and the player opens out of the mini player.

<p align="center">
  <img src="docs/media/tab-bar.webp" width="30%" alt="The tab bar page">
  <img src="docs/media/glass.webp" width="30%" alt="Liquid Glass options">
</p>

### Sound

EQ, bass boost, balance for each output, headphone corrections and presets, plus speed, pitch and
reverb.

<p align="center">
  <img src="docs/media/sound.webp" width="30%" alt="Audio effects">
</p>

### And more

- A light theme, blue Liked Songs, search inside playlists and playlist games
- With Plus: Looks for artist and album pages, music recognition, Stage, word timing and rhyme colours
- Open in Chroma, a Safari extension that hands Spotify links to the app instead of the web player; turn it
  on in Safari's extension settings, and keep the app's extensions when signing
- Podcasts in the redesign, with show and episode pages and an episode player
- A landscape player
- A Live Activity with the controls, the queue or a sleep timer
- App icons, an app-wide font, an accent colour and true black
- Chroma in ten languages

## Build it

No IPA is distributed. Bring a decrypted **Spotify 9.2.8** IPA; you get an unsigned IPA to sign with
SideStore, Feather or any certificate signer. [chroma.pw/patch](https://chroma.pw/patch) and the
upstream workflow build the original release without this fork's add-on.

### Build with GitHub Actions

Enable Actions in your fork and run **Build IPA from your own Spotify IPA**. It takes a direct link to
your decrypted `.ipa` and hands the built IPA back as a workflow artifact. No Mac needed; the link is
masked in the log and the result stays in your fork. Download **spoti.ipa** from the run's Artifacts,
unzip it, then sign and install the enclosed IPA. The workflow offers two modes:

- **optimized-1.3.0** (default): the original 1.3.0 plus the add-on.
- **official-1.3.0**: the unmodified official release, for comparison.

Both verify the kit's pinned SHA-256 and compare the final dylibs' Mach-O code and data sections with
that kit after signing. The builder rejects encrypted main executables and IPAs that already carry the
mod, and verifies that the app loads every required dylib. Alternate app icons are included when the
IPA's own artwork unlocks them, as in the official patcher; picking a different main icon at build
time is only in the official patcher.

### Build on a Mac

Install Xcode, Python 3.11+, `ldid` and the pinned packaging tool:

    brew install ldid
    python3 -m pip install "git+https://github.com/asdfzxcvbn/pyzule-rw.git@740d3716dcd98c20c000f12cdb88f1f0b2a533a4"

Put a clean Spotify 9.2.8 IPA in `ipa/`, then run `make release`, or name the file:

    make release-optimized IPA="/path/to/decrypted Spotify 9.2.8.ipa"
    make release-official IPA="/path/to/decrypted Spotify 9.2.8.ipa"   # needs no Xcode

`make build` and `make release` both package **optimized 1.3.0**, as `out/spoti.pw-1.3.0-optimized.ipa`.
Theos is not required. The first build downloads the official kit (17 MB) from chroma.pw into
`vendor/releases/1.3.0/`; `make kit` does only that. Upstream published 1.3.0 only on its site, not on
GitHub, and does not allow passing the kit on, so this repository pins its checksum instead.

For optional USB installation, `make install` builds the optimized IPA and signs it using
`.signing.env`; copy `.signing.env.example` and fill in your certificate details. This also needs
`zsign` and `ideviceinstaller`. FlareStore users can instead sign the workflow's IPA on their phone
with the same working Bundle ID.

Run `make test` for packaging regression tests. CI also tests the actual add-on with UIKit stand-ins,
compiles its arm64 iOS dylib, and packages both modes with the official kit.

### Signing

Sign with a bundle id matching your certificate's App ID. If it doesn't match, the app still works
but tapping the player on the lock screen won't open it, and it tells you on first launch which id
to use. In Feather, copy the App ID into **Identifier** and leave **PPQ protection** off; AltStore,
SideStore and Sideloadly get this right on their own.

Whether the signed app replaces an existing installation depends on the Bundle ID used by your signer.

## How it is made

The 1.3.0 core is compiled upstream code; its source is not public and is not part of this repository.
The editable code here is the add-on under `performance/`, described in
[performance/README.md](performance/README.md) with the evidence from the real binary, and the
packaging under `scripts/`. The checksum of 1.2.0 and the kits of 0.51.0 and
0.50.0 stay under `vendor/releases/` for provenance, and historical upstream tags are unchanged.

These are lifecycle and rendering-workload optimizations. Frame pacing, memory and battery use still
need testing on an iPhone; no measured improvement is claimed.

## Contributing

Pull requests are welcome. The pull request's description has a box for agreeing to the
[Contributor License Agreement](CLA.md), which gives the project's owner the rights to the
contribution; it is ticked once, before the first pull request is merged.

## Star history

<a href="https://star-history.com/#skopevoj/spoti.pw&Date">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=skopevoj/spoti.pw&type=Date&theme=dark">
    <img src="https://api.star-history.com/svg?repos=skopevoj/spoti.pw&type=Date" alt="Star history chart">
  </picture>
</a>

## Credits

[Chroma, formerly spoti.pw](https://github.com/skopevoj/spoti.pw), by skopevoj supplies the
original release; support its author [on Ko-fi](https://ko-fi.com/darkksh) and find help on its
[Discord](https://discord.gg/9e4GR8TKMj). [cyan](https://github.com/asdfzxcvbn/pyzule-rw) injects the binaries, and
Xcode builds our add-on. Chroma's headphone corrections come from [AutoEq](https://github.com/jaakkopasanen/AutoEq).

## License

Source available under the [PolyForm Strict License 1.0.0](LICENSE): you can read the code and use
the mod yourself, but not change it, reuse it in other projects or redistribute it. Releases up to
v0.21.1 were published under GPL-3.0 and stay under it. Files in `vendor/` and `.agents/` keep their
own licences.

Not affiliated with Spotify.
