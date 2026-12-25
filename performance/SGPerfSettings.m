#import "SGPerfSettings.h"
#import "SGPerformance.h"
#import "SGLyricEffects.h"
#import "SGPerfABI.h"
#ifdef SG_PERFORMANCE_TEST
#import "../tests/PerformanceUIKitStubs.h"
#else
#import <UIKit/UIKit.h>
#endif

// Runtime interfaces verified in the official 1.3.0 binary. No older App/ source is linked.
@protocol SGPerfSettingsRow <NSObject>
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *symbol;
@property (nonatomic) BOOL defaultOn;
@property (nonatomic, copy) void (^changed)(BOOL on);
@property (nonatomic, copy) void (^action)(void);
@property (nonatomic, copy) NSString *(^value)(void);
@end

@protocol SGPerfSettingsSection <NSObject>
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *footer;
@property (nonatomic, copy) NSArray *rows;
@end

@protocol SGPerfSettingsPage <NSObject>
- (void)adopt:(NSArray *)sections;
@end

static Class sg_rootClass, sg_rowClass, sg_sectionClass;
static void (*sg_adopt)(id, SEL, NSArray *);
static char sg_creditKey;

static void adoptSections(id<SGPerfSettingsPage> page, SEL cmd, NSArray *sections) {
    // The root page has its own class; its title is translated. Its rebuild path calls adopt: too.
    if (!NSThread.isMainThread || ![page isKindOfClass:sg_rootClass] ||
        ![sections isKindOfClass:NSArray.class]) {
        sg_adopt(page, cmd, sections);
        return;
    }
    BOOL hasLightMode = NO, hasCredit = NO;
    for (id<SGPerfSettingsSection> section in sections) {
        if (![section isKindOfClass:sg_sectionClass] || ![section.rows isKindOfClass:NSArray.class]) {
            sg_adopt(page, cmd, sections);
            return;
        }
        for (id<SGPerfSettingsRow> row in section.rows) {
            if ([row isKindOfClass:sg_rowClass] && [row.key isEqualToString:SGPerformanceLightModeKey]) {
                hasLightMode = YES;
            }
            if (objc_getAssociatedObject(row, &sg_creditKey)) hasCredit = YES;
        }
    }
    if (hasLightMode && hasCredit) {
        sg_adopt(page, cmd, sections);
        return;
    }
    NSMutableArray *augmented = [sections mutableCopy];
    if (!hasLightMode) {
        id<SGPerfSettingsRow> row = [sg_rowClass new];
        row.title = @"Light mode";
        row.subtitle = @"Stop visualizer processing, pause animated covers and reduce transitions";
        row.key = SGPerformanceLightModeKey;
        row.defaultOn = NO;
        row.symbol = @"leaf";
        row.changed = ^(BOOL on) { SGSetLightMode(on); };
        id<SGPerfSettingsRow> automatic = [sg_rowClass new];
        automatic.title = @"Automatic Light mode";
        automatic.subtitle = @"Use Light mode for Low Power Mode or high temperature";
        automatic.key = SGPerformanceAutomaticLightModeKey;
        automatic.defaultOn = NO;
        automatic.symbol = @"sparkles";
        automatic.changed = ^(BOOL on) { SGSetAutomaticLightMode(on); };
        id<SGPerfSettingsRow> status = [sg_rowClass new];
        status.title = @"Status";
        status.value = ^NSString *{ return SGPerformanceLightModeStatus(); };
        id<SGPerfSettingsSection> section = [sg_sectionClass new];
        section.title = @"Performance";
        section.rows = @[row, automatic, status];
        section.footer = @"Manual Light mode stays on. Automatic mode restores effects after Low Power Mode ends and the phone cools down. Music controls and synchronized lyrics stay available.";
        [augmented addObject:section];
        // The effects module follows the saved preference. The native row saves it before this
        // callback; only a missing or different value is written here.
        id<SGPerfSettingsRow> effects = [sg_rowClass new];
        effects.title = @"Word effects";
        effects.subtitle = @"A soft tint, glow, lift and small hearts, snow or sparkles on matching words as they are sung";
        effects.key = SGLyricWordEffectsKey;
        effects.defaultOn = YES;
        effects.symbol = @"flame";
        effects.changed = ^(BOOL on) {
            NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
            if (![store objectForKey:SGLyricWordEffectsKey] || [store boolForKey:SGLyricWordEffectsKey] != on)
                [store setBool:on forKey:SGLyricWordEffectsKey];
        };
        id<SGPerfSettingsSection> lyrics = [sg_sectionClass new];
        lyrics.title = @"Lyrics";
        id<SGPerfSettingsRow> effectsStatus = [sg_rowClass new];
        effectsStatus.title = @"Status";
        effectsStatus.value = ^NSString *{ return SGPerformanceWordEffectsStatus(); };
        lyrics.rows = @[effects, effectsStatus];
        lyrics.footer = @"Needs word-synced lyrics for per-word timing. Light mode turns the effects off, and Reduce Motion keeps only the colors.";
        [augmented addObject:lyrics];
    }
    if (!hasCredit) {
        id<SGPerfSettingsRow> credit = [sg_rowClass new];
        credit.title = @"Modified by Yani";
        credit.subtitle = @"yaniminchev.eu";
        credit.symbol = @"globe";
        credit.action = ^{
            [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://yaniminchev.eu"]
                                              options:@{} completionHandler:nil];
        };
        objc_setAssociatedObject(credit, &sg_creditKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        id<SGPerfSettingsSection> attribution = [sg_sectionClass new];
        attribution.rows = @[credit];
        [augmented addObject:attribution];
    }
    sg_adopt(page, cmd, augmented);
}

// SGOnboardingController.finish is v16@0:8 at 0x14ed94 in the pinned core.
// Offer the choice before the original finish saves setup and potentially restarts.
static NSString *const sg_lightModeOfferedKey = @"spotifyglass.performance.lightModeOffered";
static char sg_offerPendingKey;
static void (*sg_finishSetup)(id, SEL);

static void finishSetup(UIViewController *controller, SEL cmd) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    if (!NSThread.isMainThread || [store boolForKey:sg_lightModeOfferedKey] ||
        [store objectForKey:SGPerformanceLightModeKey] || controller.presentedViewController ||
        !controller.viewIfLoaded.window) {
        // A second tap while our alert is open must not finish setup behind it.
        if (NSThread.isMainThread && objc_getAssociatedObject(controller, &sg_offerPendingKey)) return;
        sg_finishSetup(controller, cmd);
        return;
    }
    objc_setAssociatedObject(controller, &sg_offerPendingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Choose your visual experience"
        message:@"Light mode uses static song artwork and reduces visual effects to save power. Normal mode keeps animated effects. Music controls and synchronized lyrics work in both. You can change this later in Chroma Settings → Performance."
        preferredStyle:UIAlertControllerStyleAlert];
    __weak UIViewController *weakController = controller;
    void (^choose)(BOOL) = ^(BOOL lightMode) {
        UIViewController *owner = weakController;
        if (!owner) return;
        SGSetLightMode(lightMode);
        // Record even an explicit Normal choice; do not repeatedly ask on later setup.
        [store setBool:YES forKey:sg_lightModeOfferedKey];
        [owner dismissViewControllerAnimated:YES completion:^{
            objc_setAssociatedObject(owner, &sg_offerPendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            sg_finishSetup(owner, cmd);
        }];
    };
    [alert addAction:[UIAlertAction actionWithTitle:@"Use Light mode" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *action) { (void)action; choose(YES); }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Keep normal mode" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *action) { (void)action; choose(NO); }]];
    [controller presentViewController:alert animated:YES completion:nil];
}

static void installSetupOffer(void) {
    Class cls = NSClassFromString(@"SGOnboardingController");
    SEL finish = sel_registerName("finish");
    if (![cls isSubclassOfClass:UIViewController.class] || !SGPerfHasMethod(cls, finish, 'v', "")) return;
    sg_finishSetup = (void *)method_getImplementation(class_getInstanceMethod(cls, finish));
    SGPerfReplaceMethod(cls, finish, (IMP)finishSetup);
}

void SGInstallPerformanceSettings(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        installSetupOffer();
        Class pageClass = NSClassFromString(@"SGModPage");
        sg_rootClass = NSClassFromString(@"SGRootPage");
        sg_rowClass = NSClassFromString(@"SGModRow");
        sg_sectionClass = NSClassFromString(@"SGModSection");
        if (!SGPerfHasMethod(pageClass, @selector(adopt:), 'v', "@") ||
            ![sg_rootClass isSubclassOfClass:pageClass]) return;
        for (NSString *name in @[@"setTitle:", @"setSubtitle:", @"setKey:", @"setSymbol:", @"setChanged:", @"setAction:", @"setValue:"])
            if (!SGPerfHasMethod(sg_rowClass, NSSelectorFromString(name), 'v', "@")) return;
        if (!SGPerfHasMethod(sg_rowClass, @selector(setDefaultOn:), 'v', "B") ||
            !SGPerfHasMethod(sg_rowClass, @selector(key), '@', "")) return;
        for (NSString *name in @[@"setTitle:", @"setFooter:", @"setRows:"])
            if (!SGPerfHasMethod(sg_sectionClass, NSSelectorFromString(name), 'v', "@")) return;
        if (!SGPerfHasMethod(sg_sectionClass, @selector(rows), '@', "")) return;
        Method adopt = class_getInstanceMethod(pageClass, NSSelectorFromString(@"adopt:"));
        sg_adopt = (void (*)(id, SEL, NSArray *))method_getImplementation(adopt);
        SGPerfReplaceMethod(pageClass, NSSelectorFromString(@"adopt:"), (IMP)adoptSections);
    });
}
