#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#import "../performance/SGLightRendering.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void check(BOOL condition, const char *message) {
    if (!condition) { fprintf(stderr, "FAIL: %s\n", message); exit(1); }
}
@interface TestVisualizerModel : NSObject
@property(nonatomic) BOOL running, listening, videoPlaying;
@property(nonatomic) BOOL visible, accessAllowed;
@property(nonatomic) NSInteger updates, invalidations;
@property(nonatomic, strong) id frame;
@property(nonatomic, copy) NSArray *barSurfaces;
@property(nonatomic, copy) void (^updated)(void);
- (void)updateLink;
@end
@implementation TestVisualizerModel
- (void)setRunning:(BOOL)run {
    if (_running == run) return;
    _running = run;
    [self updateLink];
}
- (void)updateLink {
    self.updates++;
    BOOL run = self.running && self.visible && self.accessAllowed;
    if (self.listening && !run) self.invalidations++;
    self.listening = run;
    self.videoPlaying = run;
    if (self.updated) self.updated();
}
@end
@interface SGVisualizerView : TestVisualizerModel
@end
@implementation SGVisualizerView
@end

@interface TestDecorations : NSObject
@property(nonatomic, strong) id payload;
@property(nonatomic) BOOL value, animated;
@property(nonatomic) float dim;
@property(nonatomic) double duration;
- (void)setArtwork:(id)art animated:(BOOL)animated;
- (void)setColor:(id)color duration:(double)duration;
- (void)show:(BOOL)shown animated:(BOOL)animated;
- (void)setLyricsUp:(BOOL)up animated:(BOOL)animated;
- (void)dimFrom:(float)dim animated:(BOOL)animated;
@end
@implementation TestDecorations
- (void)setArtwork:(id)art animated:(BOOL)animated { self.payload = art; self.animated = animated; }
- (void)setColor:(id)color duration:(double)duration { self.payload = color; self.duration = duration; }
- (void)show:(BOOL)shown animated:(BOOL)animated { self.value = shown; self.animated = animated; }
- (void)setLyricsUp:(BOOL)up animated:(BOOL)animated { self.value = up; self.animated = animated; }
- (void)dimFrom:(float)dim animated:(BOOL)animated { self.dim = dim; self.animated = animated; }
@end
@interface SGRWarpLayer : TestDecorations
@property(nonatomic) BOOL pendingAnimated, consumedAnimated;
@property(nonatomic) NSInteger consumes;
- (void)takePending;
@end
@implementation SGRWarpLayer
- (void)takePending { self.consumedAnimated = self.pendingAnimated; self.consumes++; }
@end
// Model the core's show path: hiding the overlay uncovers native track artwork.
@interface TestArtworkHost : TestDecorations
@property(nonatomic) BOOL shown, nativeCoverVisible;
@property(nonatomic, copy) NSString *artwork;
@property(nonatomic, copy) void (^shownChanged)(void);
@end
@implementation TestArtworkHost
- (instancetype)init {
    if ((self = [super init])) _nativeCoverVisible = YES;
    return self;
}
- (void)show:(BOOL)show animated:(BOOL)animated {
    [super show:show animated:animated];
    if (_shown == show) return;
    _shown = show;
    self.nativeCoverVisible = !show;
    if (self.shownChanged) self.shownChanged();
}
@end
// Model a cover file: a square one moves into Spotify's artwork card when it is ready.
@interface TestPlayerClip : NSObject
@property(nonatomic) BOOL card, inCard;
@property(nonatomic, strong) CALayer *layer;
@end
@implementation TestPlayerClip
- (instancetype)init {
    if ((self = [super init])) _layer = [CALayer layer];
    return self;
}
@end
@interface SGRPlayerClip : TestPlayerClip
@end
@implementation SGRPlayerClip
@end
@interface SGRPlayerAnimatedView : TestArtworkHost
@property(nonatomic, strong) id clip;
@property(nonatomic, copy) NSArray *leavingClips;
@property(nonatomic) NSInteger cardFades, dissolves;
- (BOOL)dissolveTo:(id)clip;
- (NSArray *)clips;
- (void)fadeInCard:(id)clip generation:(uint64_t)revision;
@property(nonatomic) uint64_t generation;
@property(nonatomic) NSInteger leaving, drops, accepted, crossfades;
- (void)clear:(BOOL)animated;
- (void)dropLeaving;
- (void)fadeIn:(id)clip generation:(uint64_t)revision;
@end
@implementation SGRPlayerAnimatedView
- (void)clear:(BOOL)animated {
    self.generation++;
    self.clip = nil;
    if (self.shown) [self show:NO animated:animated];
    else [self dropLeaving];
}
- (BOOL)dissolveTo:(id)clip { (void)clip; self.dissolves++; return YES; }
- (void)dropLeaving { self.drops++; self.leaving = 0; self.leavingClips = nil; }
- (NSArray *)clips { return self.clip ? [(self.leavingClips ?: @[]) arrayByAddingObject:self.clip] : self.leavingClips; }
- (void)fadeInCard:(SGRPlayerClip *)clip generation:(uint64_t)revision {
    (void)revision;
    self.cardFades++;
    clip.inCard = YES;
    clip.layer.opacity = 1;
    if (self.shown) [self show:NO animated:YES];
}
- (void)fadeIn:(id)clip generation:(uint64_t)revision {
    if (self.clip != clip || self.generation != revision) return;
    self.accepted++;
    if ([clip isKindOfClass:SGRPlayerClip.class] && ((SGRPlayerClip *)clip).card) {
        [self fadeInCard:clip generation:revision];
        return;
    }
    if (self.leaving && ![self dissolveTo:clip]) self.crossfades++;
    [self show:YES animated:YES];
}
@end
@interface SGRPlayerVisualizerHost : TestArtworkHost
@end
@implementation SGRPlayerVisualizerHost
@end

static SGVisualizerView *view(BOOL run) {
    SGVisualizerView *v = [SGVisualizerView new];
    v.visible = YES;
    v.accessAllowed = YES;
    v.frame = @"current artwork";
    v.running = run;
    return v;
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        NSString *mode = argc > 1 ? @(argv[1]) : @"normal";
        if ([mode isEqual:@"unsupported-visualizer"]) {
            Method m = class_getInstanceMethod(SGVisualizerView.class, @selector(setRunning:));
            class_addMethod(SGVisualizerView.class, @selector(setRunning:), method_getImplementation(m), "v24@0:8d16");
            SGInstallLightRendering(YES, NO, NO);
            SGVisualizerView *v = view(YES);
            check(v.running && v.listening, "unsupported visualizer signature skips all visualizer hooks");
            puts("PASS: unsupported visualizer is untouched");
            return 0;
        }
        if ([mode isEqual:@"unsupported-artwork"]) {
            for (Class cls in @[SGRPlayerAnimatedView.class, SGRPlayerVisualizerHost.class]) {
                Method method = class_getInstanceMethod(cls, @selector(shown));
                class_addMethod(cls, @selector(shown), method_getImplementation(method), "d16@0:8");
            }
            SGInstallLightRendering(YES, NO, NO);
            for (TestArtworkHost *v in @[[SGRPlayerAnimatedView new], [SGRPlayerVisualizerHost new]]) {
                [v show:YES animated:YES];
                check(v.value, "unsupported visibility ABI leaves show requests unchanged");
            }
            puts("PASS: unsupported artwork visibility ABI");
            return 0;
        }
        if ([mode isEqual:@"unsupported-card"]) {
            Method method = class_getInstanceMethod(SGRPlayerClip.class, @selector(inCard));
            check(class_addMethod(SGRPlayerClip.class, @selector(inCard), method_getImplementation(method), "d16@0:8"),
                  "test installs an incompatible card signature");
            SGInstallLightRendering(YES, NO, NO);
            SGRPlayerAnimatedView *cover = [SGRPlayerAnimatedView new];
            SGRPlayerClip *clip = [SGRPlayerClip new];
            clip.card = YES;
            cover.clip = clip;
            [cover fadeIn:clip generation:cover.generation];
            check(cover.cardFades == 1 && clip.layer.opacity == 1, "an unsupported card ABI keeps the core's own card covers");
            puts("PASS: unsupported card ABI");
            return 0;
        }
        if ([mode isEqual:@"seeded"]) {
            SGInstallLightRendering(YES, NO, NO);
            SGVisualizerView *v = view(YES);
            check(!v.running && !v.listening && !v.videoPlaying, "startup Light mode suppresses new processing");
            SGRPlayerAnimatedView *cover = [SGRPlayerAnimatedView new];
            cover.clip = @"cached";
            [cover fadeIn:cover.clip generation:cover.generation];
            check(!cover.shown && cover.nativeCoverVisible, "saved Light mode shows artwork for cached clips immediately");
            SGApplyLightRendering(NO, NO, NO);
            check(cover.shown && !cover.nativeCoverVisible, "saved Light mode restores the current ready clip when disabled");
            check(v.running && v.listening, "startup owner request is restored");
            puts("PASS: startup Light mode rendering");
            return 0;
        }
        if ([mode isEqual:@"smooth-change"] || [mode isEqual:@"unsupported-change"]) {
            BOOL smooth = [mode isEqual:@"smooth-change"];
            if (!smooth) {
                Method method = class_getInstanceMethod(SGRPlayerAnimatedView.class, @selector(clip));
                class_replaceMethod(SGRPlayerAnimatedView.class, @selector(dissolveTo:), method_getImplementation(method), "@24@0:8@16");
            }
            SGInstallLightRendering(NO, NO, NO);
            SGRPlayerAnimatedView *cover = [SGRPlayerAnimatedView new];
            cover.clip = @"next";
            cover.leaving = 1;
            [cover fadeIn:cover.clip generation:cover.generation];
            if (!smooth) {
                check(cover.drops == 1 && !cover.leaving && cover.shown && !cover.animated, "without the core's change the short handoff stays");
                puts("PASS: unsupported song change ABI");
                return 0;
            }
            check(cover.dissolves == 1 && !cover.drops && cover.leaving == 1 && cover.shown && cover.animated,
                  "Chroma's own song change, on by default, keeps the previous cover to move from");
            SGApplyLightRendering(YES, NO, NO);
            cover.clip = @"later";
            cover.generation++;
            [cover fadeIn:cover.clip generation:cover.generation];
            check(cover.dissolves == 1 && cover.drops == 1 && !cover.shown && !cover.animated, "Light mode replaces covers without the change");
            puts("PASS: smooth song changes");
            return 0;
        }
        // "Better animations" turned off; registered, so nothing is saved for the other modes.
        [NSUserDefaults.standardUserDefaults registerDefaults:@{ @"spotifyglass.redesign.player.songChange": @NO }];
        SGInstallLightRendering(NO, NO, NO);
        SGVisualizerView *active = view(YES), *paused = view(NO);
        [paused updateLink];
        TestVisualizerModel *unrelated = [TestVisualizerModel new];
        unrelated.visible = YES;
        unrelated.accessAllowed = YES;
        unrelated.running = YES;
        check(active.running && active.listening && active.videoPlaying, "normal mode preserves original processing");
        SGApplyLightRendering(YES, NO, NO);
        check(!active.running && !active.listening && !active.videoPlaying && active.invalidations == 1,
              "Light mode stops the pipeline, audio analysis and video input using the original update path");
        check(!paused.running && unrelated.listening, "owner pause and unrelated superclass are untouched");
        check([active.frame isEqual:@"current artwork"], "the existing static frame stays available");
        NSInteger updates = active.updates;
        SGApplyLightRendering(YES, NO, NO);
        active.running = YES;
        check(active.updates == updates && !active.running, "unchanged policy and repeated owner resumes avoid rebuilding processing");
        SGVisualizerView *late = view(YES);
        check(!late.running && !late.listening, "new views cannot start processing while light");
        late.running = NO;
        SGApplyLightRendering(NO, NO, NO);
        check(active.running && active.listening && !paused.running && !late.running,
              "leaving Light mode restores only the latest owner requests");
        active.accessAllowed = NO;
        [active updateLink];
        SGApplyLightRendering(YES, NO, NO);
        SGApplyLightRendering(NO, NO, NO);
        check(active.running && !active.listening, "restoration keeps the core's access checks");
        active.accessAllowed = YES;
        [active updateLink];
        SGApplyLightRendering(YES, YES, NO);
        SGApplyLightRendering(NO, YES, NO);
        check(!active.running && !active.listening, "turning light off cannot restart an inactive app");
        SGApplyLightRendering(NO, NO, NO);
        check(active.running && active.listening, "activation resumes requested processing");
        __weak SGVisualizerView *released;
        @autoreleasepool { SGVisualizerView *temporary = view(YES); released = temporary; }
        check(!released, "renderer registry retains no views");
        __block BOOL nested = NO;
        active.updated = ^{ if (!nested) { nested = YES; SGApplyLightRendering(NO, NO, NO); } };
        SGApplyLightRendering(YES, NO, NO);
        check(active.running && active.listening, "latest reentrant policy wins");
        active.updated = nil;

        SGApplyLightRendering(NO, NO, YES);
        check(!active.running && !active.listening && !active.videoPlaying, "player transitions stop analysis and video even without Light mode");
        SGVisualizerView *duringTransition = view(YES);
        check(!duringTransition.listening, "new visualizers cannot start mid-transition");
        SGApplyLightRendering(NO, NO, NO);
        check(active.listening && duringTransition.listening, "transition completion restores current owner requests");
        SGApplyLightRendering(NO, NO, YES);
        duringTransition.running = NO;
        SGApplyLightRendering(NO, YES, NO);
        check(!active.listening && !duringTransition.listening, "inactive interruption cannot resume processing");
        SGApplyLightRendering(NO, NO, NO);
        check(active.listening && !duringTransition.listening, "interrupted transitions preserve owner pauses");

        SGRWarpLayer *warp = [SGRWarpLayer new];
        SGRPlayerAnimatedView *cover = [SGRPlayerAnimatedView new];
        SGRPlayerVisualizerHost *host = [SGRPlayerVisualizerHost new];
        TestDecorations *other = [TestDecorations new];
        [warp setArtwork:@"first" animated:YES];
        check(!warp.animated && [warp.payload isEqual:@"first"], "normal song artwork updates without overlapping background fades");
        SGApplyLightRendering(YES, NO, NO);
        [warp setArtwork:@"new art" animated:YES];
        check(!warp.animated && [warp.payload isEqual:@"new art"], "artwork updates without a background crossfade");
        warp.pendingAnimated = YES;
        [warp takePending];
        check(!warp.consumedAnimated && warp.consumes == 1, "late pending artwork cannot re-enable fades");
        [cover setColor:@"blue" duration:0.4];
        check(cover.duration == 0 && [cover.payload isEqual:@"blue"], "color updates keep their content without animation");
        [cover show:YES animated:YES];
        check(!cover.shown && cover.nativeCoverVisible && !cover.animated, "Light mode reveals static cover instead of a frozen frame");
        [cover setLyricsUp:YES animated:YES];
        check(cover.value && !cover.animated, "lyrics layout state still updates immediately");
        [cover dimFrom:0.75f animated:YES];
        check(cover.dim == 0.75f && !cover.animated, "float dimming argument is preserved");
        [host show:YES animated:YES];
        check(!host.shown && host.nativeCoverVisible && !host.animated, "Light mode also reveals artwork behind the stopped visualizer");
        [host setLyricsUp:NO animated:YES];
        check(!host.value && !host.animated, "visualizer host keeps the requested lyric layout");
        [other show:YES animated:YES];
        check(other.animated, "other classes keep their animations");
        cover.clip = @"current";
        cover.generation = 10;
        cover.leaving = 2;
        [cover fadeIn:cover.clip generation:9];
        [cover fadeIn:@"old" generation:10];
        check(cover.leaving == 2 && cover.drops == 0 && cover.accepted == 0,
              "stale readiness callbacks cannot remove current artwork layers");
        [cover fadeIn:cover.clip generation:10];
        check(!cover.leaving && cover.drops == 1 && cover.accepted == 1 && cover.dissolves == 0,
              "a ready current clip drops old video layers before showing without a crossfade");
        SGApplyLightRendering(NO, NO, NO);
        [cover show:NO animated:YES];
        check(!cover.value && cover.animated, "normal animations return after Light mode");
        [cover show:YES animated:NO];
        check(!cover.animated, "owner-disabled animations stay disabled");
        warp.pendingAnimated = YES;
        [warp takePending];
        check(!warp.consumedAnimated, "late artwork also avoids overlapping fades in normal mode");
        cover.leaving = 1;
        [cover fadeIn:@"obsolete" generation:10];
        [cover fadeIn:cover.clip generation:9];
        check(cover.leaving == 1, "normal mode also preserves layers for stale readiness");
        [cover fadeIn:cover.clip generation:10];
        check(cover.leaving == 0 && cover.crossfades == 0 && cover.dissolves == 0 && cover.shown, "normal ready handoff shows new video without overlapping old players");
        [cover show:YES animated:YES];
        check(cover.animated, "handoff suppression does not leak into later presentation animations");
        cover.artwork = @"song A";
        [cover show:YES animated:NO];
        [host show:YES animated:NO];
        SGApplyLightRendering(YES, NO, NO);
        check(!cover.shown && cover.nativeCoverVisible && !host.shown && host.nativeCoverVisible,
              "enabling Light mode hides already-visible animated layers");
        cover.artwork = @"song B";
        cover.clip = @"cached B";
        cover.generation++;
        [cover fadeIn:cover.clip generation:cover.generation];
        check(!cover.shown && [cover.artwork isEqual:@"song B"], "cached readiness cannot cover the new song's artwork");
        SGApplyLightRendering(NO, NO, NO);
        check(cover.shown && host.shown && [cover.clip isEqual:@"cached B"], "normal mode restores latest requested overlays");
        SGApplyLightRendering(YES, NO, NO);
        [cover clear:YES]; // Native clear skips show:NO because Light mode already hid it.
        [host show:NO animated:NO];
        SGApplyLightRendering(NO, NO, NO);
        check(!cover.shown && !host.shown && cover.nativeCoverVisible,
              "clearing or disabling an overlay while light cannot resurrect it later");
        [cover fadeIn:@"cached B" generation:cover.generation - 1];
        check(!cover.shown, "stale readiness after clear cannot resurrect an overlay");
        [cover show:YES animated:NO];
        SGApplyLightRendering(NO, NO, YES);
        check(cover.shown, "temporary scrolling/transition suspension keeps normal presentation");
        SGApplyLightRendering(NO, YES, NO);
        check(cover.shown, "app inactivity alone does not replace the requested presentation");
        SGApplyLightRendering(NO, NO, NO);
        [cover setColor:@"red" duration:0.4];
        check(cover.duration == 0.4 && [cover.payload isEqual:@"red"], "normal mode keeps the requested color fade");

        // Covers inside Spotify's artwork card.
        SGRPlayerAnimatedView *card = [SGRPlayerAnimatedView new];
        SGRPlayerClip *(^square)(void) = ^{ SGRPlayerClip *clip = [SGRPlayerClip new]; clip.card = YES; return clip; };
        SGRPlayerClip *first = square(), *second = square(), *third = square();
        card.clip = first;
        card.leaving = 1;
        [card fadeIn:first generation:card.generation];
        check(card.cardFades == 1 && first.inCard && card.leaving == 1 && card.drops == 0,
              "a card cover keeps the core's own crossfade and cleanup");
        SGApplyLightRendering(NO, NO, YES);
        check(first.layer.opacity == 1, "scrolling and transitions leave the card cover visible");
        SGApplyLightRendering(YES, NO, NO);
        check(first.layer.opacity == 0, "Light mode uncovers the still artwork under a card cover");
        SGApplyLightRendering(NO, NO, NO);
        check(first.layer.opacity == 1 && card.cardFades == 1, "normal mode shows the same card cover again");
        SGApplyLightRendering(YES, NO, NO);
        card.leavingClips = @[first];
        card.clip = second;
        card.generation++;
        [card fadeIn:second generation:card.generation];
        check(!second.inCard && card.cardFades == 1 && card.leavingClips == nil,
              "a card cover ready in Light mode waits, and the previous one is retired");
        [card fadeIn:first generation:card.generation - 1];
        SGApplyLightRendering(NO, NO, NO);
        check(second.inCard && second.layer.opacity == 1 && card.cardFades == 2 && first.layer.opacity == 0,
              "leaving Light mode shows only the current song's card cover");
        SGApplyLightRendering(YES, NO, NO);
        card.clip = third;
        card.generation++;
        [card fadeIn:third generation:card.generation];
        [card clear:NO];
        SGApplyLightRendering(NO, NO, NO);
        check(!third.inCard && card.cardFades == 2, "a card cover cleared in Light mode does not come back");
        card.clip = first;
        card.leavingClips = @[second];
        SGApplyLightRendering(YES, NO, NO);
        check(first.layer.opacity == 0 && second.layer.opacity == 0, "covers still leaving the card are hidden too");
        SGApplyLightRendering(NO, NO, NO);
        check(first.layer.opacity == 1 && second.layer.opacity == 0, "only the current card cover returns");
        // A full-height cover follows a card cover: its saved request must not outlive the card one.
        SGRPlayerClip *tall = [SGRPlayerClip new];
        card.clip = tall;
        card.generation++;
        [card fadeIn:tall generation:card.generation];
        check(card.shown, "a full-height cover shows in the player's own view");
        SGApplyLightRendering(YES, NO, NO);
        card.clip = second = square();
        card.generation++;
        [card fadeIn:second generation:card.generation];
        SGApplyLightRendering(NO, NO, NO);
        check(!card.shown && second.inCard, "a card cover replaces the saved request to show a full-height one");

        SGVisualizerView *bar = view(NO);
        bar.barSurfaces = @[@"mini player"];
        bar.running = YES;
        SGApplyLightRendering(NO, NO, YES);
        check(bar.listening && !active.listening, "the tab bar shader keeps running while the player's one is suspended");
        SGApplyLightRendering(YES, NO, YES);
        check(!bar.listening, "Light mode stops the tab bar shader");
        SGApplyLightRendering(NO, YES, NO);
        check(!bar.listening, "an inactive app stops the tab bar shader");
        SGApplyLightRendering(NO, NO, NO);
        check(bar.listening && active.listening, "all shaders resume");

        __weak SGRPlayerAnimatedView *releasedCard;
        @autoreleasepool {
            SGRPlayerAnimatedView *temporary = [SGRPlayerAnimatedView new];
            temporary.clip = square();
            [temporary fadeIn:temporary.clip generation:0];
            releasedCard = temporary;
        }
        check(releasedCard == nil, "the card registry never retains a player view");
        __weak TestArtworkHost *releasedHost;
        @autoreleasepool {
            SGRPlayerAnimatedView *temporary = [SGRPlayerAnimatedView new];
            [temporary show:YES animated:NO];
            releasedHost = temporary;
        }
        check(releasedHost == nil, "visibility registry never retains a player view");
        __block BOOL changedPolicy = NO;
        cover.shownChanged = ^{
            if (!changedPolicy) { changedPolicy = YES; SGApplyLightRendering(NO, NO, NO); }
        };
        SGApplyLightRendering(YES, NO, NO);
        check(cover.shown, "a reentrant latest policy wins without leaving artwork stuck");
        cover.shownChanged = nil;
        puts("PASS: lighter rendering, owner state, inactivity, access, static frames, weak lifetime and decorative transitions");
    }
    return 0;
}
