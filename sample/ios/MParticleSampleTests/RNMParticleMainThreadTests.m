#import <XCTest/XCTest.h>
#import <objc/runtime.h>
#import "../../../ios/RNMParticle/RNMParticle.h"
#import "../../../ios/RNMParticle/RNMPRokt.h"
#import "../../../ios/RNMParticle/RNMPSDKImports.h"

@interface RNMParticle (MainThreadTests)
- (dispatch_queue_t)methodQueue;
- (void)setMethodQueue:(dispatch_queue_t)methodQueue;
- (void)logScreenEvent:(NSString *)screenName
            attributes:(NSDictionary *)attributes
     shouldUploadEvent:(BOOL)shouldUploadEvent;
@end

@interface RNMPRokt (MainThreadTests)
- (dispatch_queue_t)methodQueue;
@end

static void (^RNMPStubbedLogScreenHandler)(NSString *screenName, NSDictionary *eventInfo, BOOL shouldUploadEvent) = nil;

@interface MParticle (MainThreadTestStub)
- (void)rnmp_test_logScreen:(NSString *)screenName
                  eventInfo:(NSDictionary<NSString *, id> *)eventInfo
          shouldUploadEvent:(BOOL)shouldUploadEvent;
@end

@implementation MParticle (MainThreadTestStub)
- (void)rnmp_test_logScreen:(NSString *)screenName
                  eventInfo:(NSDictionary<NSString *, id> *)eventInfo
          shouldUploadEvent:(BOOL)shouldUploadEvent
{
    if (RNMPStubbedLogScreenHandler != nil) {
        RNMPStubbedLogScreenHandler(screenName, eventInfo, shouldUploadEvent);
    }
}
@end

@interface RNMParticleMainThreadTests : XCTestCase
@end

@implementation RNMParticleMainThreadTests

- (void)withStubbedLogScreen:(void (^)(NSString *screenName, NSDictionary *eventInfo, BOOL shouldUploadEvent))handler
                         run:(void (^)(void))block
{
    Method originalMethod = class_getInstanceMethod([MParticle class], @selector(logScreen:eventInfo:shouldUploadEvent:));
    Method stubMethod = class_getInstanceMethod([MParticle class], @selector(rnmp_test_logScreen:eventInfo:shouldUploadEvent:));
    XCTAssertNotEqual(originalMethod, NULL, @"Expected MParticle to implement -logScreen:eventInfo:shouldUploadEvent:");
    XCTAssertNotEqual(stubMethod, NULL, @"Expected stub method -rnmp_test_logScreen:eventInfo:shouldUploadEvent:");
    if (originalMethod == NULL || stubMethod == NULL) {
        return;
    }

    RNMPStubbedLogScreenHandler = [handler copy];
    method_exchangeImplementations(originalMethod, stubMethod);
    @try {
        block();
    } @finally {
        method_exchangeImplementations(originalMethod, stubMethod);
        RNMPStubbedLogScreenHandler = nil;
    }
}

- (void)testMethodQueueMatchesRNMPRoktMainQueue
{
    RNMParticle *mparticle = [[RNMParticle alloc] init];
    RNMPRokt *rokt = [[RNMPRokt alloc] init];

    XCTAssertEqual([mparticle methodQueue], dispatch_get_main_queue());
    XCTAssertEqual([mparticle methodQueue], [rokt methodQueue]);

    [mparticle setMethodQueue:dispatch_get_global_queue(QOS_CLASS_UTILITY, 0)];
    XCTAssertEqual([mparticle methodQueue], dispatch_get_main_queue());
}

- (void)testLogScreenEventFromBackgroundThreadHopsToMainThreadWithCopiedArguments
{
    XCTestExpectation *logged = [self expectationWithDescription:@"logScreen called on main thread"];
    __block BOOL ranOnMainThread = NO;
    __block NSString *capturedName = nil;
    __block NSDictionary *capturedInfo = nil;
    __block BOOL capturedShouldUpload = NO;

    [self withStubbedLogScreen:^(NSString *screenName, NSDictionary *eventInfo, BOOL shouldUploadEvent) {
        ranOnMainThread = [NSThread isMainThread];
        capturedName = screenName;
        capturedInfo = eventInfo;
        capturedShouldUpload = shouldUploadEvent;
        [logged fulfill];
    } run:^{
        RNMParticle *module = [[RNMParticle alloc] init];
        NSMutableString *screenName = [NSMutableString stringWithString:@"Checkout"];
        NSMutableString *screenViewId = [NSMutableString stringWithString:@"sv-123"];
        NSMutableDictionary *attributes = [NSMutableDictionary dictionaryWithDictionary:@{
            @"screen_view_id" : screenViewId,
            @"empty" : [NSNull null],
        }];

        // Hold the main thread until the background thread has called logScreenEvent:
        // and mutated every caller-owned input, so the main-queue block cannot run early.
        dispatch_semaphore_t mutated = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            [module logScreenEvent:screenName attributes:attributes shouldUploadEvent:YES];
            [screenName setString:@"Mutated"];
            [screenViewId setString:@"mutated-id"];
            attributes[@"screen_view_id"] = @"replaced";
            dispatch_semaphore_signal(mutated);
        });
        XCTAssertEqual(dispatch_semaphore_wait(mutated, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)), 0);

        [self waitForExpectations:@[ logged ] timeout:5.0];
    }];

    XCTAssertTrue(ranOnMainThread);
    XCTAssertEqualObjects(capturedName, @"Checkout");
    XCTAssertEqualObjects(capturedInfo, (@{ @"screen_view_id" : @"sv-123", @"empty" : @"" }));
    XCTAssertTrue(capturedShouldUpload);
}

- (void)testLogScreenEventAndRoktCallsPreserveOrderOnSharedMainQueue
{
    XCTestExpectation *roktRan = [self expectationWithDescription:@"rokt call ran after logScreen"];
    NSMutableArray<NSString *> *order = [NSMutableArray array];

    [self withStubbedLogScreen:^(__unused NSString *screenName, __unused NSDictionary *eventInfo, __unused BOOL shouldUploadEvent) {
        XCTAssertTrue([NSThread isMainThread]);
        [order addObject:@"logScreen"];
    } run:^{
        RNMParticle *mparticle = [[RNMParticle alloc] init];
        RNMPRokt *rokt = [[RNMPRokt alloc] init];

        // Enqueue both blocks while already on the main thread so both sit on the main
        // queue before either executes; a logScreenEvent that re-enqueued via dispatch_async
        // would run after the second block and fail this assertion.
        dispatch_async([mparticle methodQueue], ^{
            [mparticle logScreenEvent:@"Checkout" attributes:@{ @"step" : @"1" } shouldUploadEvent:NO];
        });
        dispatch_async([rokt methodQueue], ^{
            XCTAssertTrue([NSThread isMainThread]);
            [order addObject:@"selectPlacements"];
            [roktRan fulfill];
        });

        [self waitForExpectations:@[ roktRan ] timeout:5.0];
    }];

    XCTAssertEqualObjects(order, (@[ @"logScreen", @"selectPlacements" ]));
}

@end
