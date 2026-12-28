#import <XCTest/XCTest.h>
#import <React/RCTUtils.h>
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
- (void)reportWrapperRoute:(NSString *)screenName
                  routeKey:(NSString *)routeKey
                attributes:(NSDictionary *)attributes;
@end

@interface RNMPRokt (MainThreadTests)
- (dispatch_queue_t)methodQueue;
@end

static void (^RNMPStubbedLogScreenHandler)(NSString *screenName, NSDictionary *eventInfo, BOOL shouldUploadEvent) = nil;
static void (^RNMPStubbedReportWrapperRouteHandler)(NSString *screenName, NSString *routeKey, NSDictionary *attributes, UIViewController *hostController) = nil;

@interface MParticle (MainThreadTestStub)
- (void)rnmp_test_logScreen:(NSString *)screenName
                  eventInfo:(NSDictionary<NSString *, id> *)eventInfo
          shouldUploadEvent:(BOOL)shouldUploadEvent;
- (void)rnmp_test_reportWrapperRoute:(NSString *)screenName
                            routeKey:(NSString *)routeKey
                          attributes:(NSDictionary<NSString *, id> *)attributes
                      hostController:(UIViewController *)hostController;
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

- (void)rnmp_test_reportWrapperRoute:(NSString *)screenName
                            routeKey:(NSString *)routeKey
                          attributes:(NSDictionary<NSString *, id> *)attributes
                      hostController:(UIViewController *)hostController
{
    if (RNMPStubbedReportWrapperRouteHandler != nil) {
        RNMPStubbedReportWrapperRouteHandler(screenName, routeKey, attributes, hostController);
    }
}
@end

@interface RNSScreenTestDismissing : UIViewController
@end

@implementation RNSScreenTestDismissing
- (BOOL)isBeingDismissed
{
    return YES;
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

- (void)testReportWrapperRouteHopsToMainThreadOrNoOpsSafelyOnOlderSDK
{
    SEL nativeSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    Method originalMethod = class_getInstanceMethod([MParticle class], nativeSelector);
    NSString *sdkVersion = [[MParticle sharedInstance] version];
    BOOL expectsWrapperRouteSPI =
        sdkVersion.length > 0 && [sdkVersion compare:@"9.11.0" options:NSNumericSearch] != NSOrderedAscending;
    if (expectsWrapperRouteSPI) {
        XCTAssertNotEqual(
            originalMethod,
            NULL,
            @"mParticle Apple SDK %@ must expose mp_reportWrapperRoute:routeKey:attributes:hostController:",
            sdkVersion
        );
    }
    if (originalMethod == NULL) {
        // CocoaPods 9.7.6 leg: selector is absent; verify safe no-op without crashing.
        RNMParticle *module = [[RNMParticle alloc] init];
        [module reportWrapperRoute:@"Checkout" routeKey:@"Checkout-1" attributes:@{ @"step" : @"1" }];
        return;
    }

    Method stubMethod = class_getInstanceMethod([MParticle class], @selector(rnmp_test_reportWrapperRoute:routeKey:attributes:hostController:));
    XCTAssertNotEqual(stubMethod, NULL);
    if (stubMethod == NULL) {
        return;
    }

    XCTestExpectation *reported = [self expectationWithDescription:@"mp_reportWrapperRoute called on main thread"];
    __block BOOL ranOnMainThread = NO;
    __block NSString *capturedName = nil;
    __block NSString *capturedRouteKey = nil;
    __block NSDictionary *capturedAttributes = nil;
    __block UIViewController *capturedHost = nil;

    RNMPStubbedReportWrapperRouteHandler = ^(NSString *screenName, NSString *routeKey, NSDictionary *attributes, UIViewController *hostController) {
        ranOnMainThread = [NSThread isMainThread];
        capturedName = screenName;
        capturedRouteKey = routeKey;
        capturedAttributes = attributes;
        capturedHost = hostController;
        [reported fulfill];
    };
    method_exchangeImplementations(originalMethod, stubMethod);
    @try {
        RNMParticle *module = [[RNMParticle alloc] init];
        NSMutableString *screenName = [NSMutableString stringWithString:@"Checkout"];
        NSMutableString *routeKey = [NSMutableString stringWithString:@"Checkout-42"];
        NSMutableDictionary *attributes = [NSMutableDictionary dictionaryWithDictionary:@{
            @"step" : @"1",
            @"empty" : [NSNull null],
        }];

        dispatch_semaphore_t mutated = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            [module reportWrapperRoute:screenName routeKey:routeKey attributes:attributes];
            [screenName setString:@"Mutated"];
            [routeKey setString:@"Mutated-99"];
            attributes[@"step"] = @"9";
            dispatch_semaphore_signal(mutated);
        });
        XCTAssertEqual(dispatch_semaphore_wait(mutated, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)), 0);

        [self waitForExpectations:@[ reported ] timeout:5.0];
    } @finally {
        method_exchangeImplementations(originalMethod, stubMethod);
        RNMPStubbedReportWrapperRouteHandler = nil;
    }

    XCTAssertTrue(ranOnMainThread);
    XCTAssertEqualObjects(capturedName, @"Checkout");
    XCTAssertEqualObjects(capturedRouteKey, @"Checkout-42");
    XCTAssertEqualObjects(capturedAttributes, (@{ @"step" : @"1", @"empty" : @"" }));
    XCTAssertNotNil(capturedHost);
}

- (UIWindow *)makeTestKeyWindowWithRootViewController:(UIViewController *)rootVC
                                    previousKeyWindow:(UIWindow **)previousKeyWindow
{
    UIWindow *existing = RCTKeyWindow();
    if (previousKeyWindow != NULL) {
        *previousKeyWindow = existing;
    }
    UIWindow *testWindow = nil;
    if (@available(iOS 13.0, tvOS 13.0, *)) {
        UIWindowScene *scene = existing.windowScene;
        if (scene == nil) {
            for (UIScene *connectedScene in [UIApplication sharedApplication].connectedScenes) {
                if ([connectedScene isKindOfClass:[UIWindowScene class]] &&
                    connectedScene.activationState == UISceneActivationStateForegroundActive) {
                    scene = (UIWindowScene *)connectedScene;
                    break;
                }
            }
        }
        if (scene != nil) {
            testWindow = [[UIWindow alloc] initWithWindowScene:scene];
        }
    }
    if (testWindow == nil) {
        testWindow = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    }
    testWindow.windowLevel = UIWindowLevelNormal;
    testWindow.rootViewController = rootVC;
    [testWindow makeKeyAndVisible];
    if (existing != nil && existing != testWindow) {
        BOOL previousWasHidden = existing.hidden;
        existing.hidden = YES;
        objc_setAssociatedObject(testWindow, @selector(makeTestKeyWindowWithRootViewController:previousKeyWindow:), existing, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(testWindow, @selector(tearDownTestWindow:previousKeyWindow:), @(previousWasHidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return testWindow;
}

- (void)tearDownTestWindow:(UIWindow *)testWindow previousKeyWindow:(UIWindow *)previousKeyWindow
{
    UIWindow *hiddenWindow = objc_getAssociatedObject(testWindow, @selector(makeTestKeyWindowWithRootViewController:previousKeyWindow:));
    NSNumber *previousWasHidden = objc_getAssociatedObject(testWindow, @selector(tearDownTestWindow:previousKeyWindow:));
    objc_setAssociatedObject(testWindow, @selector(makeTestKeyWindowWithRootViewController:previousKeyWindow:), nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(testWindow, @selector(tearDownTestWindow:previousKeyWindow:), nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    BOOL shouldRestoreVisible = previousWasHidden == nil || !previousWasHidden.boolValue;
    if (hiddenWindow != nil && hiddenWindow != testWindow) {
        hiddenWindow.hidden = !shouldRestoreVisible;
    }
    if (previousKeyWindow != nil && previousKeyWindow != testWindow && shouldRestoreVisible) {
        previousKeyWindow.hidden = NO;
        [previousKeyWindow makeKeyWindow];
    }
    testWindow.hidden = YES;
    testWindow.rootViewController = nil;
}

- (UIViewController *)captureReportWrapperRouteHostWithOriginalMethod:(Method)originalMethod
                                                           stubMethod:(Method)stubMethod
                                                             routeKey:(NSString *)routeKey
{
    return [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                      stubMethod:stubMethod
                                                        routeKey:routeKey
                                                       callCount:NULL];
}

- (UIViewController *)captureReportWrapperRouteHostWithOriginalMethod:(Method)originalMethod
                                                           stubMethod:(Method)stubMethod
                                                             routeKey:(NSString *)routeKey
                                                            callCount:(NSInteger * _Nullable)callCount
{
    __block UIViewController *capturedHost = nil;
    __block NSInteger invocations = 0;
    RNMPStubbedReportWrapperRouteHandler = ^(__unused NSString *screenName, __unused NSString *key, __unused NSDictionary *attributes, UIViewController *hostController) {
        invocations += 1;
        capturedHost = hostController;
    };
    method_exchangeImplementations(originalMethod, stubMethod);
    @try {
        RNMParticle *module = [[RNMParticle alloc] init];
        [module reportWrapperRoute:@"Checkout" routeKey:routeKey attributes:nil];
    } @finally {
        method_exchangeImplementations(originalMethod, stubMethod);
        RNMPStubbedReportWrapperRouteHandler = nil;
    }
    if (callCount != NULL) {
        *callCount = invocations;
    }
    return capturedHost;
}

- (UIViewController *)makeReactScreenControllerWithClassName:(const char *)className
{
    Class screenClass = NSClassFromString([NSString stringWithUTF8String:className]);
    if (screenClass == Nil) {
        screenClass = objc_allocateClassPair([UIViewController class], className, 0);
        if (screenClass != Nil) {
            objc_registerClassPair(screenClass);
        }
    }
    XCTAssertNotEqual(screenClass, Nil);
    return screenClass != Nil ? [[screenClass alloc] init] : nil;
}

- (void)testReportWrapperRouteUsesReactRootControllerWhenSheetIsPresented
{
    SEL nativeSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    Method originalMethod = class_getInstanceMethod([MParticle class], nativeSelector);
    if (originalMethod == NULL) {
        // CocoaPods 9.7.6 leg: selector is absent; nothing to assert against the native SPI.
        return;
    }
    Method stubMethod = class_getInstanceMethod([MParticle class], @selector(rnmp_test_reportWrapperRoute:routeKey:attributes:hostController:));
    XCTAssertNotEqual(stubMethod, NULL);
    if (stubMethod == NULL) {
        return;
    }

    UIViewController *rootVC = [self makeReactScreenControllerWithClassName:"RNSScreenTestRoot"];
    if (rootVC == nil) {
        return;
    }
    UIWindow *previousKeyWindow = nil;
    UIWindow *testWindow = [self makeTestKeyWindowWithRootViewController:rootVC previousKeyWindow:&previousKeyWindow];
    UIViewController *sheetVC = [[UIViewController alloc] init];
    UIViewController *capturedHost = nil;
    @try {
        XCTestExpectation *presented = [self expectationWithDescription:@"sheet presented"];
        [rootVC presentViewController:sheetVC animated:NO completion:^{
            [presented fulfill];
        }];
        [self waitForExpectations:@[ presented ] timeout:5.0];
        XCTAssertEqual(RCTPresentedViewController(), sheetVC);

        capturedHost = [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                                  stubMethod:stubMethod
                                                                    routeKey:@"Checkout-Sheet"];

        XCTestExpectation *dismissed = [self expectationWithDescription:@"sheet dismissed"];
        [rootVC dismissViewControllerAnimated:NO completion:^{
            [dismissed fulfill];
        }];
        [self waitForExpectations:@[ dismissed ] timeout:5.0];
    } @finally {
        [self tearDownTestWindow:testWindow previousKeyWindow:previousKeyWindow];
    }

    XCTAssertNotNil(capturedHost);
    XCTAssertNotEqual(capturedHost, sheetVC);
    XCTAssertEqual(capturedHost, rootVC);
}

- (void)testReportWrapperRouteUsesReactModalControllerAndIgnoresNativeSheetAboveIt
{
    SEL nativeSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    Method originalMethod = class_getInstanceMethod([MParticle class], nativeSelector);
    if (originalMethod == NULL) {
        // CocoaPods 9.7.6 leg: selector is absent; nothing to assert against the native SPI.
        return;
    }
    Method stubMethod = class_getInstanceMethod([MParticle class], @selector(rnmp_test_reportWrapperRoute:routeKey:attributes:hostController:));
    XCTAssertNotEqual(stubMethod, NULL);
    if (stubMethod == NULL) {
        return;
    }

    UIViewController *rootVC = [self makeReactScreenControllerWithClassName:"RNSScreenTestRoot"];
    UIViewController *rnModalScreen = [self makeReactScreenControllerWithClassName:"RNSScreenTestModal"];
    if (rootVC == nil || rnModalScreen == nil) {
        return;
    }
    UIWindow *previousKeyWindow = nil;
    UIWindow *testWindow = [self makeTestKeyWindowWithRootViewController:rootVC previousKeyWindow:&previousKeyWindow];
    UINavigationController *modalNav = [[UINavigationController alloc] initWithRootViewController:rnModalScreen];
    UIViewController *nativeSheet = [[UIViewController alloc] init];
    UIViewController *capturedModalHost = nil;
    UIViewController *capturedUnderSheetHost = nil;
    @try {
        XCTestExpectation *modalPresented = [self expectationWithDescription:@"RN modal presented"];
        [rootVC presentViewController:modalNav animated:NO completion:^{
            [modalPresented fulfill];
        }];
        [self waitForExpectations:@[ modalPresented ] timeout:5.0];

        capturedModalHost = [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                                       stubMethod:stubMethod
                                                                         routeKey:@"Checkout-Modal"];

        XCTestExpectation *sheetPresented = [self expectationWithDescription:@"native sheet presented over RN modal"];
        [modalNav presentViewController:nativeSheet animated:NO completion:^{
            [sheetPresented fulfill];
        }];
        [self waitForExpectations:@[ sheetPresented ] timeout:5.0];

        capturedUnderSheetHost = [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                                            stubMethod:stubMethod
                                                                              routeKey:@"Checkout-Modal-Sheet"];

        XCTestExpectation *dismissed = [self expectationWithDescription:@"modals dismissed"];
        [rootVC dismissViewControllerAnimated:NO completion:^{
            [dismissed fulfill];
        }];
        [self waitForExpectations:@[ dismissed ] timeout:5.0];
    } @finally {
        [self tearDownTestWindow:testWindow previousKeyWindow:previousKeyWindow];
    }

    XCTAssertEqual(capturedModalHost, rnModalScreen);
    XCTAssertNotEqual(capturedUnderSheetHost, nativeSheet);
    XCTAssertEqual(capturedUnderSheetHost, rnModalScreen);
}

- (void)testReportWrapperRouteSkipsNativeRootAndKeepsStableHostAcrossPushes
{
    SEL nativeSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    Method originalMethod = class_getInstanceMethod([MParticle class], nativeSelector);
    if (originalMethod == NULL) {
        // CocoaPods 9.7.6 leg: selector is absent; nothing to assert against the native SPI.
        return;
    }
    Method stubMethod = class_getInstanceMethod([MParticle class], @selector(rnmp_test_reportWrapperRoute:routeKey:attributes:hostController:));
    XCTAssertNotEqual(stubMethod, NULL);
    if (stubMethod == NULL) {
        return;
    }

    UIViewController *nativeRoot = [[UIViewController alloc] init];
    UIViewController *nativeNavRoot = [[UIViewController alloc] init];
    UIViewController *brownfieldRN = [self makeReactScreenControllerWithClassName:"RNSScreenTestRoot"];
    UIViewController *brownfieldPushedNative = [[UIViewController alloc] init];
    UIViewController *rnRoot = [self makeReactScreenControllerWithClassName:"RNSScreenTestRoot"];
    UIViewController *rnPushed = [self makeReactScreenControllerWithClassName:"RNSScreenTestPushed"];
    UIViewController *rnPushedNative = [[UIViewController alloc] init];
    if (brownfieldRN == nil || rnRoot == nil || rnPushed == nil) {
        return;
    }

    UIWindow *previousKeyWindow = nil;
    UIWindow *testWindow = [self makeTestKeyWindowWithRootViewController:nativeRoot previousKeyWindow:&previousKeyWindow];
    UIViewController *capturedNativeRootHost = nil;
    UIViewController *capturedNativeNavHost = nil;
    UIViewController *capturedAfterRNPushHost = nil;
    UIViewController *capturedAfterNativePushHost = nil;
    NSInteger nativeRootCalls = -1;
    NSInteger nativeNavCalls = -1;
    NSInteger rnPushCalls = -1;
    NSInteger rnNativePushCalls = -1;
    @try {
        capturedNativeRootHost = [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                                            stubMethod:stubMethod
                                                                              routeKey:@"Native-Root"
                                                                             callCount:&nativeRootCalls];

        UINavigationController *brownfieldNav = [[UINavigationController alloc] initWithRootViewController:nativeNavRoot];
        [brownfieldNav pushViewController:brownfieldRN animated:NO];
        [brownfieldNav pushViewController:brownfieldPushedNative animated:NO];
        testWindow.rootViewController = brownfieldNav;
        capturedNativeNavHost = [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                                           stubMethod:stubMethod
                                                                             routeKey:@"Brownfield-Native"
                                                                            callCount:&nativeNavCalls];

        UINavigationController *rnNav = [[UINavigationController alloc] initWithRootViewController:rnRoot];
        testWindow.rootViewController = rnNav;
        [rnNav pushViewController:rnPushed animated:NO];
        capturedAfterRNPushHost = [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                                             stubMethod:stubMethod
                                                                               routeKey:@"RN-Push"
                                                                              callCount:&rnPushCalls];

        [rnNav pushViewController:rnPushedNative animated:NO];
        capturedAfterNativePushHost = [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                                                 stubMethod:stubMethod
                                                                                   routeKey:@"RN-Native-Push"
                                                                                  callCount:&rnNativePushCalls];
    } @finally {
        [self tearDownTestWindow:testWindow previousKeyWindow:previousKeyWindow];
    }

    XCTAssertEqual(nativeRootCalls, 0);
    XCTAssertNil(capturedNativeRootHost);
    XCTAssertEqual(nativeNavCalls, 0);
    XCTAssertNil(capturedNativeNavHost);
    XCTAssertEqual(rnPushCalls, 1);
    XCTAssertEqual(capturedAfterRNPushHost, rnPushed);
    XCTAssertEqual(rnNativePushCalls, 1);
    XCTAssertEqual(capturedAfterNativePushHost, rnRoot);
}

- (void)testReportWrapperRouteResolvesTabBarAndVisibleContainerChildren
{
    SEL nativeSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    Method originalMethod = class_getInstanceMethod([MParticle class], nativeSelector);
    if (originalMethod == NULL) {
        // CocoaPods 9.7.6 leg: selector is absent; nothing to assert against the native SPI.
        return;
    }
    Method stubMethod = class_getInstanceMethod([MParticle class], @selector(rnmp_test_reportWrapperRoute:routeKey:attributes:hostController:));
    XCTAssertNotEqual(stubMethod, NULL);
    if (stubMethod == NULL) {
        return;
    }

    UIViewController *tabRNRoot = [self makeReactScreenControllerWithClassName:"RNSScreenTestTabRoot"];
    UIViewController *tabRNPushed = [self makeReactScreenControllerWithClassName:"RNSScreenTestTabPushed"];
    UIViewController *nativeTab = [[UIViewController alloc] init];
    UIViewController *hiddenReactChild = [self makeReactScreenControllerWithClassName:"RNSScreenTestHiddenChild"];
    UIViewController *visibleReactChild = [self makeReactScreenControllerWithClassName:"RNSScreenTestVisibleChild"];
    UIViewController *nativeChild = [[UIViewController alloc] init];
    if (tabRNRoot == nil || tabRNPushed == nil || hiddenReactChild == nil || visibleReactChild == nil) {
        return;
    }

    UINavigationController *tabNav = [[UINavigationController alloc] initWithRootViewController:tabRNRoot];
    [tabNav pushViewController:tabRNPushed animated:NO];
    UITabBarController *tabBar = [[UITabBarController alloc] init];
    tabBar.viewControllers = @[ tabNav, nativeTab ];
    tabBar.selectedIndex = 0;

    UIWindow *previousKeyWindow = nil;
    UIWindow *testWindow = [self makeTestKeyWindowWithRootViewController:tabBar previousKeyWindow:&previousKeyWindow];
    UIViewController *capturedSelectedRNTabHost = nil;
    UIViewController *capturedSelectedNativeTabHost = nil;
    UIViewController *capturedHiddenChildContainerHost = nil;
    UIViewController *capturedVisibleChildContainerHost = nil;
    NSInteger rnTabCalls = -1;
    NSInteger nativeTabCalls = -1;
    NSInteger hiddenChildCalls = -1;
    NSInteger visibleChildCalls = -1;
    @try {
        capturedSelectedRNTabHost = [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                                               stubMethod:stubMethod
                                                                                 routeKey:@"Tab-RN"
                                                                                callCount:&rnTabCalls];

        tabBar.selectedIndex = 1;
        capturedSelectedNativeTabHost = [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                                                   stubMethod:stubMethod
                                                                                     routeKey:@"Tab-Native"
                                                                                    callCount:&nativeTabCalls];

        UIViewController *hiddenContainer = [[UIViewController alloc] init];
        [hiddenContainer addChildViewController:hiddenReactChild];
        hiddenReactChild.view.hidden = YES;
        [hiddenContainer.view addSubview:hiddenReactChild.view];
        [hiddenReactChild didMoveToParentViewController:hiddenContainer];
        [hiddenContainer addChildViewController:nativeChild];
        [hiddenContainer.view addSubview:nativeChild.view];
        [nativeChild didMoveToParentViewController:hiddenContainer];
        testWindow.rootViewController = hiddenContainer;
        capturedHiddenChildContainerHost = [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                                                      stubMethod:stubMethod
                                                                                        routeKey:@"Container-Hidden"
                                                                                       callCount:&hiddenChildCalls];

        UIViewController *visibleContainer = [[UIViewController alloc] init];
        [visibleContainer addChildViewController:visibleReactChild];
        [visibleContainer.view addSubview:visibleReactChild.view];
        [visibleReactChild didMoveToParentViewController:visibleContainer];
        testWindow.rootViewController = visibleContainer;
        capturedVisibleChildContainerHost = [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                                                       stubMethod:stubMethod
                                                                                         routeKey:@"Container-Visible"
                                                                                        callCount:&visibleChildCalls];
    } @finally {
        [self tearDownTestWindow:testWindow previousKeyWindow:previousKeyWindow];
    }

    XCTAssertEqual(rnTabCalls, 1);
    XCTAssertEqual(capturedSelectedRNTabHost, tabRNPushed);
    XCTAssertEqual(nativeTabCalls, 0);
    XCTAssertNil(capturedSelectedNativeTabHost);
    XCTAssertEqual(hiddenChildCalls, 0);
    XCTAssertNil(capturedHiddenChildContainerHost);
    XCTAssertEqual(visibleChildCalls, 1);
    XCTAssertEqual(capturedVisibleChildContainerHost, visibleReactChild);
}

- (void)testReportWrapperRouteFallsBackWhenOverlayWindowIsKey
{
    SEL nativeSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    Method originalMethod = class_getInstanceMethod([MParticle class], nativeSelector);
    if (originalMethod == NULL) {
        // CocoaPods 9.7.6 leg: selector is absent; nothing to assert against the native SPI.
        return;
    }
    Method stubMethod = class_getInstanceMethod([MParticle class], @selector(rnmp_test_reportWrapperRoute:routeKey:attributes:hostController:));
    XCTAssertNotEqual(stubMethod, NULL);
    if (stubMethod == NULL) {
        return;
    }

    UIViewController *rnRoot = [self makeReactScreenControllerWithClassName:"RNSScreenTestRoot"];
    UIViewController *overlayRoot = [[UIViewController alloc] init];
    UIViewController *nativeSheet = [[UIViewController alloc] init];
    UIViewController *reactOverSheet = [self makeReactScreenControllerWithClassName:"RNSScreenTestOverSheet"];
    if (rnRoot == nil || reactOverSheet == nil) {
        return;
    }

    UIWindow *previousKeyWindow = nil;
    UIWindow *reactWindow = [self makeTestKeyWindowWithRootViewController:rnRoot previousKeyWindow:&previousKeyWindow];
    UIWindow *overlayWindow = nil;
    if (@available(iOS 13.0, tvOS 13.0, *)) {
        if (reactWindow.windowScene != nil) {
            overlayWindow = [[UIWindow alloc] initWithWindowScene:reactWindow.windowScene];
        }
    }
    if (overlayWindow == nil) {
        overlayWindow = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    }
    overlayWindow.rootViewController = overlayRoot;

    UIViewController *capturedNormalOverlayHost = nil;
    UIViewController *capturedAlertOverlayHost = nil;
    UIViewController *capturedOverlayWithSheetHost = nil;
    NSInteger normalOverlayCalls = -1;
    NSInteger alertOverlayCalls = -1;
    NSInteger overlayWithSheetCalls = -1;
    @try {
        overlayWindow.windowLevel = UIWindowLevelNormal;
        [overlayWindow makeKeyAndVisible];
        XCTAssertEqual(RCTKeyWindow(), overlayWindow);
        capturedNormalOverlayHost = [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                                               stubMethod:stubMethod
                                                                                 routeKey:@"Overlay-Normal"
                                                                                callCount:&normalOverlayCalls];

        overlayWindow.windowLevel = UIWindowLevelAlert;
        XCTAssertTrue(overlayWindow.isKeyWindow);
        capturedAlertOverlayHost = [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                                              stubMethod:stubMethod
                                                                                routeKey:@"Overlay-Alert"
                                                                               callCount:&alertOverlayCalls];

        XCTestExpectation *sheetPresented = [self expectationWithDescription:@"native sheet presented on React window"];
        [rnRoot presentViewController:nativeSheet animated:NO completion:^{
            [sheetPresented fulfill];
        }];
        [self waitForExpectations:@[ sheetPresented ] timeout:5.0];

        XCTestExpectation *overSheetPresented = [self expectationWithDescription:@"React modal presented above native sheet"];
        [nativeSheet presentViewController:reactOverSheet animated:NO completion:^{
            [overSheetPresented fulfill];
        }];
        [self waitForExpectations:@[ overSheetPresented ] timeout:5.0];

        XCTAssertTrue(overlayWindow.isKeyWindow);
        capturedOverlayWithSheetHost = [self captureReportWrapperRouteHostWithOriginalMethod:originalMethod
                                                                                  stubMethod:stubMethod
                                                                                    routeKey:@"Overlay-Alert-Sheet"
                                                                                   callCount:&overlayWithSheetCalls];

        XCTestExpectation *dismissed = [self expectationWithDescription:@"native sheet dismissed"];
        [rnRoot dismissViewControllerAnimated:NO completion:^{
            [dismissed fulfill];
        }];
        [self waitForExpectations:@[ dismissed ] timeout:5.0];
    } @finally {
        overlayWindow.hidden = YES;
        overlayWindow.rootViewController = nil;
        [self tearDownTestWindow:reactWindow previousKeyWindow:previousKeyWindow];
    }

    XCTAssertEqual(normalOverlayCalls, 1);
    XCTAssertEqual(capturedNormalOverlayHost, rnRoot);
    XCTAssertEqual(alertOverlayCalls, 1);
    XCTAssertEqual(capturedAlertOverlayHost, rnRoot);
    XCTAssertEqual(overlayWithSheetCalls, 1);
    XCTAssertNotEqual(capturedOverlayWithSheetHost, nativeSheet);
    XCTAssertNotEqual(capturedOverlayWithSheetHost, reactOverSheet);
    XCTAssertEqual(capturedOverlayWithSheetHost, rnRoot);
}

- (void)testRNMPRoktExposesLegacyFiveArgAndKeyedSixArgSelectors
{
    XCTAssertTrue([RNMPRokt instancesRespondToSelector:NSSelectorFromString(@"selectPlacements:attributes:placeholders:roktConfig:fontFilesMap:")]);
    XCTAssertTrue([RNMPRokt instancesRespondToSelector:NSSelectorFromString(@"selectPlacementsForWrapperRoute:attributes:placeholders:roktConfig:fontFilesMap:routeKey:")]);
}

- (void)testReportWrapperRouteSkipsBlankScreenNameWithoutCallingNative
{
    SEL nativeSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    Method originalMethod = class_getInstanceMethod([MParticle class], nativeSelector);
    if (originalMethod == NULL) {
        RNMParticle *module = [[RNMParticle alloc] init];
        [module reportWrapperRoute:@"   " routeKey:@"Key-1" attributes:nil];
        return;
    }
    Method stubMethod = class_getInstanceMethod([MParticle class], @selector(rnmp_test_reportWrapperRoute:routeKey:attributes:hostController:));
    XCTAssertNotEqual(stubMethod, NULL);
    if (stubMethod == NULL) {
        return;
    }

    UIViewController *rnRoot = [self makeReactScreenControllerWithClassName:"RNSScreenTestRoot"];
    if (rnRoot == nil) {
        return;
    }
    UIWindow *previousKeyWindow = nil;
    UIWindow *testWindow = [self makeTestKeyWindowWithRootViewController:rnRoot previousKeyWindow:&previousKeyWindow];
    __block NSInteger invocations = 0;
    RNMPStubbedReportWrapperRouteHandler = ^(__unused NSString *screenName, __unused NSString *routeKey, __unused NSDictionary *attributes, __unused UIViewController *hostController) {
        invocations += 1;
    };
    method_exchangeImplementations(originalMethod, stubMethod);
    @try {
        RNMParticle *module = [[RNMParticle alloc] init];
        [module reportWrapperRoute:@"   " routeKey:@"Key-1" attributes:nil];
        [module reportWrapperRoute:@"" routeKey:@"Key-2" attributes:nil];
        [module reportWrapperRoute:nil routeKey:@"Key-3" attributes:nil];
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        XCTAssertEqual(invocations, 0);

        [module reportWrapperRoute:@"Checkout" routeKey:@"Key-4" attributes:nil];
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    } @finally {
        method_exchangeImplementations(originalMethod, stubMethod);
        RNMPStubbedReportWrapperRouteHandler = nil;
        [self tearDownTestWindow:testWindow previousKeyWindow:previousKeyWindow];
    }
    XCTAssertEqual(invocations, 1);
}

- (void)testReportWrapperRouteSkipsClosingModalNavigationController
{
    SEL nativeSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    Method originalMethod = class_getInstanceMethod([MParticle class], nativeSelector);
    if (originalMethod == NULL) {
        return;
    }
    Method stubMethod = class_getInstanceMethod([MParticle class], @selector(rnmp_test_reportWrapperRoute:routeKey:attributes:hostController:));
    XCTAssertNotEqual(stubMethod, NULL);
    if (stubMethod == NULL) {
        return;
    }

    UIViewController *rootVC = [self makeReactScreenControllerWithClassName:"RNSScreenTestRoot"];
    UIViewController *modalFirst = [self makeReactScreenControllerWithClassName:"RNSScreenTestModalFirst"];
    RNSScreenTestDismissing *modalTopDismissing = [[RNSScreenTestDismissing alloc] init];
    UIViewController *rnModalScreen = [self makeReactScreenControllerWithClassName:"RNSScreenTestClosingModal"];
    if (rootVC == nil || modalFirst == nil || rnModalScreen == nil) {
        return;
    }

    UIWindow *previousKeyWindow = nil;
    UIWindow *testWindow = [self makeTestKeyWindowWithRootViewController:rootVC previousKeyWindow:&previousKeyWindow];
    UINavigationController *modalNav = [[UINavigationController alloc] initWithRootViewController:rnModalScreen];
    modalNav.modalPresentationStyle = UIModalPresentationFullScreen;
    NSMutableArray<UIViewController *> *capturedClosingHosts = [NSMutableArray array];
    NSMutableArray<UIViewController *> *capturedNestedDismissHosts = [NSMutableArray array];
    @try {
        XCTestExpectation *presented = [self expectationWithDescription:@"full-screen modal presented"];
        [rootVC presentViewController:modalNav animated:NO completion:^{
            [presented fulfill];
        }];
        [self waitForExpectations:@[ presented ] timeout:5.0];

        RNMPStubbedReportWrapperRouteHandler = ^(__unused NSString *screenName, __unused NSString *routeKey, __unused NSDictionary *attributes, UIViewController *hostController) {
            [capturedClosingHosts addObject:hostController];
        };
        method_exchangeImplementations(originalMethod, stubMethod);
        @try {
            XCTestExpectation *dismissed = [self expectationWithDescription:@"full-screen modal dismissed"];
            [rootVC dismissViewControllerAnimated:YES completion:^{
                [dismissed fulfill];
            }];
            RNMParticle *module = [[RNMParticle alloc] init];
            [module reportWrapperRoute:@"Home" routeKey:@"Home-Dismissing" attributes:nil];
            [self waitForExpectations:@[ dismissed ] timeout:5.0];
            [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
        } @finally {
            method_exchangeImplementations(originalMethod, stubMethod);
            RNMPStubbedReportWrapperRouteHandler = nil;
        }

        UINavigationController *nestedDismissNav = [[UINavigationController alloc] initWithRootViewController:modalFirst];
        [nestedDismissNav pushViewController:modalTopDismissing animated:NO];
        nestedDismissNav.modalPresentationStyle = UIModalPresentationFullScreen;
        XCTestExpectation *nestedPresented = [self expectationWithDescription:@"nested dismissing modal presented"];
        [rootVC presentViewController:nestedDismissNav animated:NO completion:^{
            [nestedPresented fulfill];
        }];
        [self waitForExpectations:@[ nestedPresented ] timeout:5.0];

        RNMPStubbedReportWrapperRouteHandler = ^(__unused NSString *screenName, __unused NSString *routeKey, __unused NSDictionary *attributes, UIViewController *hostController) {
            [capturedNestedDismissHosts addObject:hostController];
        };
        method_exchangeImplementations(originalMethod, stubMethod);
        @try {
            RNMParticle *module = [[RNMParticle alloc] init];
            [module reportWrapperRoute:@"Home" routeKey:@"Home-Nested-Dismissing" attributes:nil];
            XCTestExpectation *nestedDismissed = [self expectationWithDescription:@"nested dismissing modal dismissed"];
            [rootVC dismissViewControllerAnimated:NO completion:^{
                [nestedDismissed fulfill];
            }];
            [self waitForExpectations:@[ nestedDismissed ] timeout:5.0];
            [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
        } @finally {
            method_exchangeImplementations(originalMethod, stubMethod);
            RNMPStubbedReportWrapperRouteHandler = nil;
        }
    } @finally {
        [self tearDownTestWindow:testWindow previousKeyWindow:previousKeyWindow];
    }

    XCTAssertEqual(capturedClosingHosts.count, 1);
    for (UIViewController *host in capturedClosingHosts) {
        XCTAssertEqual(host, rootVC);
        XCTAssertNotEqual(host, rnModalScreen);
    }
    XCTAssertEqual(capturedNestedDismissHosts.count, 1);
    for (UIViewController *host in capturedNestedDismissHosts) {
        XCTAssertEqual(host, rootVC);
        XCTAssertNotEqual(host, modalFirst);
        XCTAssertNotEqual(host, modalTopDismissing);
    }
}

- (void)testReportWrapperRouteReReportsWithPageBelowAfterFullScreenModalCloses
{
    SEL nativeSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    Method originalMethod = class_getInstanceMethod([MParticle class], nativeSelector);
    if (originalMethod == NULL) {
        return;
    }
    Method stubMethod = class_getInstanceMethod([MParticle class], @selector(rnmp_test_reportWrapperRoute:routeKey:attributes:hostController:));
    XCTAssertNotEqual(stubMethod, NULL);
    if (stubMethod == NULL) {
        return;
    }

    UIViewController *rootVC = [self makeReactScreenControllerWithClassName:"RNSScreenTestRoot"];
    UIViewController *rnModalScreen = [self makeReactScreenControllerWithClassName:"RNSScreenTestRaceModal"];
    if (rootVC == nil || rnModalScreen == nil) {
        return;
    }

    UIWindow *previousKeyWindow = nil;
    UIWindow *testWindow = [self makeTestKeyWindowWithRootViewController:rootVC previousKeyWindow:&previousKeyWindow];
    UINavigationController *modalNav = [[UINavigationController alloc] initWithRootViewController:rnModalScreen];
    modalNav.modalPresentationStyle = UIModalPresentationFullScreen;
    NSMutableArray<UIViewController *> *capturedHosts = [NSMutableArray array];
    NSMutableArray<NSString *> *capturedNames = [NSMutableArray array];
    NSMutableArray<NSString *> *capturedKeys = [NSMutableArray array];
    XCTestExpectation *rereported = [self expectationWithDescription:@"route re-reported on page below"];

    RNMPStubbedReportWrapperRouteHandler = ^(NSString *screenName, NSString *routeKey, __unused NSDictionary *attributes, UIViewController *hostController) {
        [capturedNames addObject:screenName ?: @""];
        [capturedKeys addObject:routeKey ?: @""];
        [capturedHosts addObject:hostController];
        if (hostController == rootVC) {
            [rereported fulfill];
        }
    };
    method_exchangeImplementations(originalMethod, stubMethod);
    @try {
        XCTestExpectation *presented = [self expectationWithDescription:@"full-screen modal presented"];
        [rootVC presentViewController:modalNav animated:NO completion:^{
            [presented fulfill];
        }];
        [self waitForExpectations:@[ presented ] timeout:5.0];

        RNMParticle *module = [[RNMParticle alloc] init];
        [module reportWrapperRoute:@"Home" routeKey:@"Home-Close-Race" attributes:nil];

        XCTestExpectation *dismissed = [self expectationWithDescription:@"full-screen modal dismissed"];
        [rootVC dismissViewControllerAnimated:NO completion:^{
            [dismissed fulfill];
        }];
        [self waitForExpectations:@[ dismissed, rereported ] timeout:2.0];
    } @finally {
        method_exchangeImplementations(originalMethod, stubMethod);
        RNMPStubbedReportWrapperRouteHandler = nil;
        [self tearDownTestWindow:testWindow previousKeyWindow:previousKeyWindow];
    }

    XCTAssertEqual(capturedHosts.count, 2);
    XCTAssertEqual(capturedHosts.firstObject, rnModalScreen);
    XCTAssertEqual(capturedHosts.lastObject, rootVC);
    XCTAssertEqualObjects(capturedNames.lastObject, @"Home");
    XCTAssertEqualObjects(capturedKeys.lastObject, @"Home-Close-Race");
}

- (void)testReportWrapperRouteCancelsStaleModalRecheckWhenNewRouteArrives
{
    SEL nativeSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    Method originalMethod = class_getInstanceMethod([MParticle class], nativeSelector);
    if (originalMethod == NULL) {
        return;
    }
    Method stubMethod = class_getInstanceMethod([MParticle class], @selector(rnmp_test_reportWrapperRoute:routeKey:attributes:hostController:));
    XCTAssertNotEqual(stubMethod, NULL);
    if (stubMethod == NULL) {
        return;
    }

    UIViewController *rootVC = [self makeReactScreenControllerWithClassName:"RNSScreenTestRoot"];
    UIViewController *rnModalScreen = [self makeReactScreenControllerWithClassName:"RNSScreenTestStaleModal"];
    if (rootVC == nil || rnModalScreen == nil) {
        return;
    }

    UIWindow *previousKeyWindow = nil;
    UIWindow *testWindow = [self makeTestKeyWindowWithRootViewController:rootVC previousKeyWindow:&previousKeyWindow];
    UINavigationController *modalNav = [[UINavigationController alloc] initWithRootViewController:rnModalScreen];
    modalNav.modalPresentationStyle = UIModalPresentationFullScreen;
    NSMutableArray<NSString *> *keysOnRoot = [NSMutableArray array];
    XCTestExpectation *latestRereported = [self expectationWithDescription:@"latest route re-reported on root"];

    RNMPStubbedReportWrapperRouteHandler = ^(__unused NSString *screenName, NSString *routeKey, __unused NSDictionary *attributes, UIViewController *hostController) {
        if (hostController == rootVC && routeKey != nil) {
            [keysOnRoot addObject:routeKey];
            if ([routeKey isEqualToString:@"Details-New"]) {
                [latestRereported fulfill];
            }
        }
    };
    method_exchangeImplementations(originalMethod, stubMethod);
    @try {
        XCTestExpectation *presented = [self expectationWithDescription:@"full-screen modal presented"];
        [rootVC presentViewController:modalNav animated:NO completion:^{
            [presented fulfill];
        }];
        [self waitForExpectations:@[ presented ] timeout:5.0];

        RNMParticle *module = [[RNMParticle alloc] init];
        [module reportWrapperRoute:@"Home" routeKey:@"Home-Stale" attributes:nil];
        [module reportWrapperRoute:@"Details" routeKey:@"Details-New" attributes:nil];

        XCTestExpectation *dismissed = [self expectationWithDescription:@"full-screen modal dismissed"];
        [rootVC dismissViewControllerAnimated:NO completion:^{
            [dismissed fulfill];
        }];
        [self waitForExpectations:@[ dismissed, latestRereported ] timeout:2.0];
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    } @finally {
        method_exchangeImplementations(originalMethod, stubMethod);
        RNMPStubbedReportWrapperRouteHandler = nil;
        [self tearDownTestWindow:testWindow previousKeyWindow:previousKeyWindow];
    }

    XCTAssertEqualObjects(keysOnRoot, (@[ @"Details-New" ]));
}

- (void)testReportWrapperRouteWithoutRouteKeyDoesNotReReportAfterModalCloses
{
    SEL nativeSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    Method originalMethod = class_getInstanceMethod([MParticle class], nativeSelector);
    if (originalMethod == NULL) {
        return;
    }
    Method stubMethod = class_getInstanceMethod([MParticle class], @selector(rnmp_test_reportWrapperRoute:routeKey:attributes:hostController:));
    XCTAssertNotEqual(stubMethod, NULL);
    if (stubMethod == NULL) {
        return;
    }

    UIViewController *rootVC = [self makeReactScreenControllerWithClassName:"RNSScreenTestRoot"];
    UIViewController *rnModalScreen = [self makeReactScreenControllerWithClassName:"RNSScreenTestNoKeyModal"];
    if (rootVC == nil || rnModalScreen == nil) {
        return;
    }

    UIWindow *previousKeyWindow = nil;
    UIWindow *testWindow = [self makeTestKeyWindowWithRootViewController:rootVC previousKeyWindow:&previousKeyWindow];
    UINavigationController *modalNav = [[UINavigationController alloc] initWithRootViewController:rnModalScreen];
    modalNav.modalPresentationStyle = UIModalPresentationFullScreen;
    NSMutableArray<UIViewController *> *capturedHosts = [NSMutableArray array];

    RNMPStubbedReportWrapperRouteHandler = ^(__unused NSString *screenName, __unused NSString *routeKey, __unused NSDictionary *attributes, UIViewController *hostController) {
        [capturedHosts addObject:hostController];
    };
    method_exchangeImplementations(originalMethod, stubMethod);
    @try {
        XCTestExpectation *presented = [self expectationWithDescription:@"full-screen modal presented"];
        [rootVC presentViewController:modalNav animated:NO completion:^{
            [presented fulfill];
        }];
        [self waitForExpectations:@[ presented ] timeout:5.0];

        RNMParticle *module = [[RNMParticle alloc] init];
        [module reportWrapperRoute:@"Home" routeKey:nil attributes:nil];

        XCTestExpectation *dismissed = [self expectationWithDescription:@"full-screen modal dismissed"];
        [rootVC dismissViewControllerAnimated:NO completion:^{
            [dismissed fulfill];
        }];
        [self waitForExpectations:@[ dismissed ] timeout:2.0];
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    } @finally {
        method_exchangeImplementations(originalMethod, stubMethod);
        RNMPStubbedReportWrapperRouteHandler = nil;
        [self tearDownTestWindow:testWindow previousKeyWindow:previousKeyWindow];
    }

    XCTAssertEqual(capturedHosts.count, 1);
    XCTAssertEqual(capturedHosts.firstObject, rnModalScreen);
}

- (void)testReportWrapperRouteDefersHiddenHostUntilClosingModalCompletes
{
    SEL nativeSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    Method originalMethod = class_getInstanceMethod([MParticle class], nativeSelector);
    if (originalMethod == NULL) {
        return;
    }
    Method stubMethod = class_getInstanceMethod([MParticle class], @selector(rnmp_test_reportWrapperRoute:routeKey:attributes:hostController:));
    XCTAssertNotEqual(stubMethod, NULL);
    if (stubMethod == NULL) {
        return;
    }

    UIViewController *rootVC = [self makeReactScreenControllerWithClassName:"RNSScreenTestRoot"];
    UIViewController *rnModalScreen = [self makeReactScreenControllerWithClassName:"RNSScreenTestHiddenDismissModal"];
    if (rootVC == nil || rnModalScreen == nil) {
        return;
    }

    UIWindow *previousKeyWindow = nil;
    UIWindow *testWindow = [self makeTestKeyWindowWithRootViewController:rootVC previousKeyWindow:&previousKeyWindow];
    UINavigationController *modalNav = [[UINavigationController alloc] initWithRootViewController:rnModalScreen];
    modalNav.modalPresentationStyle = UIModalPresentationFullScreen;
    NSMutableArray<UIViewController *> *capturedHosts = [NSMutableArray array];
    XCTestExpectation *reported = [self expectationWithDescription:@"deferred route reported for hidden host"];

    RNMPStubbedReportWrapperRouteHandler = ^(__unused NSString *screenName, __unused NSString *routeKey, __unused NSDictionary *attributes, UIViewController *hostController) {
        [capturedHosts addObject:hostController];
        if (hostController == rootVC) {
            [reported fulfill];
        }
    };
    method_exchangeImplementations(originalMethod, stubMethod);
    @try {
        XCTestExpectation *presented = [self expectationWithDescription:@"full-screen modal presented"];
        [rootVC presentViewController:modalNav animated:NO completion:^{
            [presented fulfill];
        }];
        [self waitForExpectations:@[ presented ] timeout:5.0];

        rootVC.view.hidden = YES;
        XCTestExpectation *dismissed = [self expectationWithDescription:@"full-screen modal dismissed"];
        [rootVC dismissViewControllerAnimated:YES completion:^{
            [dismissed fulfill];
        }];
        RNMParticle *module = [[RNMParticle alloc] init];
        [module reportWrapperRoute:@"Home" routeKey:@"Home-Hidden-Dismiss" attributes:nil];
        [self waitForExpectations:@[ dismissed, reported ] timeout:5.0];
    } @finally {
        rootVC.view.hidden = NO;
        method_exchangeImplementations(originalMethod, stubMethod);
        RNMPStubbedReportWrapperRouteHandler = nil;
        [self tearDownTestWindow:testWindow previousKeyWindow:previousKeyWindow];
    }

    XCTAssertEqual(capturedHosts.count, 1);
    XCTAssertEqual(capturedHosts.firstObject, rootVC);
}

@end
