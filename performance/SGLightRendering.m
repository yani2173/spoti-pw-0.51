#import "SGLightRendering.h"
#import "SGPerfABI.h"
#import <objc/message.h>
#import <QuartzCore/QuartzCore.h>

@protocol SGLightVisualizer <NSObject>
@property(nonatomic, readonly) BOOL running;
@end

@interface SGLightVisualizerState : NSObject
@property(nonatomic) BOOL requestedRunning;
@end
@implementation SGLightVisualizerState
@end

// The core plays square covers inside Spotify's own artwork card instead of in the cover view.
@interface SGCardCover : NSObject
@property(nonatomic, weak) id waitingClip;
@property(nonatomic) uint64_t waitingRevision;
@property(nonatomic, strong) NSHashTable<CALayer *> *hiddenLayers;
@end
@implementation SGCardCover
@end

@interface SGArtworkVisibility : NSObject
@property(nonatomic) BOOL requestedShown;
@property(nonatomic) IMP showOriginal;
@end
@implementation SGArtworkVisibility
@end

static BOOL light, appInactive, interactionSuspended;
static NSHashTable *visualizers;
static NSHashTable *artworkHosts;
static NSHashTable *cardCovers;
static Class visualizerClass;
static BOOL knowsBars;
// Chroma's "Better animations": the core moves from one song's cover to the next itself.
static BOOL smoothSongChange;
static char visualizerKey;
static char visibilityKey;
static char readyHandoffKey;
static char cardKey;
static void (*setRunningOriginal)(id, SEL, BOOL);
static void (*updateLinkOriginal)(id, SEL);

static SGArtworkVisibility *visibilityState(id view, IMP original) {
    SGArtworkVisibility *state = objc_getAssociatedObject(view, &visibilityKey);
    if (!state) {
        state = [SGArtworkVisibility new];
        state.requestedShown = ((BOOL (*)(id, SEL))objc_msgSend)(view, sel_registerName("shown"));
        state.showOriginal = original;
        objc_setAssociatedObject(view, &visibilityKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [artworkHosts addObject:view];
    }
    return state;
}

static void applyArtworkVisibility(id view) {
    SGArtworkVisibility *state = objc_getAssociatedObject(view, &visibilityKey);
    BOOL show = state.requestedShown && !light;
    if (((BOOL (*)(id, SEL))objc_msgSend)(view, sel_registerName("shown")) != show)
        ((void (*)(id, SEL, BOOL, BOOL))state.showOriginal)(view, sel_registerName("show:animated:"), show, NO);
}

static id objectFrom(id receiver, const char *getter) {
    return ((id (*)(id, SEL))objc_msgSend)(receiver, sel_registerName(getter));
}

static BOOL flagFrom(id receiver, const char *getter) {
    SEL selector = sel_registerName(getter);
    return [receiver respondsToSelector:selector] && ((BOOL (*)(id, SEL))objc_msgSend)(receiver, selector);
}

static void setCardOpacity(CALayer *layer, float opacity) {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [layer removeAnimationForKey:@"sgr.card"];
    layer.opacity = opacity;
    [CATransaction commit];
}

static SGCardCover *cardState(id view) {
    SGCardCover *state = objc_getAssociatedObject(view, &cardKey);
    if (!state) {
        state = [SGCardCover new];
        state.hiddenLayers = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(view, &cardKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [cardCovers addObject:view];
    }
    return state;
}

// The song's still artwork is under the video in the card. Light mode uncovers it instead of
// leaving a stopped frame there, and gives back only what the current clip still needs.
static void applyCard(id view) {
    SGCardCover *state = cardState(view);
    if (light) {
        for (id clip in objectFrom(view, "clips")) {
            if (!flagFrom(clip, "inCard")) continue;
            CALayer *layer = objectFrom(clip, "layer");
            if (!layer || [state.hiddenLayers containsObject:layer]) continue;
            [state.hiddenLayers addObject:layer];
            setCardOpacity(layer, 0);
        }
        return;
    }
    id clip = objectFrom(view, "clip");
    CALayer *current = flagFrom(clip, "inCard") ? objectFrom(clip, "layer") : nil;
    BOOL hidden = current && [state.hiddenLayers containsObject:current];
    [state.hiddenLayers removeAllObjects];
    if (hidden) setCardOpacity(current, 1);
    id waiting = state.waitingClip;
    state.waitingClip = nil;
    // The core checks that the clip and generation are still the current ones.
    if (waiting && waiting == clip)
        ((void (*)(id, SEL, id, uint64_t))objc_msgSend)(view, sel_registerName("fadeIn:generation:"), waiting, state.waitingRevision);
}

static void installCardCovers(Class cover) {
    SEL fade = sel_registerName("fadeInCard:generation:");
    Class clipClass = NSClassFromString(@"SGRPlayerClip");
    if (!SGPerfHasMethod(cover, fade, 'v', "@Q") || !SGPerfHasMethod(cover, sel_registerName("clips"), '@', "") ||
        !SGPerfHasMethod(cover, sel_registerName("clip"), '@', "") ||
        !SGPerfHasMethod(cover, sel_registerName("show:animated:"), 'v', "BB") ||
        !SGPerfHasMethod(cover, sel_registerName("dropLeaving"), 'v', "") ||
        !SGPerfHasMethod(cover, sel_registerName("fadeIn:generation:"), 'v', "@Q") ||
        !SGPerfHasMethod(clipClass, sel_registerName("card"), 'B', "") ||
        !SGPerfHasMethod(clipClass, sel_registerName("inCard"), 'B', "") ||
        !SGPerfHasMethod(clipClass, sel_registerName("layer"), '@', "")) return;
    void (*original)(id, SEL, id, uint64_t) = (void *)method_getImplementation(class_getInstanceMethod(cover, fade));
    IMP wrapper = imp_implementationWithBlock(^(id view, id clip, uint64_t revision) {
        if (NSThread.isMainThread) {
            SGCardCover *state = cardState(view);
            state.waitingClip = light ? clip : nil;
            state.waitingRevision = revision;
            if (light) {
                // Only fadeIn:generation: calls this, after accepting the clip as current. Do the
                // rest of its work: a card clip hides the cover view and retires the old clips.
                ((void (*)(id, SEL, BOOL, BOOL))objc_msgSend)(view, sel_registerName("show:animated:"), NO, NO);
                ((void (*)(id, SEL))objc_msgSend)(view, sel_registerName("dropLeaving"));
                return;
            }
        }
        original(view, fade, clip, revision);
    });
    SGPerfReplaceMethod(cover, fade, wrapper);
}

static BOOL installArtworkVisibility(Class cls, BOOL hasClear) {
    SEL show = sel_registerName("show:animated:"), clear = sel_registerName("clear:");
    if (!SGPerfHasMethod(cls, show, 'v', "BB") || !SGPerfHasMethod(cls, sel_registerName("shown"), 'B', "") ||
        (hasClear && !SGPerfHasMethod(cls, clear, 'v', "B"))) return NO;
    IMP original = method_getImplementation(class_getInstanceMethod(cls, show));
    IMP wrapper = imp_implementationWithBlock(^(id view, BOOL requested, BOOL animated) {
        if (NSThread.isMainThread) {
            visibilityState(view, original).requestedShown = requested;
            requested = requested && !light;
            animated = animated && !light && !objc_getAssociatedObject(view, &readyHandoffKey);
        }
        // The core's hide path updates coversChanged/shownChanged, restoring the
        // current song's native artwork as well as hiding the animated layer.
        ((void (*)(id, SEL, BOOL, BOOL))original)(view, show, requested, animated);
    });
    SGPerfReplaceMethod(cls, show, wrapper);
    if (hasClear) {
        void (*originalClear)(id, SEL, BOOL) = (void *)method_getImplementation(class_getInstanceMethod(cls, clear));
        IMP clearWrapper = imp_implementationWithBlock(^(id view, BOOL animated) {
            // clear: skips show:NO when already hidden. Forget the old request even
            // in that branch, so leaving Light mode cannot resurrect a removed clip.
            if (NSThread.isMainThread) visibilityState(view, original).requestedShown = NO;
            originalClear(view, clear, animated);
        });
        SGPerfReplaceMethod(cls, clear, clearWrapper);
    }
    return YES;
}

static SGLightVisualizerState *visualizerState(id<SGLightVisualizer> view) {
    SGLightVisualizerState *state = objc_getAssociatedObject(view, &visualizerKey);
    if (!state) {
        state = [SGLightVisualizerState new];
        state.requestedRunning = view.running;
        objc_setAssociatedObject(view, &visualizerKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [visualizers addObject:view];
    }
    return state;
}

BOOL SGVisualizerDrawsBar(id view) {
    return knowsBars && [view isKindOfClass:visualizerClass] && [objectFrom(view, "barSurfaces") count] > 0;
}

static BOOL requestedRun(id view) {
    return visualizerState(view).requestedRunning && !light && !appInactive &&
        (!interactionSuspended || SGVisualizerDrawsBar(view));
}

static void applyVisualizer(id<SGLightVisualizer> view) {
    BOOL run = requestedRun(view);
    if (view.running != run) setRunningOriginal(view, sel_registerName("setRunning:"), run);
}

static void setVisualizerRunning(id view, SEL cmd, BOOL run) {
    if (NSThread.isMainThread) {
        visualizerState(view).requestedRunning = run;
        run = requestedRun(view);
    }
    setRunningOriginal(view, cmd, run);
}

static void updateVisualizerLink(id<SGLightVisualizer> view, SEL cmd) {
    if (NSThread.isMainThread) {
        BOOL run = requestedRun(view);
        if (view.running != run) {
            // The verified original setter changes _running and calls updateLink: the
            // nested hook sees the corrected value and invokes the core exactly once.
            setRunningOriginal(view, sel_registerName("setRunning:"), run);
            return;
        }
    }
    updateLinkOriginal(view, cmd);
}

void SGApplyLightRendering(BOOL lightMode, BOOL inactive, BOOL interactionBusy) {
    if (!NSThread.isMainThread) return;
    if (light == lightMode && appInactive == inactive && interactionSuspended == interactionBusy) return;
    light = lightMode;
    appInactive = inactive;
    interactionSuspended = interactionBusy;
    for (id view in visualizers.allObjects) applyVisualizer(view);
    for (id view in artworkHosts.allObjects) applyArtworkVisibility(view);
    for (id view in cardCovers.allObjects) applyCard(view);
}

static BOOL animate(BOOL requested) {
    return requested && (!NSThread.isMainThread || !light);
}

static void installObjectAnimation(Class cls, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    if (!SGPerfHasMethod(cls, selector, 'v', "@B")) return;
    void (*original)(id, SEL, id, BOOL) = (void *)method_getImplementation(class_getInstanceMethod(cls, selector));
    IMP wrapper = imp_implementationWithBlock(^(id view, id value, BOOL animated) {
        original(view, selector, value,
                 NSThread.isMainThread && selector == sel_registerName("setArtwork:animated:") ? NO : animate(animated));
    });
    SGPerfReplaceMethod(cls, selector, wrapper);
}

static void installBoolAnimation(Class cls, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    if (!SGPerfHasMethod(cls, selector, 'v', "BB")) return;
    void (*original)(id, SEL, BOOL, BOOL) = (void *)method_getImplementation(class_getInstanceMethod(cls, selector));
    IMP wrapper = imp_implementationWithBlock(^(id view, BOOL value, BOOL animated) {
        original(view, selector, value, animate(animated));
    });
    SGPerfReplaceMethod(cls, selector, wrapper);
}

void SGInstallLightRendering(BOOL lightMode, BOOL inactive, BOOL interactionBusy) {
    if (!NSThread.isMainThread) return;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        light = lightMode;
        appInactive = inactive;
        interactionSuspended = interactionBusy;
        visualizers = [NSHashTable weakObjectsHashTable];
        artworkHosts = [NSHashTable weakObjectsHashTable];
        cardCovers = [NSHashTable weakObjectsHashTable];
        Class visualizer = NSClassFromString(@"SGVisualizerView");
        visualizerClass = visualizer;
        knowsBars = SGPerfHasMethod(visualizer, sel_registerName("barSurfaces"), '@', "");
        if (SGPerfHasMethod(visualizer, sel_registerName("running"), 'B', "") &&
            SGPerfHasMethod(visualizer, sel_registerName("setRunning:"), 'v', "B") &&
            SGPerfHasMethod(visualizer, sel_registerName("updateLink"), 'v', "")) {
            setRunningOriginal = (void *)method_getImplementation(class_getInstanceMethod(visualizer, sel_registerName("setRunning:")));
            updateLinkOriginal = (void *)method_getImplementation(class_getInstanceMethod(visualizer, sel_registerName("updateLink")));
            SGPerfReplaceMethod(visualizer, sel_registerName("setRunning:"), (IMP)setVisualizerRunning);
            SGPerfReplaceMethod(visualizer, sel_registerName("updateLink"), (IMP)updateVisualizerLink);
        }

        Class warp = NSClassFromString(@"SGRWarpLayer");
        installObjectAnimation(warp, @"setArtwork:animated:");
        // Song handoffs must not blend two expensive background frames while lyrics
        // and progress initialize. Also clamp conversions queued before installation.
        Ivar pending = class_getInstanceVariable(warp, "_pendingAnimated");
        if (pending && SGPerfTypeMatches(ivar_getTypeEncoding(pending)[0], 'B') &&
            SGPerfHasMethod(warp, sel_registerName("takePending"), 'v', "")) {
            void (*original)(id, SEL) = (void *)method_getImplementation(class_getInstanceMethod(warp, sel_registerName("takePending")));
            ptrdiff_t offset = ivar_getOffset(pending);
            IMP wrapper = imp_implementationWithBlock(^(id layer) {
                // Write the verified one-byte BOOL: CALayer has its own key-value storage.
                if (NSThread.isMainThread) *((unsigned char *)(__bridge void *)layer + offset) = 0;
                original(layer, sel_registerName("takePending"));
            });
            SGPerfReplaceMethod(warp, sel_registerName("takePending"), wrapper);
        }

        Class cover = NSClassFromString(@"SGRPlayerAnimatedView");
        Class host = NSClassFromString(@"SGRPlayerVisualizerHost");
        SEL color = sel_registerName("setColor:duration:");
        if (SGPerfHasMethod(cover, color, 'v', "@d")) {
            void (*original)(id, SEL, id, double) = (void *)method_getImplementation(class_getInstanceMethod(cover, color));
            IMP wrapper = imp_implementationWithBlock(^(id view, id value, double duration) {
                original(view, color, value, NSThread.isMainThread && light ? 0 : duration);
            });
            SGPerfReplaceMethod(cover, color, wrapper);
        }
        if (!installArtworkVisibility(cover, YES)) installBoolAnimation(cover, @"show:animated:");
        if (!installArtworkVisibility(host, NO)) installBoolAnimation(host, @"show:animated:");
        installBoolAnimation(cover, @"setLyricsUp:animated:");
        installBoolAnimation(host, @"setLyricsUp:animated:");
        if (SGPerfHasMethod(cover, sel_registerName("dimFrom:animated:"), 'v', "fB")) {
            void (*original)(id, SEL, float, BOOL) = (void *)method_getImplementation(class_getInstanceMethod(cover, sel_registerName("dimFrom:animated:")));
            IMP wrapper = imp_implementationWithBlock(^(id view, float value, BOOL animated) {
                original(view, sel_registerName("dimFrom:animated:"), value, animate(animated));
            });
            SGPerfReplaceMethod(cover, sel_registerName("dimFrom:animated:"), wrapper);
        }
        installCardCovers(cover);
        // That move needs the previous cover's layers, so it keeps them outside Light mode. The core
        // also reads this setting once, at launch; without a saved value it is on.
        id songChange = [NSUserDefaults.standardUserDefaults objectForKey:@"spotifyglass.redesign.player.songChange"];
        smoothSongChange = SGPerfHasMethod(cover, sel_registerName("dissolveTo:"), 'B', "@") &&
            (![songChange respondsToSelector:@selector(boolValue)] || [songChange boolValue]);
        // Ready callbacks carry a generation. Only the current, ready replacement may
        // drop old video layers; a stale callback must retain the core's no-op behavior.
        Ivar generation = class_getInstanceVariable(cover, "_generation");
        if (generation && !strcmp(ivar_getTypeEncoding(generation), "Q") && [cover accessInstanceVariablesDirectly] &&
            SGPerfHasMethod(cover, sel_registerName("clip"), '@', "") &&
            SGPerfHasMethod(cover, sel_registerName("dropLeaving"), 'v', "") &&
            SGPerfHasMethod(cover, sel_registerName("fadeIn:generation:"), 'v', "@Q")) {
            void (*original)(id, SEL, id, uint64_t) = (void *)method_getImplementation(class_getInstanceMethod(cover, sel_registerName("fadeIn:generation:")));
            IMP wrapper = imp_implementationWithBlock(^(id view, id clip, uint64_t revision) {
                // A card clip crossfades in the artwork card and retires the old clips by itself.
                BOOL handoff = NSThread.isMainThread && (light || !smoothSongChange) && clip && !flagFrom(clip, "card") &&
                    ((id (*)(id, SEL))objc_msgSend)(view, sel_registerName("clip")) == clip &&
                    [[view valueForKey:@"generation"] unsignedLongLongValue] == revision;
                id previousHandoff = handoff ? objc_getAssociatedObject(view, &readyHandoffKey) : nil;
                if (handoff) {
                    objc_setAssociatedObject(view, &readyHandoffKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    ((void (*)(id, SEL))objc_msgSend)(view, sel_registerName("dropLeaving"));
                }
                @try {
                    original(view, sel_registerName("fadeIn:generation:"), clip, revision);
                } @finally {
                    if (handoff) objc_setAssociatedObject(view, &readyHandoffKey, previousHandoff, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
            });
            SGPerfReplaceMethod(cover, sel_registerName("fadeIn:generation:"), wrapper);
        }
    });
}
