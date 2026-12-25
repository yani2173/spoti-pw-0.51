# Performance add-on for the actual 1.3.0 release (Chroma)

The build uses the original official kit, verified by its pinned SHA-256:
`d79893ad48f82318141a09ca8e24c719e3468fbed5ffaf9c05ae917577e8c921`.
`SGPerformance130.dylib` is injected alongside it. After signing, the builder compares every
Mach-O code/data section of `spotifyglass.dylib` with the original kit and fails on a difference.
The kit supports Spotify 9.2.8 only. Upstream publishes the kit but not the source of this release,
so everything below was read from the compiled 1.3.0 core. The kit is published only on
chroma.pw and is not ours to pass on: `scripts/fetch-official-kit.sh` downloads it once and checks it instead
of the repository carrying it.

## What changed from the 1.2.0 add-on

Every hooked class was compared between the two cores. The other signatures and behavior are the same;
these differ:

- Line timing is a new rule. Spans grew from two to five fields, a line now comes in and leaves at times of
  its own, and `timeSpans` rewrites them in place when the lyrics look changes. See **Indexed lyric timing**.
- `SGRKaraokeSweep.showTime:` became `showTime:out:`, and a line that ends on screen sends its words `sink`
  instead of `settle`. Both now stop a themed word's particles.
- The core has a song change of its own, **Better animations**, on by default. The add-on's shorter video
  handoff would have hidden it, so it now applies only in Light mode or with that setting off. See
  **Song handoffs in normal mode**.
- The whitespace and lock-screen progress repairs are still needed: both paths are unchanged in the
  new core. Their addresses and fingerprints were pinned again.
- The kit has a second app extension, `SpotifyGlassLinks.appex` (Open in Chroma for Safari). The builder
  injects it, fills in the host's identity and compares its code after signing.

Light mode does not cover every Chroma effect: the shader behind the full-screen lyrics, the CD, the
ambient background, covers on Home and in Search, and the song-change animations of titles, colors and
the mini player keep their own upstream settings. Chroma's **Light theme** is unrelated to it.

## Preserved lifecycle fixes

The add-on wraps `SGRKaraokeView`'s zero-argument `frameTick` display links with weak view targets.
A view-owned sentinel holds links weakly and invalidates them on the main thread when the view
is released, including paused links which would never get another cleanup tick. Inactive apps
suspend managed links immediately; background launches and late-created links are also covered.
Owner pause requests are preserved. State sweeps skip unchanged setters, handle nested
notifications, and discard older off-main notifications queued before newer main-thread events.

## Player transitions

The add-on also wraps the verified `SGRWarpTicker` and `SGVisualizerTicker` `tick:` callbacks.
These tickers already have weak layer/view owners; their original strong link-target ownership
is retained, and `invalidate` releases the proxy's ticker even if the link itself stays alive.
The original link, timestamps, and callback arguments are forwarded unchanged.

The mod's existing `spotifyglass.playerTransition` and `spotifyglass.playerTransitionEnded`
notifications suspend lyrics, moving-background and visualizer links until the player's transition
coordinator completes, including cancelled swipes. Visualizer input processing and animated player
covers also stop during that interval, in normal mode as well as Light mode. This avoids their per-frame work competing
with the player's animation. Links created or resumed by their owners mid-transition stay paused.
An end event cannot resume an inactive app or a link paused by its owner. Normal frame rates are
unchanged; there is no app-wide FPS cap or feature/access change.

The suspension follows completion rather than the nominal animation duration: an interactive
drag can outlast that duration. A ten-second generation-checked recovery protects against a missing
end event, and app deactivation clears an interrupted transition. Other display-link targets pass
through Apple's original implementation. Runtime signature guards skip unsupported GPU tickers.

## Verified ABI in the original 1.3.0 binary

- `SGRKaraokeView.startLink`: `0x3e207c`; `0x3e2100` passes self as factory target with the callback
  selector `frameTick` (loaded at `0x3e20f8`), and the link is stored in `_link`. `frameTick`
  (`0x3ea3b0`, `v16@0:8`) calls `tick` and then draws the lyrics shader.
- `SGRWarpLayer.updateLink`: `0x345ed8`; it creates a transient `SGRWarpTicker`, gives it a weak
  layer, then `0x345f38` passes it as target. The link is its only persistent strong owner.
- `SGVisualizerView.updateLink`: `0xa0ef70`; `0xa0f190`–`0xa0f1a0` passes its `_ticker` as target.
- `SGRWarpTicker.tick:` (`0x344878`) and `SGVisualizerTicker.tick:` (`0xa0da48`) have signature
  `v24@0:8@16`. Their owner properties have the `W` (weak) attribute in the binary's metadata.
- Both transition notification strings exist in the original release.

## Light mode

The optimized build adds **Chroma Settings → Performance → Light mode** to the original root settings
page. It uses the existing `SGModRow`/`SGModSection` model and the root's `SGModPage.adopt:` path,
so both initial creation and dynamic rebuilds include exactly one switch. Existing sections remain
in place. Other settings pages are unchanged, and unsupported settings signatures skip installation.

The key is `spotifyglass.performance.lightMode`, default off, in the app's standard defaults.
Its native row writes the preference and invokes the changed callback; the add-on applies it
immediately. The saved value is read at installation. Default changes also refresh it, including
reset/import, and the key uses the prefix already covered by the mod's settings backup/reset.

While on, the mode suspends moving-background display links and uses the visualizer's original
stop path to shut down its processing and input work. Remaining verified GPU links stay paused.
Lyrics continue with their original timing and frame-rate settings. Owner pause requests and
transition/inactive suspension still win when it is turned off. Background colors and artwork
continue updating their static content, with the decorative transitions reduced as described below.

Animated player covers use a separate weak view registry. `SGRPlayerAnimatedView.setPlaying:` at
`0x540510` has signature `v20@0:8B16` and updates its clips. `_playing` is a one-byte BOOL at offset
40 in this release. `showClip:ahead:` (`0x53f50c`, `v28@0:8@16B24`) reads that flag at `0x53f61c` before setting the new
clip's playback, so the add-on clamps it before a new clip is shown. `didMoveToWindow` (`0x53e080`)
also registers views. Requested playback is kept separately and restored when allowed; owner-paused
covers stay paused and inactive apps cannot restart them. The class/ivar/method signatures are checked before hooking. The verified one-byte playing
flag is read using its runtime ivar offset, avoiding KVC lookup and NSNumber boxing during policy sweeps. Nothing in the audio playback engine is changed.

The settings ABI evidence is `SGModPage.adopt:` (`0x5dd260`, `v24@0:8@16`), invoked after the
title is set by `initWithTitle:intro:sections:footer:` (`0x5dcf7c`). `initWithTitle:build:` and
`rebuild` use the same adoption path. The root page is an `SGRootPage`, a subclass that does not
override `adopt:`; its title is translated, so the class identifies it. Row and section accessor signatures were verified in the same binary.
No source from the older release is linked into the add-on.

## Automatic Light mode

The Performance section also offers **Automatic Light mode**, default off, stored separately under
`spotifyglass.performance.automaticLightMode`. The effective mode is the manual request OR an
enabled automatic request while Low Power Mode is on or the thermal reduction is latched.
Automatic activation never rewrites the manual preference. Disabling automatic mode leaves manual
Light mode intact; resetting/importing the settings updates both preferences live.

The policy reads public `NSProcessInfo.lowPowerModeEnabled` and `thermalState` values. Serious or
Critical pressure latches the thermal reduction; it stays latched through Fair and clears at Nominal.
Starting at Fair does not trigger a new reduction. This avoids cycling effects repeatedly during
cooling. Ending one trigger cannot override another trigger, an owner pause, an inactive app or a
manual request. GPU/cover behavior and the unchanged lyrics path use the same effective mode as before.

Power, thermal and relevant preference notifications refresh conditions on the main thread. Queued
notifications read current conditions rather than capturing stale values. Foreground activation also
refreshes conditions before visual work resumes, covering changes missed during suspension. Unrelated
defaults notifications skip policy updates. There is no per-frame or background polling timer.
The native settings page displays a **Status** value from cached state while it is open: Normal,
Light · Manual, Light · Low Power, Light · Heat, or Light · Cooling.

## Packaging and validation

IPA preparation checks the main executable's encryption commands in every arm64 slice, including
universal files. Final verification requires the original dylibs and the add-on to be loaded, with
the add-on after the original core. A copied but unloaded add-on fails verification. Existing
0.50.0, 0.51.0, 1.2.0 and 1.3.0 performance injections are rejected; these checks do not decrypt an IPA.

The macOS tests compile the actual implementation against UIKit stand-ins and cover weak view
ownership, paused-link cleanup, off-main release, inactive/background launches, nested and queued
notifications, owner pauses, transition suspension, late GPU links, callback forwarding, GPU ticker
ownership, invalidation, unsupported signatures, and preserved frame rates. CI compiles the arm64
iOS dylib. Light mode tests cover native settings integration, rebuild deduplication, defaults,
startup restoration, live switching, paused/new GPU links, lyrics, animated cover requests,
new clips, inactive restoration, reset, weak view ownership and unsupported settings/cover ABIs.
The lighter-rendering tests also exercise original visualizer stop/resume requests, input processing,
late views, startup, reentrant policy changes, access checks, retained static frames, generation-checked
clip readiness and scoped decorative transitions. Policy integration tests cover manual and automatic
activation/recovery, including heat hysteresis.
Automatic-mode checks cover opt-in defaults, live and saved startup behavior, Low Power Mode,
Serious/Critical pressure, cooling hysteresis, Fair startup, overlapping triggers, manual priority,
status changes, owner pauses, missed foreground conditions, off-main/stale notifications and reset.
Real-kit packaging is tested with synthetic executables. Actual Spotify frame pacing,
memory and battery use still require testing on an iPhone; no measured device speedup is claimed.

## Guarded 1.3.0 lyrics repairs

`SGLyricsRepair.m` repairs two paths verified in the compiled official core. Its installer
requires arm64 Mach-O UUID `16688E95-877B-3642-B58F-E15EA4657260`, the expected segment layout,
instruction fingerprints, original selector references, and compatible public method signatures.
An unsupported image is left alone. This is independent of Light mode and Plus access.

- The lyrics parser (`0x81f12c`) picks JSON or protobuf by the first byte, read at `0x81f178`, and so
  misclassifies whitespace-prefixed JSON as protobuf. Only that single-byte read receives a pointer
  after JSON whitespace when followed by `{`. Full data reads and protobuf input retain their
  original pointer and length.
- The lock-screen lyrics restore branch publishes its cached metadata at `0x7cad98` without
  updating progress. It now uses the original elapsed-time helper at `0x7cb030`, which accounts
  for the player's clock, seeks and playback rate. The matching cached timestamp is read under
  the original lock. A changed snapshot, invalid clock or unsupported caller passes through;
  all metadata fields except elapsed time are retained. This does not seek the audio player.

The parser's own checks replaced the repair of malformed `lines` and `startTimeMs` values that the
0.51.0 add-on carried: the core tests for arrays, dictionaries, strings and numbers before using them.

The add-on adds unique forwarding selectors and rebinds two aligned pointers in the original
image's writable `__DATA.__objc_selrefs`: `bytes` at `0x11391f8` and `setNowPlayingInfo:` at `0x1143fc8`.
The forwarding functions check return addresses `0x81f178` and `0x7cad9c` respectively.
Existing Foundation/MediaPlayer implementations are not replaced. Other callers, including
Spotify and the core's ordinary lyric updates, retain their original behavior. No executable
instructions or packaged core sections are changed. Original lock/cache/timestamp globals are
`0x11cbea8`, `0x11cbed0`, and `0x11cbef0`; the elapsed helper ABI is
`double (id metadata, double reportedAt, double now)` using `CFAbsoluteTimeGetCurrent()`.

The additional macOS tests use an image fixture from the actual kit, with simulated selector
relocation and a stand-in metadata center/player clock. They cover valid/whitespace/protobuf inputs, forwarding, version/instruction guards,
clock changes and immutable metadata. CI also builds the iOS code and verifies packaged core sections.
These are not end-to-end tests of the iOS core or lock-screen UI; check lyrics loading and disabling
lock-screen lyrics during playback on a device after installing the optimized build.


## Lighter rendering in Light mode

`SGLightRendering.m` takes the effective manual/automatic policy, app activity and transition state from
`SGPerformance.m` on the main thread. It keeps visualizer views weakly and retains each owner's
latest running request separately. It never overwrites the owner's preference or starts an
owner-stopped view when the policy changes. Repeated unchanged policy updates avoid new work.

The actual 1.3.0 `SGVisualizerView.setRunning:` (`0xa0ee7c`, `v20@0:8B16`) writes `_running`
only when changed and calls `updateLink` (`0xa0ef70`, `v16@0:8`). `running` is at `0xa16228`,
`B16@0:8`. The add-on clamps that runtime request while Light mode, app inactivity or a player transition applies,
including creation/window/input updates through `updateLink`. It forwards the original method,
so the original availability, window, power and heat checks still decide whether work can run.
The original stop path invalidates the display link and updates its input consumers instead of
only pausing the add-on's display link. `updateInputs` (`0xa11294`) stops the visualizer's analysis
consumer when no link is present and sends `setPlaying:NO` to its video input. That clip's setter (`0x9f2b00`) pauses its own AVPlayer. This affects
decorative visualizer inputs, not Spotify's audio playback or Sing's processing. Static renderer
content and the owner's latest request are retained; original processing is restored when allowed.

The following original decorative methods receive `animated:NO` in Light mode while retaining
all other arguments and updates:

- `SGRWarpLayer.setArtwork:animated:` (`0x344d28`, `v28@0:8@16B24`). Its `takePending`
  (`0x3455a0`, `v16@0:8`) also clamps the verified BOOL `_pendingAnimated`, so artwork conversion
  queued before activation cannot introduce a late fade. The original static draw path remains.
- `SGRPlayerAnimatedView.show:animated:` (`0x53eed8`, `v24@0:8B16B20`),
  `setColor:duration:` (`0x53f2c0`, `v32@0:8@16d24`, given 0), `dimFrom:animated:`
  (`0x53f414`, `v24@0:8f16B20`) and `setLyricsUp:animated:` (`0x54060c`, `v24@0:8B16B20`).
- `SGRPlayerVisualizerHost.show:animated:` (`0x530b00`, `v24@0:8B16B20`) and
  `setLyricsUp:animated:` (`0x530ee8`, `v24@0:8B16B20`).

For a ready animated cover, `fadeIn:generation:` (`0x53fee0`, `v32@0:8@16Q24`) checks the current
clip and `_generation` (verified unsigned 64-bit ivar) before starting its crossfade. In Light mode,
the add-on performs those same identity/generation checks, then calls the original `dropLeaving`
(`0x53f8ac`) before forwarding readiness. The core therefore displays the ready new clip without
moving or crossfading old video layers; its cleanup stops their players and removes their layers. Stale ready
callbacks retain their original no-op behavior, and artwork is kept until its replacement is ready.

Hooks require the verified method and relevant ivar types. Inherited methods are overridden only on
these classes; other UIKit animations and unrelated superclass instances remain unchanged. Off-main
callbacks pass through. No new polling, per-frame scans, frame-rate limits or global animation policy
are introduced. Existing lyrics repairs, Light mode opt-in defaults and original Plus checks remain.
The regression tests use stand-in renderers; actual memory, battery and frame pacing need measurement
on a phone, and no numerical device-performance gain is claimed.


## Indexed lyric timing in normal and Light mode

The actual 1.3.0 `SGRKaraokeView` calls `sungAt:into:focus:openBreak:` (`0x3ea320`,
`Q48@0:8d16^q24^q32^q40`) on display ticks. The original method hands the song's
spans to a helper (`0x3d458c`) that scans its lines to select up to six active ones. Long lyrics therefore
repeat work even when only a small number of rows are on screen. Other original methods already
skip unchanged blur/fill/layout values; these guards are preserved.

`SGLyricsTiming.m` uses `SGLyricsIndex.c` for songs with 32–16384 timing spans in order. An
upper-bound search finds the most recent line that has come in; a tree of the latest moment each earlier
line is lit finds the first six still-active rows without rescanning expired lyrics. Building is O(n) once per timing rebuild;
line selection is O(log n + k log n), k <= 6. Instrumental breaks retain their original ordered
scan and precedence. Exact boundaries, duplicate starts, overlapping lines and backward seeks preserve
the original results.
No timing or frame-rate request is changed, and queries perform no allocation after initialization.

A span is `{int64 start, end; double lead, in, out}`. The rule in the 1.3.0 helper is: a line is current
from `in`, a running maximum that can be earlier than its start; the latest current line stays lit until
`out`, which is infinite unless the look makes lines leave; an earlier one until its end or `out`, whichever
is first. A break opens 500 ms before its start (at once when it starts at 0) and lasts until its
line comes in. The index refuses spans whose `in` runs backward and breaks that name no line.

The hook requires verified method types and these non-fragile ivar encodings: `_lines` (`NSArray`),
`_spans` (`^{?=qqddd}`), `_breaks` (`^{?=qqq}`), and `_breakCount` (`Q`). `timeLines` (`0x3e2b10`,
`v16@0:8`) frees/rebuilds those buffers; the add-on invalidates its index before that method runs,
including equal-sized songs whose allocations reuse an address. `timeSpans` (`0x3e2e14`, `v16@0:8`)
rewrites the spans in place; `timeLines` calls it, and so does `lookChanged` (`0x3de82c`) without
`timeLines`, so it invalidates the index as well. It also checks pointer/count changes.
The index belongs to the view, retains no view or source array, and uses at most 256 KiB of auxiliary
storage. Short/unordered/unusually large data, failed allocation, non-finite time, unsupported ABI
and off-main queries use the original method. An unsupported/failed index is not rebuilt per frame.

The differential tests execute the **original arm64 method** from the checksum-pinned 1.3.0 kit
under Unicorn 2.1.4, replacing only its `NSArray.count` message. They compare the compiled C index
with thousands of original results for randomized overlaps, breaks, boundaries, large integers,
duplicate starts, early arrivals, leaving lines and backward seeks. Additional macOS runtime tests cover hook installation,
cache invalidation with buffer reuse, fallback paths and view lifetime. This tests timing selection,
not iOS rendering, device FPS or Spotify audio. Install the optional emulator locally with
`python3 -m pip install unicorn==2.1.4` to include these checks in `make test`; CI requires it.

Transition regressions additionally cover normal-mode analysis/video shutdown, clips created or
resumed mid-transition, owner pauses, inactive interruptions and recovery. The existing generation-
checked transition-end/timeout logic applies the same policy to covers and visualizer inputs.


## Normal-mode scrolling

Previously normal mode suspended decoration only for player transitions and app inactivity.
UIKit tracking (for example dragging the Queue list) could still compete with moving-background
rendering, animated player covers and visualizer analysis/video inputs behind the list.

The add-on now observes the main run loop's public `UITrackingRunLoopMode` entry/exit events.
On entry it pauses only the existing verified decorative renderers. The visualizer uses its original
stop path, including its input consumers. Lyrics timing, Spotify's own display links, audio, scroll
physics, selected Light mode and original frame-rate requests are unchanged. Other UIKit gestures
using this tracking mode also receive the temporary reduction; it is not specific to Queue.
No Spotify scroll delegates or private Queue selectors are replaced.

A single nonrepeating timer in the default run-loop mode restores requested rendering after 120 ms
without another tracking exit. Repeated passes postpone the same timer instead of starting/stopping
processing between input events. It cannot fire in tracking mode. A nesting counter also prevents a
nested default-mode loop from restoring effects while an outer tracking loop is active. There is no
polling or view-tree traversal. New renderers and owner requests during tracking obey the same policy.
Recovery preserves owner stops, transitions, app inactivity and manual/automatic Light mode.

The macOS integration tests run actual CoreFoundation tracking/default loops with UIKit stand-ins,
including repeated passes, nested loops, short gaps, new renderers and overlapping suspension causes.
They verify work suppression and recovery, not actual UIKit scrolling, device FPS or the cause of a
particular phone's lag. Test Queue drags and inertial flings on an iPhone with Light mode off; confirm
both smooth scrolling and restored effects afterward. These changes reduce competing decorative
work but do not establish whether Queue cell layout or image loading also contributes to stutter.


## Runtime and packaging review

Re-adopting settings that already contain Performance and attribution forwards the original array.
Switch callbacks skip redundant defaults writes when the native row already saved the same value;
policy refresh still runs, including on the main queue for off-main calls. Animated-cover state uses
its verified runtime BOOL offset rather than repeated KVC lookups. Existing lifecycle and ABI tests
cover these changes; there is no claimed measured FPS improvement from these small reductions.

Mach-O insertion and verification share bounded command/section parsing. The injector recognizes
existing loads at their encoded string offset, including weak, re-export and lazy loads, and refuses
truncated tables, out-of-file sections or occupied header padding before modifying a widget. IPA
preparation caches archive names and the main executable, rejects duplicate files and detects old
mod load commands even if their dylib files were removed. App Intents merging now fills a missing
version file while preserving an existing one. The real-kit matrix validates the resulting package.

The local install script resolves explicit, full-wildcard and prefix-wildcard provisioning profiles
to a concrete compatible bundle ID. A mismatched wildcard fails before signing instead of passing
an asterisk as the app ID. Profile decoding failures are fatal and temporary decoded profiles are
cleaned up; `WIFI=0` uses USB and `WIFI=1` uses Wi-Fi. Signing credentials and physical installation
are not exercised in automated tests.


## Static song artwork in Light mode

Pausing an animated cover left its last decoded video frame visible over the song artwork.
Light mode now calls the original `show:NO animated:NO` path on registered
`SGRPlayerAnimatedView` and `SGRPlayerVisualizerHost` instances. The core's own coverage and
visibility callbacks reveal the current native artwork; no screenshot or old video frame is used
as an image substitute. Cached clips and late readiness cannot show the overlay while Light mode
is active. Normal scrolling/transition pauses retain their previous presentation.

Each host's latest requested visibility is stored separately in view-owned associated state and a
weak registry. Turning manual or automatic Light mode off restores that request. The animated
view's `clear:` path is also intercepted: the core skips `show:NO` if already hidden, so a cleared
clip must explicitly discard the saved show request to avoid resurrecting an empty/stale overlay.
Unsupported method signatures skip the new visibility behavior; off-main calls pass through.
Original generation checks still reject obsolete readiness and visibility completions.

Verified in the pinned 1.3.0 core:
- Animated `show:animated:` at `0x53eed8`, `v24@0:8B16B20`, updates `_shown`, calls `setCovers:NO`
  at `0x53efa0`, updates layer opacity and calls `shownChanged`. `shown` is `0x5406e4`, `B16@0:8`.
- `coversChanged` and `shownChanged` tell the player to uncover and refresh the native artwork.
  Hiding also advances `_lookGeneration`,
  preventing a pending show completion from claiming coverage again.
- `fadeIn:generation:` at `0x53fee0` validates clip identity and generation before calling
  `show:YES animated:YES` at `0x5400bc`, including immediately ready cached clips.
- `clear:` at `0x540388`, `v20@0:8B16`, invalidates clip generation and removes `_clip`, but only
  calls `show:NO` when `_shown` was true.
- Visualizer host `show:animated:` is at `0x530b00` and calls its coverage callback on hide;
  `shown` is `0x530fb4`, `B16@0:8`.

## Covers in the artwork card

When `SGRPlayerClip.card` (`0x53c590`, `B16@0:8`) says a cover is square enough,
`fadeIn:generation:` hands it to `fadeInCard:generation:` (`0x540198`, `v32@0:8@16Q24`) after its
usual clip and generation checks. That takes the clip's layer into Spotify's artwork card
(`takeIntoCard`, `0x53c604`), crossfades it there under the animation key `sgr.card`, hides the cover view
and drops the old clips when the fade ends. Pausing it alone would leave a stopped video frame over
the artwork, which hiding the cover view no longer uncovers.

In normal mode a card cover keeps that crossfade untouched; the shortened handoff described below is
only for covers in the player's own view. In Light mode the add-on sets the opacity of the layers that are
already in the card to 0, so the still artwork under them shows, and a cover which becomes ready
does not enter the card: the add-on hides the cover view, drops the old clips and remembers the clip
weakly with its generation. When Light mode ends, the current clip's layer gets its opacity back and
a remembered clip goes through `fadeIn:generation:` again, where the core checks once more that it is
current. Layers of earlier songs stay hidden. The hooks need `clips`, `clip`, `show:animated:`,
`dropLeaving`, `fadeIn:generation:` and the clip's `card`, `inCard` and `layer` with their verified types.

## The tab bar shader

The core draws the shader around the tab bar and mini player with `SGVisualizerView` and its ticker as well;
such a view has a nonempty `barSurfaces` (`0xa163a0`, `@16@0:8`). It is on screen exactly while lists
scroll and the player opens, so the scrolling and transition suspension leaves it running. It still
stops in Light mode and while the app is inactive. The check runs only while such a suspension is on.

Runtime regressions cover visible/cached/late clips, track changes, clear while hidden, owner hides,
manual/automatic startup and recovery, weak lifetime, nested policy updates and unsupported ABI.
They use stand-in hosts with the verified show/clear semantics; actual artwork appearance still
requires verification on the phone after rebuilding the optimized IPA.

## Song handoffs in normal mode and first setup

Song artwork updates now use the original nonanimated warp-background path in both modes,
including delayed `takePending` conversions. A current, generation-validated animated cover
readiness callback drops leaving video layers before forwarding `fadeIn:generation:` in Light mode, and
in normal mode when Chroma's **Better animations** is off. Only its synchronous `show:animated:` receives `animated:NO`; unrelated presentation
animations and steady-state animated covers remain enabled in normal mode. The previous
handoff marker is restored after forwarding, including nested callbacks. Stale callbacks do not
remove layers. This removes overlapping background/video fades during song initialization;
it does not pause lyrics, change progress clocks, cap FPS, or enable Light mode implicitly.
These paths use the same pinned-binary ABI evidence documented above.

With **Better animations** on (`spotifyglass.redesign.player.songChange`, on when nothing is saved),
`fadeIn:generation:` moves the leaving cover and the new one with `dissolveTo:` (`0x53fadc`, `B24@0:8@16`,
called at `0x540064` while `_leaving` holds clips) and `show:animated:` presents them with `changeShow:`
(`0x53e794`). Dropping the old layers first would leave nothing to move from, so normal mode then forwards the
callback untouched. The core reads the setting once at launch, and so does the add-on. Light mode keeps
the short handoff either way, because it shows the still artwork.

The actual `SGOnboardingController.finish` (`0x171ae0`, `v16@0:8`) saves setup and may restart
the app. A guarded subclass hook now offers **Use Light mode** and **Keep normal mode** before
that original method runs. The public UIKit alert dismisses before continuing setup exactly once.
An existing explicit manual preference is respected, and either choice records
`spotifyglass.performance.lightModeOffered` so later setup does not ask repeatedly. An invisible
controller, another modal or an unsupported signature passes through. No launch-time alert is
added for existing users. The installer checks UIViewController ancestry and the method signature.

Regression coverage includes normal-mode immediate/delayed artwork, current and stale video
readiness, later presentation animations, both setup choices, duplicate finish taps, persistence,
existing preferences and an invisible setup controller. `make test` covers packaging and original
core timing; macOS stand-ins and the arm64 build run in the performance workflow. These checks
cannot establish device FPS or prove that all preview/progress stutter is eliminated. Test automatic
advance, rapid next/previous, first play and cached replay with Light mode off on an iPhone.

## Sung-word effects

**Chroma Settings → Lyrics → Word effects** (default on, `spotifyglass.performance.lyricWordEffects`)
themes matching English words while they are sung. `SGLyricWords.c` maps a token to one of fifteen
themes: fire, ice, water, love, shine, electric, night, sky, money, bloom, blood, party, toxic,
purple (lean, haze, "trill") and drip (fashion houses, jewelry, style).
A short list of unrelated look-alikes ("staring", "number", "warning") is excluded explicitly. Case, surrounding punctuation, a
possessive and common inflections are ignored; only whole words match ("star", not "start").
Other scripts and accented words are left alone. The keyword table is the place to add words.

The table has a hip-hop section chosen around A$AP Rocky's catalogue. It holds single words only
(brand names, slang, recurring imagery, the names "A$AP", "Rocky", "Flacko" and "Harlem"); no lyric
text is stored and nothing is keyed to a particular track. A `$` beside a letter is read as an "s",
so "A$AP", "L$D" and "PE$O" match while "$100" does not. "drip" moved from water to drip. These
words match in every song, not only his: "lean" or "drank" in another artist's lyric is tinted too.

The original 1.3.0 core already draws each word in its own view. Verified in the pinned binary:

- `SGRKaraokeSweep.showTime:out:` (`0x3d771c`, `v32@0:8d16d24`) sends every word of a shown line `fillTo:`, `floatAt:`,
  `glowAt:` and `waveAt:` on each lyrics tick; `glowAt:` receives the song clock in milliseconds
  (`0x3d789c`). The only other caller is a block of `SGRKaraokeLineView.setActive:animated:` (`0x3dae54`).
- `SGRKaraokeWordView.glowAt:` is `0x3d5f2c`, `v24@0:8d16`; `settle` is `0x3d64c4`, `v16@0:8`, and is
  sent when a line is activated (`0x3da764`) and when it ends without animation (`0x3da914`). A line that
  ends with animation sends `sink` (`0x3d65d8`, `v16@0:8`) instead (`0x3da90c`): a spring back to rest.
- Ivars: `_word` (`@"SGKaraokeWord"`), `_lit` (`@"UIView"`), `_glow` (`d`). `glowAt:` caches the
  strength it applied in `_glow` and writes `_lit.layer.shadowOpacity` only when it changes
  (`0x3d603c`–`0x3d6054`); it returns early for `_whole` words.
- `initWithWord:font:color:rightToLeft:swept:` (`0x3d49dc`) makes `_lit` either one `UILabel`
  or a `UIView` holding labels, sets its color and shadow from the lyrics style and uses the
  `_fill` gradient as its mask, extended by the shadow reach. Themed text is therefore revealed
  by the original sweep, and the glow radius is left unchanged because the mask would clip it.
- `SGKaraokeWord`: `text` (`0x81de00`, `@16@0:8`), `start` (`0x81de10`) and `end` (`0x81de20`),
  both `q16@0:8`.

`SGLyricEffects.m` wraps `glowAt:`, `settle` and `sink` on that class only, after checking those method
and ivar encodings; an unsupported image is left alone. The original method always runs first.
A word is classified once and unthemed words share one state, so their cost is one associated-
object lookup per tick. For a themed word the wrapper derives everything from the tick's time:
painted from 200 ms before its start, particles and motion only while it is sung, restored when
the clock is before the word again. It adds no timer, display link, polling or view traversal and
does not change lyric timing, frame-rate requests or owner pause states. Off-main calls pass through.

The glow keeps the core's shape (150 ms rise, 450 ms fall) and never goes below the core's own
cached strength; it is rewritten only after the core writes or when the envelope moves, and
handed back at the cached strength on restore. A paused clock repeats no drawing work. Particles
are started once per pass and stop by themselves after twice the remaining word time (0.8–8 s),
so a paused or stopped lyrics clock cannot leave an emitter running. `settle` and `sink` also stop them.
Words with no usable span (`end <= start`) are treated as 1.5 s long.

`SGLyricEffectPaint.m` is the only UIKit part and uses public API: a pattern-image `textColor`
on the existing labels (their per-letter wave and lift stay intact), the layer's `shadowColor`,
a `CAEmitterLayer` and additive `CASpringAnimation`s. Original colors are saved and restored.
Reduce Motion keeps color and glow only.
The look is intentionally restrained, following the motion guidance in `.agents/skills/`
(purposeful, brief, no gratuitous movement; critically damped springs unless a gesture carried
momentum). The lyric's white holds through the top of the glyphs and tints toward the theme hue
at the base. A sung word rises once, 4% larger and about a point up, on a damping-ratio-1 spring
and settles with the opposite additive springs, so an early end blends from the current position
instead of jumping; nothing shakes, bounces or loops. Particles are sparse (a few per second),
small, soft-edged and grow slightly while they fade. A theme has one glyph, drawn for this mod
instead of taken from SF Symbols: a flame with a hollow heart, a twelve-blade snow crystal, a drop
with a highlight, a heart, a pair of glints, a bolt, a crescent holding a star, a cloud, a banknote,
a five-petal blossom, a sharp drop with a second one (blood), beamed notes, bubbles (toxic), a
double cup (purple) and a brilliant-cut stone (drip). `SGLyricGlyphs.c` holds each outline as text
in a subset of the SVG path syntax (absolute `M`, `L`, `C`, `Z` in a 40-unit box, even-odd fill) with
a portable walker that rejects anything malformed or out of the box. `SGLyricEffectPaint.m` turns
the outline into a `CGPath` and renders it once per theme: white with a faint halo, losing up to
30% of its alpha toward the bottom so it reads as lit from above, into a cached 40-point bitmap
that the emitter tints and shows at about 9.5 points with trilinear filtering. A rejected outline
falls back to a plain mote. Emission rates are unchanged. Sizes follow the lyric height, at most three words give off motes
at once, and the glow floor is 0.7 of the envelope. All of it is rendered by Core Animation. The effects are off in manual or automatic Light mode:
`SGPerformanceSetLightModeObserver` reports the effective mode, and shown words are restored
immediately. A **Status** row under the switch reports "Unsupported app version", "Off", "Off · Light mode",
or counts of words seen by the hook, matched to a theme and shown, to tell a disabled policy,
a guard failure, unmatched lyrics and a drawing problem apart on a device.
The preference is read at startup and followed through defaults changes, including
reset and import.

`tests/test_lyric_words.py` compiles the C and checks keywords, inflections, false positives,
the `$` rule, other scripts and the timing phases, and that every theme has a distinct, well-formed
outline that fits the box with room for its halo. The outlines were looked at as SVG in a desktop
browser while drawing them; that is not the Core Graphics rendering on a phone. `tests/lyric-effects-main.m` runs the real hooks against
stand-ins with the verified ABI and a recording painter: replays after seeks, glow hand-off,
settle, the setting, Light mode at startup and live, off-main calls, an unsupported ABI and weak
ownership. Neither renders anything. Colors, glow, particles, motion and their cost on a phone
are untested here and need checking on a device with word-synced lyrics; no performance or
appearance result is claimed.
