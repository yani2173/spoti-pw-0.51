#import <Foundation/Foundation.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
static NSString *const MPNowPlayingInfoPropertyElapsedPlaybackTime = @"elapsed";
static NSString *const MPNowPlayingInfoPropertyPlaybackRate = @"rate";
@interface MPNowPlayingInfoCenter : NSObject
@property(nonatomic, copy) NSDictionary *nowPlayingInfo;
@end
@implementation MPNowPlayingInfoCenter
@end
#define SG_LYRICS_REPAIR_TEST 1
#import "../performance/SGLyricsRepair.m"
#define CHECK(x) do { if (!(x)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #x); exit(1); } } while (0)
static int elapsedCalls;
static double elapsedResult;
static double elapsedFixture(id info, double reported, double now) {
    CHECK([info isKindOfClass:NSDictionary.class]);
    CHECK(now >= reported);
    elapsedCalls++;
    return elapsedResult;
}
int main(int argc, char **argv) {
    @autoreleasepool {
        CHECK(argc == 2);
        NSData *binary = [NSData dataWithContentsOfFile:@(argv[1])];
        CHECK(binary.length > 0x1180000);
        // Load original header/text/data, with zero-filled BSS, but do not execute
        // the iOS core on macOS. Objective-C selector relocation is simulated.
        void *fixture = calloc(1, 0x1354000);
        CHECK(fixture);
        memcpy(fixture, binary.bytes, 0x1180000);
        CHECK(verifiedImage(fixture));
        ((unsigned char *)fixture)[bytesReturn] ^= 1;
        CHECK(!verifiedImage(fixture));
        ((unsigned char *)fixture)[bytesReturn] ^= 1;
        struct mach_header_64 *header = fixture;
        uint32_t cpu = header->cputype;
        header->cputype = CPU_TYPE_X86_64;
        CHECK(!verifiedImage(fixture));
        header->cputype = cpu;
        SEL originals[] = {@selector(bytes), @selector(setNowPlayingInfo:)};
        for (int i = 0; i < 2; i++) *(SEL *)((uintptr_t)fixture + selectorOffsets[i]) = originals[i];
        *(SEL *)((uintptr_t)fixture + selectorOffsets[0]) = @selector(length);
        CHECK(!bindLyricsSelectors(fixture));
        *(SEL *)((uintptr_t)fixture + selectorOffsets[0]) = originals[0];
        IMP bytesBefore = class_getMethodImplementation(NSData.class, @selector(bytes));
        IMP restoreBefore = class_getMethodImplementation(MPNowPlayingInfoCenter.class, originals[1]);
        CHECK(bindLyricsSelectors(fixture));
        CHECK(!bindLyricsSelectors(fixture)); // Idempotent: never wrap our own aliases.
        CHECK(bytesBefore == class_getMethodImplementation(NSData.class, originals[0]));
        CHECK(restoreBefore == class_getMethodImplementation(MPNowPlayingInfoCenter.class, originals[1]));
        for (int i = 0; i < 2; i++) CHECK(!sel_isEqual(*(SEL *)(coreBase + selectorOffsets[i]), originals[i]));

        for (NSString *prefix in @[@"", @" ", @"\n", @"\r\n\t "]) {
            NSData *data = [[prefix stringByAppendingString:@"{\"lyrics\":{\"syncType\":\"UNSYNCED\",\"lines\":null}}"] dataUsingEncoding:NSUTF8StringEncoding];
            const void *original = data.bytes;
            CHECK(*(const char *)bytesForCaller(data, original, coreBase + bytesReturn) == '{');
            CHECK(bytesForCaller(data, original, 0) == original);
            CHECK(data.bytes == original);
            NSError *error = nil;
            id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:&error];
            CHECK(parsed && !error);
            // The installed alias forwards unrecognized call sites unchanged.
            SEL byteAlias = *(SEL *)(coreBase + selectorOffsets[0]);
            CHECK(((const void *(*)(id, SEL))objc_msgSend)(data, byteAlias) == original);
        }
        for (NSData *data in @[[NSData data], [@" \t\n" dataUsingEncoding:4], [@"\n\001abc" dataUsingEncoding:4], [@"[1]" dataUsingEncoding:4]])
            CHECK(bytesForCaller(data, data.bytes, coreBase + bytesReturn) == data.bytes);

        originalElapsed = elapsedFixture;
        NSObject *lock = [NSObject new];
        *(void **)(coreBase + lockOffset) = (__bridge void *)lock;
        NSDictionary *info = @{ @"elapsed": @20, @"rate": @1, @"title": @"song", @"artist": @"artist" };
        *(void **)(coreBase + infoOffset) = (__bridge void *)info;
        double reported = CFAbsoluteTimeGetCurrent() - 10;
        memcpy((void *)(coreBase + reportedOffset), &reported, sizeof(reported));
        elapsedResult = 30;
        id restored = restoreForCaller(info, coreBase + restoreReturn);
        CHECK([restored[@"elapsed"] doubleValue] == 30 && elapsedCalls == 1);
        CHECK([restored[@"artist"] isEqual:info[@"artist"]] && [info[@"elapsed"] doubleValue] == 20);
        CHECK(restoreForCaller(info, 0) == info && elapsedCalls == 1);
        for (NSNumber *position in @[@5, @20, @42]) { // Seek backwards, pause, forward clock.
            elapsedResult = position.doubleValue;
            CHECK([restoreForCaller(info, coreBase + restoreReturn)[@"elapsed"] isEqual:position]);
        }
        elapsedResult = NAN;
        CHECK(restoreForCaller(info, coreBase + restoreReturn) == info);
        elapsedResult = -1;
        CHECK(restoreForCaller(info, coreBase + restoreReturn) == info);
        *(void **)(coreBase + infoOffset) = NULL; // New track/snapshot: no mixing clocks.
        int calls = elapsedCalls;
        CHECK(restoreForCaller(info, coreBase + restoreReturn) == info && calls == elapsedCalls);
        MPNowPlayingInfoCenter *center = [MPNowPlayingInfoCenter new];
        SEL restoreAlias = *(SEL *)(coreBase + selectorOffsets[1]);
        ((void (*)(id, SEL, id))objc_msgSend)(center, restoreAlias, info);
        CHECK([center.nowPlayingInfo isEqual:info]);
        free(fixture);
        puts("Lyrics format check, scoped forwarding, original-image guards and restore regressions passed");
    }
    return 0;
}
