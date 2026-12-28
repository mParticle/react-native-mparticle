#import "RNMParticle.h"
#import <React/RCTConvert.h>
#import "RNMPSDKImports.h"
#import <React/RCTLog.h>
#import <React/RCTUtils.h>
#if DEBUG
#import <objc/runtime.h>
#endif

#ifdef RCT_NEW_ARCH_ENABLED
#import <RNMParticle/RNMParticle.h>
#endif

@interface MParticleUser ()

- (void)setUserId:(NSNumber *)userId;
@end

@interface RNMParticle (DeviceConsent)
+ (NSDictionary *)consentStateToDictionary:(MPConsentState *)consentState;
@end

@interface RNMParticle (CommerceMapping)
- (void)applyCommerceEventMetadata:(MPCommerceEvent *)event fromDictionary:(NSDictionary *)dict;
- (void)addPromotionsFromDicts:(NSArray *)promotionDicts toCommerceEvent:(MPCommerceEvent *)event;
@end

// The single set of JS -> native converters for this module, implemented at the
// bottom of this file. Declared here so the New Architecture methods above can
// reuse the same mappings as the legacy bridge. Parameter types match the
// implementations exactly -- do not widen them to `id` without changing both.
@interface RCTConvert (RNMParticle)
+ (MPEvent *)MPEvent:(NSDictionary *)dict;
+ (MPAliasRequest *)MPAliasRequest:(NSDictionary *)dict;
+ (MPCommerceEvent *)MPCommerceEvent:(id)json;
+ (MPPromotionContainer *)MPPromotionContainer:(id)json;
+ (MPPromotion *)MPPromotion:(id)json;
+ (MPTransactionAttributes *)MPTransactionAttributes:(id)json;
+ (MPProduct *)MPProduct:(id)json;
+ (MPPromotionAction)MPPromotionAction:(NSNumber *)json;
+ (MPCommerceEventAction)MPCommerceEventAction:(NSNumber *)json;
+ (MPIdentityApiRequest *)MPIdentityApiRequest:(id)json;
+ (MPGDPRConsent *)MPGDPRConsent:(id)json;
+ (MPCCPAConsent *)MPCCPAConsent:(id)json;
+ (MPConsentState *)MPConsentState:(id)json;
@end

static BOOL RNMParticleIsEmptyConsentState(MPConsentState *state)
{
    if (state == nil) {
        return YES;
    }
    return state.gdprConsentState.count == 0 && state.ccpaConsentState == nil;
}

// Returns nil for a missing key or an explicit JS `null`, so callers can assign
// straight into a nullable NSString * property without storing NSNull.
static NSString *RNMParticleNullableString(id value)
{
    if (value == nil || value == (id)[NSNull null]) {
        return nil;
    }
    return [value isKindOfClass:[NSString class]] ? value : [value description];
}

static NSDictionary<NSString *, NSString *> *RNMParticleStringAttributes(id attributes)
{
    if (![attributes isKindOfClass:[NSDictionary class]]) {
        return nil;
    }

    NSMutableDictionary<NSString *, NSString *> *normalizedAttributes = [NSMutableDictionary dictionary];
    [(NSDictionary *)attributes enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) {
        if (![key isKindOfClass:[NSString class]]) {
            return;
        }

        if (value == [NSNull null]) {
            normalizedAttributes[key] = @"";
        } else if ([value isKindOfClass:[NSString class]]) {
            normalizedAttributes[key] = value;
        } else if ([value isKindOfClass:[NSNumber class]]) {
            if (CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) {
                normalizedAttributes[key] = [value boolValue] ? @"true" : @"false";
            } else {
                normalizedAttributes[key] = [value stringValue];
            }
        }
    }];
    return normalizedAttributes;
}

// Event/commerce-event level: preserve value types (matches pre-existing iOS
// behaviour); only normalise explicit null to "" for Live Stream parity.
static NSDictionary *RNMParticleEventAttributes(id attributes)
{
    if (![attributes isKindOfClass:[NSDictionary class]]) {
        return nil;
    }

    NSMutableDictionary *normalizedAttributes = [NSMutableDictionary dictionary];
    [(NSDictionary *)attributes enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) {
        if (value == [NSNull null]) {
            normalizedAttributes[key] = @"";
        } else if ([value isKindOfClass:[NSString class]]) {
            normalizedAttributes[key] = [value copy];
        } else {
            normalizedAttributes[key] = value;
        }
    }];
    return normalizedAttributes;
}

#ifdef RCT_NEW_ARCH_ENABLED
static NSMutableDictionary *RNMParticleCCPAConsentStructToDict(const JS::NativeMParticle::CCPAConsent &consent)
{
    NSMutableDictionary *consentDict = [NSMutableDictionary dictionary];
    if (consent.consented().has_value()) {
        consentDict[@"consented"] = @(consent.consented().value());
    }
    if (consent.document()) {
        consentDict[@"document"] = consent.document();
    }
    if (consent.timestamp().has_value()) {
        consentDict[@"timestamp"] = @(consent.timestamp().value());
    }
    if (consent.location()) {
        consentDict[@"location"] = consent.location();
    }
    if (consent.hardwareId()) {
        consentDict[@"hardwareId"] = consent.hardwareId();
    }
    return consentDict;
}
#endif

@implementation RNMParticle

RCT_EXTERN void RCTRegisterModule(Class);

+ (NSString *)moduleName {
    return @"RNMParticle";
}

+ (void)load {
    RCTRegisterModule(self);
}

- (dispatch_queue_t)methodQueue
{
    // Share the main queue with RNMPRokt so logScreenEvent runs on the main thread
    // (required for iOS screen_view_id minting) and stays ordered ahead of selectPlacements.
    return dispatch_get_main_queue();
}

- (void)setMethodQueue:(dispatch_queue_t)methodQueue
{
    // No-op setter to satisfy TurboModule requirements; methods always use the main queue.
}

#if DEBUG
- (instancetype)init
{
    if (self = [super init]) {
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            [RNMParticle warnIfSDKLoadedTwice];
        });
    }
    return self;
}

// Counts, per class name, the loaded images inside the app bundle that define it. System
// images are skipped: scanning them all takes tens of seconds, the bundle takes milliseconds.
+ (NSDictionary<NSString *, NSNumber *> *)imageCountsForClassNames:(NSArray<NSString *> *)classNames
{
    NSMutableDictionary<NSString *, NSNumber *> *counts = [NSMutableDictionary dictionary];
    for (NSString *name in classNames) {
        counts[name] = @0;
    }
    NSString *bundlePath = NSBundle.mainBundle.bundlePath;
    unsigned int imageCount = 0;
    const char **images = objc_copyImageNames(&imageCount);
    for (unsigned int i = 0; i < imageCount; i++) {
        if (![@(images[i]) hasPrefix:bundlePath]) {
            continue;
        }
        unsigned int classCount = 0;
        const char **classes = objc_copyClassNamesForImage(images[i], &classCount);
        for (unsigned int j = 0; j < classCount; j++) {
            NSString *name = @(classes[j]);
            if (counts[name] != nil) {
                counts[name] = @(counts[name].unsignedIntegerValue + 1);
            }
        }
        free(classes);
    }
    free(images);
    return counts;
}

// Mixing CocoaPods and Swift Package Manager for the mParticle SDKs links a second copy that
// builds and archives silently, then crashes at runtime. Say so early in development.
+ (void)warnIfSDKLoadedTwice
{
    NSArray<NSString *> *classNames = @[ @"MParticle", @"RoktEmbeddedView" ];
    NSDictionary<NSString *, NSNumber *> *counts = [self imageCountsForClassNames:classNames];
    NSMutableArray<NSString *> *duplicates = [NSMutableArray array];
    for (NSString *name in classNames) {
        if (counts[name].unsignedIntegerValue > 1) {
            [duplicates addObject:[NSString stringWithFormat:@"%@ x%@", name, counts[name]]];
        }
    }
    if (duplicates.count > 0) {
        RCTLogError(@"[mParticle] The mParticle SDK is loaded more than once (%@). This happens when the SDK comes from both CocoaPods and Swift Package Manager. See README › Swift Package Manager.", [duplicates componentsJoinedByString:@", "]);
    }
}
#endif

RCT_EXPORT_METHOD(upload)
{
    [[MParticle sharedInstance] upload];
}

RCT_EXPORT_METHOD(setLocation:(double)latitude longitude:(double)longitude)
{
    // Location support was removed in mParticle Apple SDK 9.0
    NSLog(@"[RNMParticle] setLocation is a no-op in mParticle SDK 9.0+");
}

RCT_EXPORT_METHOD(setUploadInterval:(double)uploadInterval)
{
    [[MParticle sharedInstance] setUploadInterval:uploadInterval];
}

RCT_EXPORT_METHOD(logEvent:(NSString *)eventName eventType:(double)eventType attributes:(NSDictionary *)attributes)
{
    [[MParticle sharedInstance] logEvent:eventName
                              eventType:(MPEventType)eventType
                              eventInfo:RNMParticleEventAttributes(attributes)];
}

static BOOL RNMPIsReactRootView(UIView * _Nullable view)
{
    if (view == nil) {
        return NO;
    }
    static Class rootViewClass = Nil;
    static Class surfaceHostingViewClass = Nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        rootViewClass = NSClassFromString(@"RCTRootView");
        surfaceHostingViewClass = NSClassFromString(@"RCTSurfaceHostingView");
    });
    return (rootViewClass != Nil && [view isKindOfClass:rootViewClass]) ||
           (surfaceHostingViewClass != Nil && [view isKindOfClass:surfaceHostingViewClass]);
}

static BOOL RNMPIsReactOwnedController(UIViewController * _Nullable vc)
{
    if (vc == nil) {
        return NO;
    }
    static Class modalHostClass = Nil;
    static Class fabricModalHostClass = Nil;
    static Class screenClass = Nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        modalHostClass = NSClassFromString(@"RCTModalHostViewController");
        fabricModalHostClass = NSClassFromString(@"RCTFabricModalHostViewController");
        screenClass = NSClassFromString(@"RNSScreen");
    });
    if ((screenClass != Nil && [vc isKindOfClass:screenClass]) ||
        (modalHostClass != Nil && [vc isKindOfClass:modalHostClass]) ||
        (fabricModalHostClass != Nil && [vc isKindOfClass:fabricModalHostClass]) ||
        [NSStringFromClass([vc class]) hasPrefix:@"RNSScreen"]) {
        return YES;
    }
    return vc.isViewLoaded && RNMPIsReactRootView(vc.viewIfLoaded);
}

static BOOL RNMPIsControllerVisibleInWindow(UIViewController * _Nullable vc, UIWindow * _Nullable window)
{
    if (vc == nil || !vc.isViewLoaded || vc.isBeingDismissed) {
        return NO;
    }
    UIView *view = vc.viewIfLoaded;
    if (view == nil || window == nil || view.window != window) {
        return NO;
    }
    for (UIView *cur = view; cur != nil; cur = cur.superview) {
        if (cur.isHidden || cur.alpha <= 0.01) {
            return NO;
        }
        if (cur == window) {
            return YES;
        }
    }
    return NO;
}

static UIViewController * _Nullable RNMPReactOwnedHostForController(UIViewController * _Nullable vc,
                                                                    UIWindow * _Nullable window,
                                                                    NSInteger depth)
{
    if (vc == nil || depth >= 32 || vc.isBeingDismissed) {
        return nil;
    }
    if (RNMPIsReactOwnedController(vc)) {
        return vc;
    }
    if ([vc isKindOfClass:[UINavigationController class]]) {
        UINavigationController *nav = (UINavigationController *)vc;
        UIViewController *top = nav.topViewController;
        UIViewController *found = RNMPReactOwnedHostForController(top, window, depth + 1);
        if (found != nil) {
            return found;
        }
        UIViewController *first = nav.viewControllers.firstObject;
        if (first != nil && first != top) {
            return RNMPReactOwnedHostForController(first, window, depth + 1);
        }
        return nil;
    }
    if ([vc isKindOfClass:[UITabBarController class]]) {
        return RNMPReactOwnedHostForController(((UITabBarController *)vc).selectedViewController, window, depth + 1);
    }
    for (UIViewController *child in [vc.childViewControllers reverseObjectEnumerator]) {
        if (!RNMPIsControllerVisibleInWindow(child, window)) {
            continue;
        }
        UIViewController *found = RNMPReactOwnedHostForController(child, window, depth + 1);
        if (found != nil) {
            return found;
        }
    }
    return nil;
}

static UIViewController * _Nullable RNMPPresentedViewControllerInHierarchy(UIViewController * _Nullable vc,
                                                                           UIWindow * _Nullable window,
                                                                           NSInteger depth,
                                                                           UIViewController * _Nullable __autoreleasing * _Nullable dismissingOut)
{
    if (vc == nil || depth >= 32 || vc.isBeingDismissed) {
        return nil;
    }
    UIViewController *presented = vc.presentedViewController;
    if (presented != nil) {
        if (presented.isBeingDismissed) {
            if (dismissingOut != NULL) {
                *dismissingOut = presented;
            }
            return nil;
        }
        return presented;
    }
    if ([vc isKindOfClass:[UINavigationController class]]) {
        return RNMPPresentedViewControllerInHierarchy(((UINavigationController *)vc).topViewController, window, depth + 1, dismissingOut);
    }
    if ([vc isKindOfClass:[UITabBarController class]]) {
        return RNMPPresentedViewControllerInHierarchy(((UITabBarController *)vc).selectedViewController, window, depth + 1, dismissingOut);
    }
    for (UIViewController *child in [vc.childViewControllers reverseObjectEnumerator]) {
        if (!RNMPIsControllerVisibleInWindow(child, window)) {
            continue;
        }
        UIViewController *childDismissing = nil;
        UIViewController *childPresented = RNMPPresentedViewControllerInHierarchy(child, window, depth + 1, &childDismissing);
        if (childPresented != nil) {
            return childPresented;
        }
        if (childDismissing != nil) {
            if (dismissingOut != NULL) {
                *dismissingOut = childDismissing;
            }
            return nil;
        }
    }
    return nil;
}

static BOOL RNMPControllerIsDismissingInContainer(UIViewController * _Nullable vc,
                                                  NSInteger depth)
{
    if (vc == nil || depth >= 32) {
        return NO;
    }
    if (vc.isBeingDismissed) {
        return YES;
    }
    if ([vc isKindOfClass:[UINavigationController class]]) {
        return RNMPControllerIsDismissingInContainer(((UINavigationController *)vc).topViewController, depth + 1);
    }
    if ([vc isKindOfClass:[UITabBarController class]]) {
        return RNMPControllerIsDismissingInContainer(((UITabBarController *)vc).selectedViewController, depth + 1);
    }
    return NO;
}

static BOOL RNMPPresentedContainerIsDismissing(UIViewController * _Nullable vc, UIWindow * _Nullable window)
{
    if (vc == nil || vc == window.rootViewController) {
        return NO;
    }
    return RNMPControllerIsDismissingInContainer(vc, 0);
}

static UIViewController * _Nullable RNMPWrapperRouteHostControllerInWindow(UIWindow * _Nullable window,
                                                                           UIViewController * _Nullable __autoreleasing * _Nullable dismissingOut)
{
    if (window == nil || window.windowLevel != UIWindowLevelNormal) {
        return nil;
    }
    UIViewController *current = window.rootViewController;
    UIViewController *host = nil;
    for (NSInteger depth = 0; current != nil && depth < 32; depth++) {
        if (current.isBeingDismissed || RNMPPresentedContainerIsDismissing(current, window)) {
            if (dismissingOut != NULL && *dismissingOut == nil) {
                *dismissingOut = current;
            }
            break;
        }
        UIViewController *candidate = RNMPReactOwnedHostForController(current, window, 0);
        if (candidate != nil) {
            host = candidate;
        } else if (host != nil) {
            break;
        }
        current = RNMPPresentedViewControllerInHierarchy(current, window, 0, dismissingOut);
    }
    return host;
}

static BOOL RNMPControllerIsPresentedInWindow(UIViewController * _Nullable target, UIWindow * _Nullable window)
{
    if (target == nil || window == nil) {
        return NO;
    }
    UIViewController *cursor = window.rootViewController;
    for (NSInteger depth = 0; cursor != nil && depth < 32; depth++) {
        if (cursor == target) {
            return YES;
        }
        cursor = RNMPPresentedViewControllerInHierarchy(cursor, window, 0, NULL);
    }
    return NO;
}

static UIViewController * _Nullable RNMPPresentedAncestorForController(UIViewController * _Nullable vc)
{
    UIViewController *cursor = vc;
    for (NSInteger depth = 0; cursor != nil && depth < 32; depth++) {
        UIViewController *parent = cursor.parentViewController;
        if (parent == nil) {
            return cursor.presentingViewController != nil ? cursor : nil;
        }
        cursor = parent;
    }
    return nil;
}

// Search RCTKeyWindow() first, then fall back to normal-level visible application scene windows
// (preferring keyWindow's own scene, then active, inactive, and background scenes) and
// delegate.window when RCTKeyWindow() is nil, non-normal, or holds no React host (for example
// alert/overlay/in-app-message windows or background transitions). Each window stops at the first
// non-React presentation above a React host so native sheets inside the React window are ignored.
static UIViewController * _Nullable RNMPWrapperRouteHostController(UIViewController * _Nullable __autoreleasing * _Nullable dismissingOut,
                                                                   UIWindow * _Nullable __autoreleasing * _Nullable windowOut)
{
    if (dismissingOut != NULL) {
        *dismissingOut = nil;
    }
    if (windowOut != NULL) {
        *windowOut = nil;
    }
    __block UIViewController *fallbackDismissing = nil;
    __block UIWindow *fallbackWindow = nil;
    UIViewController * (^probeWindow)(UIWindow *, UIViewController * __autoreleasing *, UIWindow * __autoreleasing *) =
        ^UIViewController *(UIWindow *window, UIViewController * __autoreleasing *outDismissing, UIWindow * __autoreleasing *outWindow) {
            UIViewController *windowDismissing = nil;
            UIViewController *found = RNMPWrapperRouteHostControllerInWindow(window, &windowDismissing);
            if (found != nil) {
                if (outDismissing != NULL) { *outDismissing = windowDismissing; }
                if (outWindow != NULL) { *outWindow = window; }
                return found;
            }
            if (windowDismissing != nil && fallbackDismissing == nil) {
                fallbackDismissing = windowDismissing;
                fallbackWindow = window;
            }
            return nil;
        };
    UIWindow *keyWindow = RCTKeyWindow();
    if (keyWindow != nil && keyWindow.windowLevel == UIWindowLevelNormal) {
        UIViewController *found = probeWindow(keyWindow, dismissingOut, windowOut);
        if (found != nil) {
            return found;
        }
    }
    UIApplication *application = RCTSharedApplication();
    if (application == nil) {
        return nil;
    }
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    if (@available(iOS 13.0, tvOS 13.0, *)) {
        UIWindowScene *keyScene = keyWindow != nil ? keyWindow.windowScene : nil;
        if (keyScene != nil &&
            [keyScene.session.role isEqualToString:UIWindowSceneSessionRoleApplication]) {
            for (UIWindow *window in keyScene.windows) {
                if (window != keyWindow &&
                    window.windowLevel == UIWindowLevelNormal &&
                    !window.hidden &&
                    window.alpha > 0.01 &&
                    ![windows containsObject:window]) {
                    [windows addObject:window];
                }
            }
        }
        UISceneActivationState states[] = {
            UISceneActivationStateForegroundActive,
            UISceneActivationStateForegroundInactive,
            UISceneActivationStateBackground,
        };
        const NSUInteger stateCount = sizeof(states) / sizeof(states[0]);
        for (NSUInteger i = 0; i < stateCount; i++) {
            NSUInteger stateStart = windows.count;
            for (UIScene *scene in application.connectedScenes) {
                if (![scene isKindOfClass:[UIWindowScene class]] ||
                    ![scene.session.role isEqualToString:UIWindowSceneSessionRoleApplication] ||
                    scene.activationState != states[i]) {
                    continue;
                }
                for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                    if (window != keyWindow &&
                        window.windowLevel == UIWindowLevelNormal &&
                        !window.hidden &&
                        window.alpha > 0.01 &&
                        ![windows containsObject:window]) {
                        if (window.isKeyWindow) {
                            [windows insertObject:window atIndex:stateStart];
                        } else {
                            [windows addObject:window];
                        }
                    }
                }
            }
        }
    }
    id<UIApplicationDelegate> delegate = application.delegate;
    if ([delegate respondsToSelector:@selector(window)]) {
        UIWindow *delegateWindow = delegate.window;
        if (delegateWindow != nil &&
            delegateWindow != keyWindow &&
            delegateWindow.windowLevel == UIWindowLevelNormal &&
            !delegateWindow.hidden &&
            delegateWindow.alpha > 0.01 &&
            ![windows containsObject:delegateWindow]) {
            [windows addObject:delegateWindow];
        }
    }
    for (UIWindow *window in windows) {
        UIViewController *found = probeWindow(window, dismissingOut, windowOut);
        if (found != nil) {
            return found;
        }
    }
    if (fallbackDismissing != nil) {
        if (dismissingOut != NULL) { *dismissingOut = fallbackDismissing; }
        if (windowOut != NULL) { *windowOut = fallbackWindow; }
    }
    return nil;
}

static NSMapTable<UIWindow *, NSNumber *> *RNMPWrapperRouteGenerations(void)
{
    static NSMapTable<UIWindow *, NSNumber *> *generations = nil;
    if (generations == nil) {
        generations = [NSMapTable weakToStrongObjectsMapTable];
    }
    return generations;
}

static uint64_t RNMPNextWrapperRouteGenerationForWindow(UIWindow * _Nullable window)
{
    NSMapTable<UIWindow *, NSNumber *> *generations = RNMPWrapperRouteGenerations();
    if (window == nil) {
        NSArray<UIWindow *> *allWindows = [[generations keyEnumerator] allObjects];
        for (UIWindow *tracked in allWindows) {
            uint64_t next = [[generations objectForKey:tracked] unsignedLongLongValue] + 1;
            [generations setObject:@(next) forKey:tracked];
        }
        return 0;
    }
    uint64_t next = [[generations objectForKey:window] unsignedLongLongValue] + 1;
    [generations setObject:@(next) forKey:window];
    return next;
}

static uint64_t RNMPCurrentWrapperRouteGenerationForWindow(UIWindow *window)
{
    return [[RNMPWrapperRouteGenerations() objectForKey:window] unsignedLongLongValue];
}

static BOOL RNMPInvokeReportWrapperRoute(MParticle * _Nullable instance,
                                         NSString *screenName,
                                         NSString * _Nullable routeKey,
                                         NSDictionary * _Nullable eventInfo,
                                         UIViewController * _Nullable hostController)
{
    SEL selector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    if (instance == nil || hostController == nil || ![instance respondsToSelector:selector]) {
        return NO;
    }
    typedef void (*RNMPReportWrapperRouteIMP)(id, SEL, NSString *, NSString *, NSDictionary *, UIViewController *);
    RNMPReportWrapperRouteIMP imp = (RNMPReportWrapperRouteIMP)[instance methodForSelector:selector];
    imp(instance, selector, screenName, routeKey, eventInfo, hostController);
    return YES;
}

static BOOL RNMPModalIsClosed(UIViewController * _Nullable capturedModal, UIWindow *expectedWindow)
{
    return capturedModal == nil || !RNMPControllerIsPresentedInWindow(capturedModal, expectedWindow);
}

static BOOL RNMPWatchWrapperRouteHost(id<UIViewControllerTransitionCoordinator> _Nullable coordinator,
                                      uint64_t generation,
                                      MParticle * _Nullable instance,
                                      UIWindow * _Nullable window,
                                      UIViewController * _Nullable initialHost,
                                      UIViewController * _Nullable modal,
                                      BOOL hasReportedInitial,
                                      NSString *screenNameCopy,
                                      NSString * _Nullable routeKeyCopy,
                                      NSDictionary * _Nullable eventInfo,
                                      NSUInteger attempt)
{
    static const NSTimeInterval kDelays[] = { 0.05, 0.10, 0.25 };
    static const NSUInteger kDelayCount = sizeof(kDelays) / sizeof(kDelays[0]);
    BOOL fromCoordinator = (coordinator != nil);
    if (!fromCoordinator && attempt >= kDelayCount) {
        return NO;
    }
    __weak MParticle *weakInstance = instance;
    __weak UIWindow *weakWindow = window;
    __weak UIViewController *weakInitialHost = initialHost;
    __weak UIViewController *weakModal = modal;
    void (^evaluate)(BOOL) = ^(BOOL wasCancelled) {
        UIWindow *expectedWindow = weakWindow;
        if (expectedWindow == nil ||
            generation != RNMPCurrentWrapperRouteGenerationForWindow(expectedWindow)) {
            return;
        }
        MParticle *currentInstance = [MParticle sharedInstance];
        if (currentInstance == nil ||
            currentInstance != weakInstance ||
            expectedWindow.hidden ||
            expectedWindow.alpha <= 0.01) {
            return;
        }
        UIViewController *capturedInitialHost = weakInitialHost;
        UIViewController *capturedModal = weakModal;
        UIViewController *resolvedDismissing = nil;
        UIViewController *resolvedHost = RNMPWrapperRouteHostControllerInWindow(expectedWindow, &resolvedDismissing);
        NSUInteger nextAttempt = fromCoordinator ? attempt : attempt + 1;
        if (!fromCoordinator) {
            UIViewController *coordHost = resolvedDismissing;
            if (coordHost == nil && capturedModal != nil && RNMPPresentedContainerIsDismissing(capturedModal, expectedWindow)) {
                coordHost = capturedModal;
            }
            id<UIViewControllerTransitionCoordinator> nextCoordinator = coordHost != nil ? coordHost.transitionCoordinator : nil;
            if (nextCoordinator != nil &&
                RNMPWatchWrapperRouteHost(nextCoordinator, generation, currentInstance, expectedWindow, capturedInitialHost, capturedModal, hasReportedInitial, screenNameCopy, routeKeyCopy, eventInfo, nextAttempt)) {
                return;
            }
        }
        BOOL visible = (resolvedHost != nil &&
                        resolvedHost.viewIfLoaded.window == expectedWindow &&
                        RNMPIsControllerVisibleInWindow(resolvedHost, expectedWindow));
        BOOL modalClosed = (resolvedDismissing == nil && RNMPModalIsClosed(capturedModal, expectedWindow));
        BOOL hostChanged = (resolvedHost != nil && resolvedHost != capturedInitialHost);
        if (modalClosed || (fromCoordinator && wasCancelled)) {
            if (visible) {
                if (!hasReportedInitial || hostChanged) {
                    RNMPInvokeReportWrapperRoute(currentInstance, screenNameCopy, routeKeyCopy, eventInfo, resolvedHost);
                    return;
                }
                if (fromCoordinator) {
                    return;
                }
            } else if (!hasReportedInitial &&
                       resolvedHost != nil &&
                       ((fromCoordinator && wasCancelled) || nextAttempt >= kDelayCount)) {
                RNMPInvokeReportWrapperRoute(currentInstance, screenNameCopy, routeKeyCopy, eventInfo, resolvedHost);
                return;
            }
        }
        if ((!fromCoordinator || !wasCancelled) && nextAttempt < kDelayCount) {
            RNMPWatchWrapperRouteHost(nil, generation, currentInstance, expectedWindow, capturedInitialHost, capturedModal, hasReportedInitial, screenNameCopy, routeKeyCopy, eventInfo, nextAttempt);
        }
    };
    if (fromCoordinator) {
        return [coordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
            BOOL wasCancelled = context.isCancelled;
            dispatch_async(dispatch_get_main_queue(), ^{
                evaluate(wasCancelled);
            });
        }];
    }
    dispatch_time_t when = dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kDelays[attempt] * NSEC_PER_SEC));
    dispatch_after(when, dispatch_get_main_queue(), ^{
        evaluate(NO);
    });
    return YES;
}

RCT_EXPORT_METHOD(logScreenEvent:(NSString *)screenName attributes:(NSDictionary *)attributes shouldUploadEvent:(BOOL)shouldUploadEvent)
{
    NSString *screenNameCopy = [screenName copy];
    NSDictionary *eventInfo = [RNMParticleEventAttributes(attributes) copy];
    // methodQueue is the main queue, so JS calls run inline in FIFO order with RNMPRokt;
    // RCTExecuteOnMainQueue hops asynchronously via dispatch_async if called off-main directly.
    RCTExecuteOnMainQueue(^{
        [[MParticle sharedInstance] logScreen:screenNameCopy
                                    eventInfo:eventInfo
                            shouldUploadEvent:shouldUploadEvent];
    });
}

RCT_EXPORT_METHOD(reportWrapperRoute:(NSString *)screenName routeKey:(NSString *)routeKey attributes:(NSDictionary *)attributes)
{
    NSString *screenNameCopy = [screenName isKindOfClass:[NSString class]] ? [screenName copy] : nil;
    NSString *trimmedScreenName = [screenNameCopy stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmedScreenName.length == 0) {
        return;
    }
    NSString *trimmedRouteKey = [routeKey isKindOfClass:[NSString class]]
        ? [routeKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
        : nil;
    NSString *routeKeyCopy = trimmedRouteKey.length > 0 ? [routeKey copy] : nil;
    NSDictionary *eventInfo = [RNMParticleEventAttributes(attributes) copy];
    // methodQueue is the main queue, so JS calls run inline in FIFO order with RNMPRokt;
    // RCTExecuteOnMainQueue hops asynchronously via dispatch_async if called off-main directly.
    RCTExecuteOnMainQueue(^{
        MParticle *instance = [MParticle sharedInstance];
        if (instance == nil) {
            return;
        }
        SEL selector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
        if (![instance respondsToSelector:selector]) {
            static dispatch_once_t onceToken;
            dispatch_once(&onceToken, ^{
                RCTLogInfo(@"[mParticle] Automatic wrapper route reporting requires mParticle Apple SDK 9.11.0 or newer; skipping on older native SDK.");
            });
            return;
        }
        UIViewController *dismissingModal = nil;
        UIWindow *resolvedWindow = nil;
        UIViewController *hostController = RNMPWrapperRouteHostController(&dismissingModal, &resolvedWindow);
        UIWindow *initialWindow = resolvedWindow ?: dismissingModal.viewIfLoaded.window ?: hostController.viewIfLoaded.window;
        uint64_t generation = RNMPNextWrapperRouteGenerationForWindow(initialWindow);
        if (initialWindow == nil) {
            return;
        }
        if (dismissingModal != nil) {
            id<UIViewControllerTransitionCoordinator> coordinator = dismissingModal.transitionCoordinator;
            if (coordinator == nil ||
                !RNMPWatchWrapperRouteHost(coordinator, generation, instance, initialWindow, nil, dismissingModal, NO, screenNameCopy, routeKeyCopy, eventInfo, 0)) {
                RNMPWatchWrapperRouteHost(nil, generation, instance, initialWindow, nil, dismissingModal, NO, screenNameCopy, routeKeyCopy, eventInfo, 0);
            }
            return;
        }
        if (hostController == nil) {
            return;
        }
        RNMPInvokeReportWrapperRoute(instance, screenNameCopy, routeKeyCopy, eventInfo, hostController);
        UIViewController *presentedModal = RNMPPresentedAncestorForController(hostController);
        // Re-reporting on the page below can only deduplicate as the same visit when routeKey is non-empty.
        if (presentedModal != nil && routeKeyCopy != nil) {
            RNMPWatchWrapperRouteHost(nil, generation, instance, initialWindow, hostController, presentedModal, YES, screenNameCopy, routeKeyCopy, eventInfo, 0);
        }
    });
}

RCT_EXPORT_METHOD(setATTStatus:(double)status withATTStatusTimestampMillis:(nonnull NSNumber *)timestamp)
{
    [[MParticle sharedInstance] setATTStatus:(MPATTAuthorizationStatus)status withATTStatusTimestampMillis:timestamp];
}

RCT_EXPORT_METHOD(setATTStatus:(double)status)
{
    [[MParticle sharedInstance] setATTStatus:(MPATTAuthorizationStatus)status withATTStatusTimestampMillis:nil];
}

RCT_EXPORT_METHOD(setATTStatusWithCustomTimestamp:(double)status timestamp:(double)timestamp)
{
    [[MParticle sharedInstance] setATTStatus:(MPATTAuthorizationStatus)status withATTStatusTimestampMillis:@(timestamp)];
}

RCT_EXPORT_METHOD(setOptOut:(BOOL)optOut)
{
    [[MParticle sharedInstance] setOptOut:optOut];
}

RCT_EXPORT_METHOD(getOptOut:(RCTResponseSenderBlock)completion)
{
    BOOL optedOut = [[MParticle sharedInstance] optOut];
    completion(@[[NSNumber numberWithBool:optedOut]]);
}

RCT_EXPORT_METHOD(removeGDPRConsentStateWithPurpose:(NSString *)purpose)
{
    MParticleUser *user = [MParticle sharedInstance].identity.currentUser;

    MPConsentState *consentState = user.consentState ? user.consentState : [[MPConsentState alloc] init];
    [consentState removeGDPRConsentStateWithPurpose:purpose];
    user.consentState = consentState;
}

RCT_EXPORT_METHOD(removeCCPAConsentState)
{
    MParticleUser *user = [MParticle sharedInstance].identity.currentUser;

    MPConsentState *consentState = user.consentState ? user.consentState : [[MPConsentState alloc] init];
    [consentState removeCCPAConsentState];
    user.consentState = consentState;
}

#if TARGET_OS_IOS == 1
RCT_EXPORT_METHOD(logPushRegistration:(NSString *)token senderId:(NSString *)senderId)
{
    // iOS Token
    if (token != nil) {
        NSData* pushTokenData = [token dataUsingEncoding:NSUTF8StringEncoding];
        MParticle* instance = [MParticle sharedInstance];
        instance.pushNotificationToken = pushTokenData;
    }
}
#endif

RCT_EXPORT_METHOD(isKitActive:(double)kitId callback:(RCTResponseSenderBlock)callback)
{
    BOOL active = [[MParticle sharedInstance] isKitActive:@(kitId)];
    callback(@[[NSNumber numberWithBool:active]]);
}

RCT_EXPORT_METHOD(getAttributions:(RCTResponseSenderBlock)callback)
{
    NSDictionary<NSNumber *, MPAttributionResult *> *attributions = [[MParticle sharedInstance]attributionInfo];
    NSMutableDictionary*dictionary = [[NSMutableDictionary alloc]init];
    for (NSNumber *kitId in attributions) {
        MPAttributionResult *attributionResult = attributions[kitId];
        NSMutableDictionary *attributionDict = [[NSMutableDictionary alloc]initWithCapacity:2];
        if (attributionResult.linkInfo != nil) {
            attributionDict[@"linkParameters"] = attributionResult.linkInfo;
        }
        if (attributionResult.kitCode != nil) {
            attributionDict[@"kitId"] = attributionResult.kitCode;
        }
        dictionary[[kitId stringValue]] = attributionDict;
    }
    callback(@[dictionary]);
}

RCT_EXPORT_METHOD(setUserAttribute:(NSString *)mpid key:(NSString *)key value:(NSString *)value)
{
    MParticleUser *selectedUser = [[MParticleUser alloc] init];
    selectedUser.userId = [NSNumber numberWithLong:mpid.longLongValue];
    [selectedUser setUserAttribute:key
                             value:value];
}

RCT_EXPORT_METHOD(setUserAttributeArray:(NSString *)mpid key:(NSString *)key value:(NSArray *)value)
{
    MParticleUser *selectedUser = [[MParticleUser alloc] init];
    selectedUser.userId = [NSNumber numberWithLong:mpid.longLongValue];
    [selectedUser setUserAttributeList:key
                                values:value];
}

RCT_EXPORT_METHOD(getUserAttributes:(NSString *)mpid callback:(RCTResponseSenderBlock)callback)
{
    MParticleUser *selectedUser = [[MParticleUser alloc] init];
    selectedUser.userId = [NSNumber numberWithLong:mpid.longLongValue];
    NSDictionary *attributes = [selectedUser userAttributes] ?: @{};
    callback(@[[NSNull null], attributes]);
}

RCT_EXPORT_METHOD(setUserTag:(NSString *)mpid tag:(NSString *)tag)
{
    MParticleUser *selectedUser = [[MParticleUser alloc] init];
    selectedUser.userId = [NSNumber numberWithLong:mpid.longLongValue];
    [selectedUser setUserTag:tag];
}

RCT_EXPORT_METHOD(removeUserAttribute:(NSString *)mpid key:(NSString *)key)
{
    MParticleUser *selectedUser = [[MParticleUser alloc] init];
    selectedUser.userId = [NSNumber numberWithLong:mpid.longLongValue];
    [selectedUser removeUserAttribute:key];
}

RCT_EXPORT_METHOD(incrementUserAttribute:(NSString *)mpid key:(NSString *)key value:(double)value)
{
    MParticleUser *selectedUser = [[MParticleUser alloc] init];
    selectedUser.userId = [NSNumber numberWithLong:mpid.longLongValue];
    [selectedUser incrementUserAttribute:key
                            byValue:@(value)];
}

RCT_EXPORT_METHOD(identify:(MPIdentityApiRequest *)identityRequest completion:(RCTResponseSenderBlock)completion)
{
    [[[MParticle sharedInstance] identity] identify:identityRequest completion:^(MPIdentityApiResult * _Nullable apiResult, NSError * _Nullable error) {
        NSMutableDictionary *reactError;
        if (error) {
            reactError = [[NSMutableDictionary alloc] initWithCapacity:4];
            MPIdentityHTTPErrorResponse *response = error.userInfo[mParticleIdentityErrorKey];

            if ([response isKindOfClass:[NSString class]]) {
                [reactError setObject:response forKey:@"message"];
            } else {
                if ([NSNumber numberWithLong:response.httpCode] != nil) {
                    [reactError setObject:[NSNumber numberWithLong:response.httpCode] forKey:@"httpCode"];
                }

                if ([NSNumber numberWithInteger:response.code] != nil) {
                    [reactError setObject:[NSNumber numberWithInteger:response.code] forKey:@"responseCode"];
                }

                if (response.message != nil) {
                    [reactError setObject:response.message forKey:@"message"];
                }
            }
            if (apiResult != nil) {
                completion(@[reactError, apiResult.user.userId.stringValue, apiResult.previousUser.userId.stringValue]);
            } else {
                completion(@[reactError, @0]);
            }
        } else {
            completion(@[[NSNull null], apiResult.user.userId.stringValue, apiResult.previousUser.userId.stringValue]);
        }
    }];
}

RCT_EXPORT_METHOD(login:(MPIdentityApiRequest *)identityRequest completion:(RCTResponseSenderBlock)completion)
{
    [[[MParticle sharedInstance] identity] login:identityRequest completion:^(MPIdentityApiResult * _Nullable apiResult, NSError * _Nullable error) {
        NSMutableDictionary *reactError;
        if (error) {
            reactError = [[NSMutableDictionary alloc] initWithCapacity:4];
            MPIdentityHTTPErrorResponse *response = error.userInfo[mParticleIdentityErrorKey];

            if ([response isKindOfClass:[NSString class]]) {
                [reactError setObject:response forKey:@"message"];
            } else {
                if ([NSNumber numberWithLong:response.httpCode] != nil) {
                    [reactError setObject:[NSNumber numberWithLong:response.httpCode] forKey:@"httpCode"];
                }

                if ([NSNumber numberWithInteger:response.code] != nil) {
                    [reactError setObject:[NSNumber numberWithInteger:response.code] forKey:@"responseCode"];
                }

                if (response.message != nil) {
                    [reactError setObject:response.message forKey:@"message"];
                }
            }
            if (apiResult != nil) {
                completion(@[reactError, apiResult.user.userId.stringValue, apiResult.previousUser.userId.stringValue]);
            } else {
                completion(@[reactError, @0]);
            }
        } else {
            completion(@[[NSNull null], apiResult.user.userId.stringValue, apiResult.previousUser.userId.stringValue]);
        }
    }];
}

RCT_EXPORT_METHOD(logout:(MPIdentityApiRequest *)identityRequest completion:(RCTResponseSenderBlock)completion)
{
    [[[MParticle sharedInstance] identity] logout:identityRequest completion:^(MPIdentityApiResult * _Nullable apiResult, NSError * _Nullable error) {
        NSMutableDictionary *reactError;
        if (error) {
            reactError = [[NSMutableDictionary alloc] initWithCapacity:4];
            MPIdentityHTTPErrorResponse *response = error.userInfo[mParticleIdentityErrorKey];

            if ([response isKindOfClass:[NSString class]]) {
                [reactError setObject:response forKey:@"message"];
            } else {
                if ([NSNumber numberWithLong:response.httpCode] != nil) {
                    [reactError setObject:[NSNumber numberWithLong:response.httpCode] forKey:@"httpCode"];
                }

                if ([NSNumber numberWithInteger:response.code] != nil) {
                    [reactError setObject:[NSNumber numberWithInteger:response.code] forKey:@"responseCode"];
                }

                if (response.message != nil) {
                    [reactError setObject:response.message forKey:@"message"];
                }
            }
            if (apiResult != nil) {
                completion(@[reactError, apiResult.user.userId.stringValue, apiResult.previousUser.userId.stringValue]);
            } else {
                completion(@[reactError, @0]);
            }
        } else {
            completion(@[[NSNull null], apiResult.user.userId.stringValue, apiResult.previousUser.userId.stringValue]);
        }
    }];
}

RCT_EXPORT_METHOD(modify:(MPIdentityApiRequest *)identityRequest completion:(RCTResponseSenderBlock)completion)
{
    [[[MParticle sharedInstance] identity] modify:identityRequest completion:^(MPIdentityApiResult * _Nullable apiResult, NSError * _Nullable error) {
        NSMutableDictionary *reactError;
        if (error) {
            reactError = [[NSMutableDictionary alloc] initWithCapacity:4];
            MPIdentityHTTPErrorResponse *response = error.userInfo[mParticleIdentityErrorKey];

            if ([response isKindOfClass:[NSString class]]) {
                [reactError setObject:response forKey:@"message"];
            } else {
                if ([NSNumber numberWithLong:response.httpCode] != nil) {
                    [reactError setObject:[NSNumber numberWithLong:response.httpCode] forKey:@"httpCode"];
                }

                if ([NSNumber numberWithInteger:response.code] != nil) {
                    [reactError setObject:[NSNumber numberWithInteger:response.code] forKey:@"responseCode"];
                }

                if (response.message != nil) {
                    [reactError setObject:response.message forKey:@"message"];
                }
            }
            if (apiResult != nil) {
                completion(@[reactError, apiResult.user.userId.stringValue, [NSNull null]]);
            } else {
                completion(@[reactError, @0]);
            }
        } else {
            completion(@[[NSNull null], apiResult.user.userId.stringValue, [NSNull null]]);
        }
    }];
}

RCT_EXPORT_METHOD(aliasUsers:(MPAliasRequest *) aliasRequest completion:(RCTResponseSenderBlock)completion)
{
    BOOL success = [[[MParticle sharedInstance] identity] aliasUsers:aliasRequest];
    completion(@[[NSNull null], success ? @"true" : @"false"]);
}

RCT_EXPORT_METHOD(getCurrentUserWithCompletion:(RCTResponseSenderBlock)callback)
{
    callback(@[[NSNull null], [[[MParticle sharedInstance] identity] currentUser].userId.stringValue]);
}

RCT_EXPORT_METHOD(getUserIdentities:(NSString *)mpid callback:(RCTResponseSenderBlock)callback)
{
    MParticleUser *selectedUser = [[MParticleUser alloc] init];
    selectedUser.userId = [NSNumber numberWithLong:mpid.longLongValue];
    NSDictionary<NSNumber *, NSString *> *identities = [selectedUser identities];
    NSMutableDictionary<NSString *, NSString *> *result =
        [NSMutableDictionary dictionaryWithCapacity:identities.count];
    for (id key in identities) {
        NSString *keyString = [key isKindOfClass:[NSString class]]
            ? (NSString *)key
            : ([key respondsToSelector:@selector(stringValue)] ? [key stringValue] : [key description]);
        if (keyString != nil && identities[key] != nil) {
            result[keyString] = identities[key];
        }
    }
    callback(@[[NSNull null], result]);
}

RCT_EXPORT_METHOD(getFirstSeen:(NSString *)mpid callback:(RCTResponseSenderBlock)callback)
{
    MParticleUser *selectedUser = [[MParticleUser alloc] init];
    selectedUser.userId = [NSNumber numberWithLong:mpid.longLongValue];
    callback(@[[NSNull null], [selectedUser firstSeen]]);
}

RCT_EXPORT_METHOD(getLastSeen:(NSString *)mpid callback:(RCTResponseSenderBlock)callback)
{
    MParticleUser *selectedUser = [[MParticleUser alloc] init];
    selectedUser.userId = [NSNumber numberWithLong:mpid.longLongValue];
    callback(@[[NSNull null], [selectedUser lastSeen]]);
}

RCT_EXPORT_METHOD(getSession:(RCTResponseSenderBlock)completion)
{
    MParticleSession *session = [MParticle sharedInstance].currentSession;
    if (session && session.UUID) {
        completion(@[session.UUID]);
    } else {
        completion(@[[NSNull null]]);
    }
}

// New Architecture Protocol Methods - Incompatible types only
#ifdef RCT_NEW_ARCH_ENABLED

- (void)aliasUsers:(JS::NativeMParticle::AliasRequest &)aliasRequest callback:(RCTResponseSenderBlock)callback {
    // Create MPAliasRequest directly from JS struct
    NSString *destinationMpidString = aliasRequest.destinationMpid();
    NSString *sourceMpidString = aliasRequest.sourceMpid();
    NSNumber *destinationMpid = [NSNumber numberWithLong:destinationMpidString.longLongValue];
    NSNumber *sourceMpid = [NSNumber numberWithLong:sourceMpidString.longLongValue];

    MPAliasRequest *request;
    if (aliasRequest.startTime().has_value() && aliasRequest.endTime().has_value()) {
        NSDate *startDate = [NSDate dateWithTimeIntervalSince1970:aliasRequest.startTime().value() / 1000.0];
        NSDate *endDate = [NSDate dateWithTimeIntervalSince1970:aliasRequest.endTime().value() / 1000.0];
        request = [MPAliasRequest requestWithSourceMPID:sourceMpid destinationMPID:destinationMpid startTime:startDate endTime:endDate];
    } else {
        MParticleUser *destinationUser = [[MParticleUser alloc] init];
        MParticleUser *sourceUser = [[MParticleUser alloc] init];
        destinationUser.userId = destinationMpid;
        sourceUser.userId = sourceMpid;
        request = [MPAliasRequest requestWithSourceUser:sourceUser destinationUser:destinationUser];
    }

    BOOL success = [[[MParticle sharedInstance] identity] aliasUsers:request];
    callback(@[[NSNull null], success ? @"true" : @"false"]);
}

- (void)identify:(NSDictionary *)identityRequest callback:(RCTResponseSenderBlock)callback {
    [self performIdentityRequest:identityRequest callback:callback requestType:@"identify"];
}

- (void)login:(NSDictionary *)identityRequest callback:(RCTResponseSenderBlock)callback {
    [self performIdentityRequest:identityRequest callback:callback requestType:@"login"];
}

- (void)logout:(NSDictionary *)identityRequest callback:(RCTResponseSenderBlock)callback {
    [self performIdentityRequest:identityRequest callback:callback requestType:@"logout"];
}

- (void)modify:(NSDictionary *)identityRequest callback:(RCTResponseSenderBlock)callback {
    [self performIdentityRequest:identityRequest callback:callback requestType:@"modify"];
}

- (void)logMPEvent:(JS::NativeMParticle::Event &)event {
    // Create MPEvent directly from JS struct
    NSString *eventName = event.name() ?: @"";
    MPEventType eventType = event.type().has_value() ? (MPEventType)event.type().value() : MPEventTypeOther;

    MPEvent *mpEvent = [[MPEvent alloc] initWithName:eventName type:eventType];

    if (event.info()) {
        mpEvent.customAttributes = RNMParticleEventAttributes((NSDictionary *)event.info());
    }

    if (event.duration().has_value()) {
        mpEvent.duration = @(event.duration().value());
    }

    if (event.startTime().has_value()) {
        mpEvent.startTime = [NSDate dateWithTimeIntervalSince1970:event.startTime().value() / 1000.0];
    }

    if (event.endTime().has_value()) {
        mpEvent.endTime = [NSDate dateWithTimeIntervalSince1970:event.endTime().value() / 1000.0];
    }

    if (event.category()) {
        mpEvent.category = event.category();
    }

    if (event.customFlags()) {
        NSDictionary *dictFlags = (NSDictionary *)event.customFlags();
        for (NSString *key in dictFlags) {
            NSString *value = dictFlags[key];
            [mpEvent addCustomFlag:value withKey:key];
        }
    }

    [[MParticle sharedInstance] logEvent:mpEvent];
}

- (void)logCommerceEvent:(JS::NativeMParticle::CommerceEvent &)commerceEvent {
    // Create MPCommerceEvent directly from JS struct
    MPCommerceEvent *mpCommerceEvent = [[MPCommerceEvent alloc] init];

    if (commerceEvent.productActionType().has_value()) {
        mpCommerceEvent.action = [RCTConvert MPCommerceEventAction:@(commerceEvent.productActionType().value())];
    }

    if (commerceEvent.promotionActionType().has_value()) {
        MPPromotionAction promotionAction =
            [RCTConvert MPPromotionAction:@(commerceEvent.promotionActionType().value())];
        mpCommerceEvent.promotionContainer =
            [[MPPromotionContainer alloc] initWithAction:promotionAction promotion:nil];

        if (commerceEvent.promotions().has_value()) {
            auto promotionsVector = commerceEvent.promotions().value();
            NSMutableArray *promotionDicts = [[NSMutableArray alloc] init];
            for (size_t i = 0; i < promotionsVector.size(); i++) {
                auto promotionStruct = promotionsVector[i];
                NSMutableDictionary *promotionDict = [[NSMutableDictionary alloc] init];
                if (promotionStruct.id_()) promotionDict[@"id"] = promotionStruct.id_();
                if (promotionStruct.name()) promotionDict[@"name"] = promotionStruct.name();
                if (promotionStruct.creative()) promotionDict[@"creative"] = promotionStruct.creative();
                if (promotionStruct.position()) promotionDict[@"position"] = promotionStruct.position();
                [promotionDicts addObject:promotionDict];
            }
            [self addPromotionsFromDicts:promotionDicts toCommerceEvent:mpCommerceEvent];
        }
    }

    if (commerceEvent.products().has_value()) {
        // Convert products array from LazyVector
        auto productsVector = commerceEvent.products().value();
        NSMutableArray *productsArray = [[NSMutableArray alloc] init];
        for (size_t i = 0; i < productsVector.size(); i++) {
            auto productStruct = productsVector[i];
            // Convert JS Product struct to dictionary
            NSMutableDictionary *productDict = [[NSMutableDictionary alloc] init];
            if (productStruct.name()) productDict[@"name"] = productStruct.name();
            if (productStruct.sku()) productDict[@"sku"] = productStruct.sku();
            productDict[@"price"] = @(productStruct.price());
            if (productStruct.quantity().has_value()) productDict[@"quantity"] = @(productStruct.quantity().value());
            if (productStruct.brand()) productDict[@"brand"] = productStruct.brand();
            if (productStruct.couponCode()) productDict[@"couponCode"] = productStruct.couponCode();
            if (productStruct.position().has_value()) productDict[@"position"] = @(productStruct.position().value());
            if (productStruct.category()) productDict[@"category"] = productStruct.category();
            if (productStruct.variant()) productDict[@"variant"] = productStruct.variant();
            if (productStruct.customAttributes()) productDict[@"customAttributes"] = productStruct.customAttributes();

            MPProduct *product = [self createMPProductFromDict:productDict];
            if (product) {
                [productsArray addObject:product];
            }
        }
        [mpCommerceEvent addProducts:productsArray];
    }

    if (commerceEvent.impressions().has_value()) {
        auto impressionsVector = commerceEvent.impressions().value();
        for (size_t j = 0; j < impressionsVector.size(); j++) {
            auto impressionStruct = impressionsVector[j];
            NSString *listName = impressionStruct.impressionListName();
            if (!listName) {
                continue;
            }
            auto productsInImpression = impressionStruct.products();
            for (size_t k = 0; k < productsInImpression.size(); k++) {
                auto productStruct = productsInImpression[k];
                NSMutableDictionary *productDict = [[NSMutableDictionary alloc] init];
                if (productStruct.name()) productDict[@"name"] = productStruct.name();
                if (productStruct.sku()) productDict[@"sku"] = productStruct.sku();
                productDict[@"price"] = @(productStruct.price());
                if (productStruct.quantity().has_value()) productDict[@"quantity"] = @(productStruct.quantity().value());
                if (productStruct.brand()) productDict[@"brand"] = productStruct.brand();
                if (productStruct.couponCode()) productDict[@"couponCode"] = productStruct.couponCode();
                if (productStruct.position().has_value()) productDict[@"position"] = @(productStruct.position().value());
                if (productStruct.category()) productDict[@"category"] = productStruct.category();
                if (productStruct.variant()) productDict[@"variant"] = productStruct.variant();
                if (productStruct.customAttributes()) productDict[@"customAttributes"] = productStruct.customAttributes();

                MPProduct *product = [self createMPProductFromDict:productDict];
                if (product) {
                    [mpCommerceEvent addImpression:product listName:listName];
                }
            }
        }
    }

    if (commerceEvent.transactionAttributes().has_value()) {
        // Create transaction attributes from the struct
        auto transactionAttrs = commerceEvent.transactionAttributes().value();
        MPTransactionAttributes *transaction = [[MPTransactionAttributes alloc] init];

        if (transactionAttrs.transactionId()) {
            transaction.transactionId = transactionAttrs.transactionId();
        }
        if (transactionAttrs.affiliation()) {
            transaction.affiliation = transactionAttrs.affiliation();
        }
        if (transactionAttrs.revenue().has_value()) {
            transaction.revenue = @(transactionAttrs.revenue().value());
        }
        if (transactionAttrs.shipping().has_value()) {
            transaction.shipping = @(transactionAttrs.shipping().value());
        }
        if (transactionAttrs.tax().has_value()) {
            transaction.tax = @(transactionAttrs.tax().value());
        }
        if (transactionAttrs.couponCode()) {
            transaction.couponCode = transactionAttrs.couponCode();
        }

        mpCommerceEvent.transactionAttributes = transaction;
    }

    if (commerceEvent.customAttributes()) {
        mpCommerceEvent.customAttributes =
            RNMParticleEventAttributes((NSDictionary *)commerceEvent.customAttributes());
    }

    NSMutableDictionary *metadata = [[NSMutableDictionary alloc] init];
    if (commerceEvent.currency()) metadata[@"currency"] = commerceEvent.currency();
    if (commerceEvent.checkoutOptions()) metadata[@"checkoutOptions"] = commerceEvent.checkoutOptions();
    if (commerceEvent.productActionListName()) metadata[@"productActionListName"] = commerceEvent.productActionListName();
    if (commerceEvent.productActionListSource()) metadata[@"productActionListSource"] = commerceEvent.productActionListSource();
    if (commerceEvent.screenName()) metadata[@"screenName"] = commerceEvent.screenName();
    if (commerceEvent.checkoutStep().has_value()) metadata[@"checkoutStep"] = @(commerceEvent.checkoutStep().value());
    if (commerceEvent.nonInteractive().has_value()) metadata[@"nonInteractive"] = @(commerceEvent.nonInteractive().value());
    if (commerceEvent.shouldUploadEvent().has_value()) metadata[@"shouldUploadEvent"] = @(commerceEvent.shouldUploadEvent().value());
    [self applyCommerceEventMetadata:mpCommerceEvent fromDictionary:metadata];

    [[MParticle sharedInstance] logEvent:mpCommerceEvent];
}

- (void)addGDPRConsentState:(JS::NativeMParticle::GDPRConsent &)consent purpose:(NSString *)purpose {
    // Create MPGDPRConsent directly from JS struct
    MPGDPRConsent *gdprConsent = [[MPGDPRConsent alloc] init];

    if (consent.consented().has_value()) {
        gdprConsent.consented = consent.consented().value();
    }

    if (consent.document()) {
        gdprConsent.document = consent.document();
    }

    if (consent.timestamp().has_value()) {
        gdprConsent.timestamp = [NSDate dateWithTimeIntervalSince1970:consent.timestamp().value() / 1000.0];
    }

    if (consent.location()) {
        gdprConsent.location = consent.location();
    }

    if (consent.hardwareId()) {
        gdprConsent.hardwareId = consent.hardwareId();
    }

    MParticleUser *user = [MParticle sharedInstance].identity.currentUser;
    MPConsentState *consentState = user.consentState ? user.consentState : [[MPConsentState alloc] init];
    [consentState addGDPRConsentState:gdprConsent purpose:purpose];
    user.consentState = consentState;
}

- (void)setCCPAConsentState:(JS::NativeMParticle::CCPAConsent &)consent {
    // Create MPCCPAConsent directly from JS struct
    MPCCPAConsent *ccpaConsent = [[MPCCPAConsent alloc] init];

    if (consent.consented().has_value()) {
        ccpaConsent.consented = consent.consented().value();
    }

    if (consent.document()) {
        ccpaConsent.document = consent.document();
    }

    if (consent.timestamp().has_value()) {
        ccpaConsent.timestamp = [NSDate dateWithTimeIntervalSince1970:consent.timestamp().value() / 1000.0];
    }

    if (consent.location()) {
        ccpaConsent.location = consent.location();
    }

    if (consent.hardwareId()) {
        ccpaConsent.hardwareId = consent.hardwareId();
    }

    MParticleUser *user = [MParticle sharedInstance].identity.currentUser;
    MPConsentState *consentState = user.consentState ? user.consentState : [[MPConsentState alloc] init];
    [consentState setCCPAConsentState:ccpaConsent];
    user.consentState = consentState;
}

- (void)setDeviceConsentState:(JS::NativeMParticle::DeviceConsentState &)consentState {
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];
    id gdpr = consentState.gdpr();
    if (gdpr != nil && gdpr != (id)[NSNull null]) {
        dict[@"gdpr"] = gdpr;
    }
    if (consentState.ccpa().has_value()) {
        dict[@"ccpa"] = RNMParticleCCPAConsentStructToDict(consentState.ccpa().value());
    }
    MPConsentState *state = [RCTConvert MPConsentState:dict];
    [MParticle sharedInstance].deviceConsentState = RNMParticleIsEmptyConsentState(state) ? nil : state;
}

- (void)clearDeviceConsentState {
    [MParticle sharedInstance].deviceConsentState = nil;
}

- (void)getDeviceConsentState:(RCTResponseSenderBlock)callback {
    MPConsentState *deviceConsent = [MParticle sharedInstance].deviceConsentState;
    if (deviceConsent == nil) {
        callback(@[[NSNull null]]);
        return;
    }
    NSDictionary *consentDict = [RNMParticle consentStateToDictionary:deviceConsent];
    callback(@[consentDict ?: [NSNull null]]);
}
#else

RCT_EXPORT_METHOD(logMPEvent:(MPEvent *)event)
{
    [[MParticle sharedInstance] logEvent:event];
}

RCT_EXPORT_METHOD(logCommerceEvent:(MPCommerceEvent *)commerceEvent)
{
    // `logCommerceEvent:` was removed from the public MParticle interface in
    // mParticle-Apple-SDK 9.0. `logEvent:` takes any MPBaseEvent subclass and
    // dispatches commerce events identically. Matches the New Arch path above.
    [[MParticle sharedInstance] logEvent:commerceEvent];
}

RCT_EXPORT_METHOD(addGDPRConsentState:(MPGDPRConsent *)gdprConsentState purpose:(NSString *)purpose)
{
    MParticleUser *user = [MParticle sharedInstance].identity.currentUser;

    MPConsentState *consentState = user.consentState ? user.consentState : [[MPConsentState alloc] init];
    [consentState addGDPRConsentState:gdprConsentState purpose:purpose];
    user.consentState = consentState;
}

RCT_EXPORT_METHOD(setCCPAConsentState:(MPCCPAConsent *)consent)
{
    MParticleUser *user = [MParticle sharedInstance].identity.currentUser;

    MPConsentState *consentState = user.consentState ? user.consentState : [[MPConsentState alloc] init];
    [consentState setCCPAConsentState:consent];
    user.consentState = consentState;
}

RCT_EXPORT_METHOD(setDeviceConsentState:(NSDictionary *)consentState)
{
    if (consentState == nil || consentState == (id)[NSNull null]) {
        return;
    }
    MPConsentState *state = [RCTConvert MPConsentState:consentState];
    [MParticle sharedInstance].deviceConsentState = RNMParticleIsEmptyConsentState(state) ? nil : state;
}

RCT_EXPORT_METHOD(clearDeviceConsentState)
{
    [MParticle sharedInstance].deviceConsentState = nil;
}

RCT_EXPORT_METHOD(getDeviceConsentState:(RCTResponseSenderBlock)callback)
{
    MPConsentState *deviceConsent = [MParticle sharedInstance].deviceConsentState;
    if (deviceConsent == nil) {
        callback(@[[NSNull null]]);
        return;
    }
    NSDictionary *consentDict = [RNMParticle consentStateToDictionary:deviceConsent];
    callback(@[consentDict ?: [NSNull null]]);
}

#endif

// Helper method to create MPProduct from dictionary
- (MPProduct *)createMPProductFromDict:(NSDictionary *)productDict {
    NSString *name = productDict[@"name"];
    NSString *sku = productDict[@"sku"];
    NSNumber *price = productDict[@"price"];

    if (!name || !sku || !price) {
        return nil;
    }

    MPProduct *product = [[MPProduct alloc] initWithName:name sku:sku quantity:@1 price:price];

    if (productDict[@"quantity"]) {
        product.quantity = productDict[@"quantity"];
    }
    if (productDict[@"brand"]) {
        product.brand = productDict[@"brand"];
    }
    if (productDict[@"couponCode"]) {
        product.couponCode = productDict[@"couponCode"];
    }
    if (productDict[@"position"]) {
        product.position = [productDict[@"position"] integerValue];
    }
    if (productDict[@"category"]) {
        product.category = productDict[@"category"];
    }
    if (productDict[@"variant"]) {
        product.variant = productDict[@"variant"];
    }
    NSDictionary<NSString *, NSString *> *customAttributes =
        RNMParticleStringAttributes(productDict[@"customAttributes"]);
    for (NSString *key in customAttributes) {
        [product setObject:customAttributes[key] forKeyedSubscript:key];
    }

    return product;
}

- (void)applyCommerceEventMetadata:(MPCommerceEvent *)event fromDictionary:(NSDictionary *)dict {
    if (event == nil || ![dict isKindOfClass:[NSDictionary class]]) {
        return;
    }

    if (dict[@"checkoutOptions"] && dict[@"checkoutOptions"] != [NSNull null]) {
        event.checkoutOptions = dict[@"checkoutOptions"];
    }
    if (dict[@"currency"] && dict[@"currency"] != [NSNull null]) {
        event.currency = dict[@"currency"];
    }
    if (dict[@"productActionListName"] && dict[@"productActionListName"] != [NSNull null]) {
        event.productListName = dict[@"productActionListName"];
    }
    if (dict[@"productActionListSource"] && dict[@"productActionListSource"] != [NSNull null]) {
        event.productListSource = dict[@"productActionListSource"];
    }
    if (dict[@"screenName"] && dict[@"screenName"] != [NSNull null]) {
        event.screenName = dict[@"screenName"];
    }
    if (dict[@"checkoutStep"] && dict[@"checkoutStep"] != [NSNull null]) {
        event.checkoutStep = [dict[@"checkoutStep"] intValue];
    }
    if (dict[@"nonInteractive"] && dict[@"nonInteractive"] != [NSNull null]) {
        event.nonInteractive = [dict[@"nonInteractive"] boolValue];
    }
    if (dict[@"shouldUploadEvent"] && dict[@"shouldUploadEvent"] != [NSNull null]) {
        event.shouldUploadEvent = [dict[@"shouldUploadEvent"] boolValue];
    }
}

- (void)addPromotionsFromDicts:(NSArray *)promotionDicts toCommerceEvent:(MPCommerceEvent *)event {
    if (event.promotionContainer == nil || ![promotionDicts isKindOfClass:[NSArray class]]) {
        return;
    }

    for (id promotionJSON in promotionDicts) {
        MPPromotion *promotion = [RCTConvert MPPromotion:promotionJSON];
        if (promotion) {
            [event.promotionContainer addPromotion:promotion];
        }
    }
}

- (MPIdentityApiRequest *)MPIdentityApiRequestFromDict:(NSDictionary *)dict {
    if ([dict isKindOfClass:MPIdentityApiRequest.class]) {
        return (MPIdentityApiRequest*)dict;
    }
    MPIdentityApiRequest *request = [MPIdentityApiRequest requestWithEmptyUser];

    for (NSString *key in dict) {
        id value = dict[key];
        if (value == [NSNull null]) {
            continue;
        }
        
        if ([key isEqualToString:@"email"]) {
            request.email = (NSString *)value;
        } else if ([key isEqualToString:@"customerId"]) {
            request.customerId = (NSString *)value;
        } else if ([RNMParticle isNumericIdentityKey:key]) {
            MPIdentity identityType = (MPIdentity)[key integerValue];
            [request setIdentity:(NSString *)value identityType:identityType];
        }
    }
    return request;
}

// Private helper method for identity requests
- (void)performIdentityRequest:(NSDictionary *)identityRequest callback:(RCTResponseSenderBlock)callback requestType:(NSString *)requestType {
    MPIdentityApiRequest *request = [self MPIdentityApiRequestFromDict:identityRequest];

    void (^completion)(MPIdentityApiResult * _Nullable, NSError * _Nullable) = ^(MPIdentityApiResult * _Nullable apiResult, NSError * _Nullable error) {
        if (error) {
            NSMutableDictionary *reactError = [[NSMutableDictionary alloc] initWithCapacity:4];
            MPIdentityHTTPErrorResponse *response = error.userInfo[mParticleIdentityErrorKey];
            if ([response isKindOfClass:[NSString class]]) {
                [reactError setObject:response forKey:@"message"];
            } else {
                if ([NSNumber numberWithLong:response.httpCode] != nil) {
                    [reactError setObject:[NSNumber numberWithLong:response.httpCode] forKey:@"httpCode"];
                }
                if ([NSNumber numberWithInteger:response.code] != nil) {
                    [reactError setObject:[NSNumber numberWithInteger:response.code] forKey:@"responseCode"];
                }
                if (response.message != nil) {
                    [reactError setObject:response.message forKey:@"message"];
                }
            }
            if (apiResult != nil) {
                if ([requestType isEqualToString:@"modify"]) {
                    callback(@[reactError, apiResult.user.userId.stringValue, [NSNull null]]);
                } else {
                    callback(@[reactError, apiResult.user.userId.stringValue, apiResult.previousUser.userId.stringValue]);
                }
            } else {
                callback(@[reactError, @0]);
            }
        } else {
            if ([requestType isEqualToString:@"modify"]) {
                callback(@[[NSNull null], apiResult.user.userId.stringValue, [NSNull null]]);
            } else {
                callback(@[[NSNull null], apiResult.user.userId.stringValue, apiResult.previousUser.userId.stringValue]);
            }
        }
    };

    if ([requestType isEqualToString:@"identify"]) {
        [[[MParticle sharedInstance] identity] identify:request completion:completion];
    } else if ([requestType isEqualToString:@"login"]) {
        [[[MParticle sharedInstance] identity] login:request completion:completion];
    } else if ([requestType isEqualToString:@"logout"]) {
        [[[MParticle sharedInstance] identity] logout:request completion:completion];
    } else if ([requestType isEqualToString:@"modify"]) {
        [[[MParticle sharedInstance] identity] modify:request completion:completion];
    }
}

#ifdef RCT_NEW_ARCH_ENABLED
- (std::shared_ptr<facebook::react::TurboModule>)getTurboModule:(const facebook::react::ObjCTurboModule::InitParams &)params {
    return std::make_shared<facebook::react::NativeMParticleSpecJSI>(params);
}
#endif

+ (BOOL)isNumericIdentityKey:(NSString *)key {
    static NSCharacterSet *numericSet = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        numericSet = [NSCharacterSet decimalDigitCharacterSet];
    });
    
    NSCharacterSet *keyCharacterSet = [NSCharacterSet characterSetWithCharactersInString:key];
    return [numericSet isSupersetOfSet:keyCharacterSet];
}

+ (NSDictionary *)consentStateToDictionary:(MPConsentState *)consentState
{
    if (consentState == nil) {
        return nil;
    }

    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    NSDictionary<NSString *, MPGDPRConsent *> *gdprState = consentState.gdprConsentState;
    if (gdprState.count > 0) {
        NSMutableDictionary *gdpr = [NSMutableDictionary dictionaryWithCapacity:gdprState.count];
        for (NSString *purpose in gdprState) {
            MPGDPRConsent *consent = gdprState[purpose];
            NSMutableDictionary *consentDict = [NSMutableDictionary dictionary];
            consentDict[@"consented"] = @(consent.consented);
            if (consent.document) {
                consentDict[@"document"] = consent.document;
            }
            if (consent.timestamp) {
                consentDict[@"timestamp"] = @((long long)([consent.timestamp timeIntervalSince1970] * 1000));
            }
            if (consent.location) {
                consentDict[@"location"] = consent.location;
            }
            if (consent.hardwareId) {
                consentDict[@"hardwareId"] = consent.hardwareId;
            }
            gdpr[purpose] = consentDict;
        }
        result[@"gdpr"] = gdpr;
    }

    MPCCPAConsent *ccpa = consentState.ccpaConsentState;
    if (ccpa != nil) {
        NSMutableDictionary *ccpaDict = [NSMutableDictionary dictionary];
        ccpaDict[@"consented"] = @(ccpa.consented);
        if (ccpa.document) {
            ccpaDict[@"document"] = ccpa.document;
        }
        if (ccpa.timestamp) {
            ccpaDict[@"timestamp"] = @((long long)([ccpa.timestamp timeIntervalSince1970] * 1000));
        }
        if (ccpa.location) {
            ccpaDict[@"location"] = ccpa.location;
        }
        if (ccpa.hardwareId) {
            ccpaDict[@"hardwareId"] = ccpa.hardwareId;
        }
        result[@"ccpa"] = ccpaDict;
    }

    return result.count > 0 ? result : nil;
}

@end

typedef NS_ENUM(NSUInteger, MPReactCommerceEventAction) {
    MPReactCommerceEventActionAddToCart = 1,
    MPReactCommerceEventActionRemoveFromCart,
    MPReactCommerceEventActionCheckout,
    MPReactCommerceEventActionCheckoutOptions,
    MPReactCommerceEventActionClick,
    MPReactCommerceEventActionViewDetail,
    MPReactCommerceEventActionPurchase,
    MPReactCommerceEventActionRefund,
    MPReactCommerceEventActionAddToWishList,
    MPReactCommerceEventActionRemoveFromWishlist
};

// JS -> native converters used by both architectures. Keep this as the ONE
// RCTConvert category in this file: two parallel categories used to implement
// the same selectors here, and which implementation won was undefined
// behaviour (see the `RCTConvert (RNMParticle)` interface above).
@implementation RCTConvert (RNMParticle)

+ (MPEvent *)MPEvent:(NSDictionary *)dict {
    MPEvent *event = [[MPEvent alloc] initWithName:dict[@"name"] type:(MPEventType)[dict[@"type"] integerValue]];

    if (dict[@"info"] && dict[@"info"] != [NSNull null]) {
        event.customAttributes = RNMParticleEventAttributes(dict[@"info"]);
    }

    if (dict[@"duration"] && dict[@"duration"] != [NSNull null]) {
        event.duration = @([dict[@"duration"] doubleValue]);
    }

    if (dict[@"startTime"] && dict[@"startTime"] != [NSNull null]) {
        event.startTime = [NSDate dateWithTimeIntervalSince1970:[dict[@"startTime"] doubleValue] / 1000.0];
    }

    if (dict[@"endTime"] && dict[@"endTime"] != [NSNull null]) {
        event.endTime = [NSDate dateWithTimeIntervalSince1970:[dict[@"endTime"] doubleValue] / 1000.0];
    }

    if (dict[@"category"] && dict[@"category"] != [NSNull null]) {
        event.category = dict[@"category"];
    }

    if (dict[@"shouldUploadEvent"] && dict[@"shouldUploadEvent"] != [NSNull null]) {
        event.shouldUploadEvent = [dict[@"shouldUploadEvent"] boolValue];
    }

    if (dict[@"customFlags"] && dict[@"customFlags"] != [NSNull null]) {
        NSDictionary *dictFlags = (NSDictionary *)dict[@"customFlags"];
        for (NSString *key in dictFlags) {
            NSString *value = dictFlags[key];
            [event addCustomFlag:value withKey:key];
        }
    }

    return event;
}

+ (MPAliasRequest *)MPAliasRequest:(NSDictionary *)dict {
    NSString *sourceMpidString = dict[@"sourceMpid"];
    NSString *destinationMpidString = dict[@"destinationMpid"];
    NSNumber *sourceMpid = [NSNumber numberWithLong:sourceMpidString.longLongValue];
    NSNumber *destinationMpid = [NSNumber numberWithLong:destinationMpidString.longLongValue];

    NSDate *startTime = nil;
    NSDate *endTime = nil;

    if (dict[@"startTime"] && dict[@"startTime"] != [NSNull null]) {
        startTime = [NSDate dateWithTimeIntervalSince1970:[dict[@"startTime"] doubleValue] / 1000.0];
    }

    if (dict[@"endTime"] && dict[@"endTime"] != [NSNull null]) {
        endTime = [NSDate dateWithTimeIntervalSince1970:[dict[@"endTime"] doubleValue] / 1000.0];
    }

    return [MPAliasRequest requestWithSourceMPID:sourceMpid destinationMPID:destinationMpid startTime:startTime endTime:endTime];
}

+ (MPCommerceEvent *)MPCommerceEvent:(id)json {
    BOOL isProductAction = json[@"productActionType"] != nil;
    BOOL isPromotion = json[@"promotionActionType"] != nil;
    BOOL isImpression = json[@"impressions"] != nil;

    NSAssert(isProductAction || isPromotion || isImpression, @"Invalid commerce event");

    MPCommerceEvent *commerceEvent = nil;
    if (isProductAction) {
        MPCommerceEventAction action = [RCTConvert MPCommerceEventAction:json[@"productActionType"]];
        commerceEvent = [[MPCommerceEvent alloc] initWithAction:action];
    }
    else if (isPromotion) {
        MPPromotionContainer *promotionContainer = [RCTConvert MPPromotionContainer:json];
        commerceEvent = [[MPCommerceEvent alloc] initWithPromotionContainer:promotionContainer];
    }
    else {
        commerceEvent = [[MPCommerceEvent alloc] initWithImpressionName:nil product:nil];
    }

    // Explicit JS `null` is treated as absent, never assigned into the
    // NSString * properties. Matches the Android bridge's `?.let` handling.
    commerceEvent.checkoutOptions = RNMParticleNullableString(json[@"checkoutOptions"]);
    commerceEvent.currency = RNMParticleNullableString(json[@"currency"]);
    commerceEvent.productListName = RNMParticleNullableString(json[@"productActionListName"]);
    commerceEvent.productListSource = RNMParticleNullableString(json[@"productActionListSource"]);
    commerceEvent.screenName = RNMParticleNullableString(json[@"screenName"]);
    commerceEvent.transactionAttributes = [RCTConvert MPTransactionAttributes:json[@"transactionAttributes"]];
    commerceEvent.checkoutStep = [json[@"checkoutStep"] intValue];
    commerceEvent.nonInteractive = [json[@"nonInteractive"] boolValue];
    if (json[@"shouldUploadEvent"] != nil) {
        commerceEvent.shouldUploadEvent = [json[@"shouldUploadEvent"] boolValue];
    }
    if (json[@"customAttributes"] != nil) {
        commerceEvent.customAttributes =
            RNMParticleEventAttributes(json[@"customAttributes"]);
    }

    NSMutableArray *products = [NSMutableArray array];
    NSArray *jsonProducts = json[@"products"];
    [jsonProducts enumerateObjectsUsingBlock:^(id  _Nonnull obj, NSUInteger idx, BOOL * _Nonnull stop) {
        MPProduct *product = [RCTConvert MPProduct:obj];
        [products addObject:product];
    }];
    [commerceEvent addProducts:products];

    NSArray *jsonImpressions = json[@"impressions"];
    [jsonImpressions enumerateObjectsUsingBlock:^(NSDictionary *jsonImpression, NSUInteger idx, BOOL * _Nonnull stop) {
        NSString *listName = jsonImpression[@"impressionListName"];
        NSArray *jsonProducts = jsonImpression[@"products"];
        [jsonProducts enumerateObjectsUsingBlock:^(id  _Nonnull jsonProduct, NSUInteger idx, BOOL * _Nonnull stop) {
            MPProduct *product = [RCTConvert MPProduct:jsonProduct];
            [commerceEvent addImpression:product listName:listName];
        }];
    }];

    return commerceEvent;
}

+ (MPPromotionContainer *)MPPromotionContainer:(id)json {
    MPPromotionAction promotionAction = [RCTConvert MPPromotionAction:json[@"promotionActionType"]];
    MPPromotionContainer *promotionContainer = [[MPPromotionContainer alloc] initWithAction:promotionAction promotion:nil];
    NSArray *jsonPromotions = json[@"promotions"];
    [jsonPromotions enumerateObjectsUsingBlock:^(id  _Nonnull obj, NSUInteger idx, BOOL * _Nonnull stop) {
        MPPromotion *promotion = [RCTConvert MPPromotion:obj];
        [promotionContainer addPromotion:promotion];
    }];

    return promotionContainer;
}

+ (MPPromotion *)MPPromotion:(id)json {
    MPPromotion *promotion = [[MPPromotion alloc] init];
    promotion.creative = json[@"creative"];
    promotion.name = json[@"name"];
    promotion.position = json[@"position"];
    promotion.promotionId = json[@"id"];
    return promotion;
}

+ (MPTransactionAttributes *)MPTransactionAttributes:(id)json {
    MPTransactionAttributes *transactionAttributes = [[MPTransactionAttributes alloc] init];
    transactionAttributes.affiliation = json[@"affiliation"];
    transactionAttributes.couponCode = json[@"couponCode"];
    transactionAttributes.shipping = json[@"shipping"];
    transactionAttributes.tax = json[@"tax"];
    transactionAttributes.revenue = json[@"revenue"];
    transactionAttributes.transactionId = json[@"transactionId"];
    return transactionAttributes;
}

+ (MPProduct *)MPProduct:(id)json {
    MPProduct *product = [[MPProduct alloc] init];
    product.brand = json[@"brand"];
    product.category = json[@"category"];
    product.couponCode = json[@"couponCode"];
    product.name = json[@"name"];
    product.price = json[@"price"];
    product.sku = json[@"sku"];
    product.variant = json[@"variant"];
    product.position = [json[@"position"] intValue];
    product.quantity = @([json[@"quantity"] intValue]);
    NSDictionary *jsonAttributes = json[@"customAttributes"];
    NSDictionary<NSString *, NSString *> *customAttributes =
        RNMParticleStringAttributes(jsonAttributes);
    for (NSString *key in customAttributes) {
        [product setObject:customAttributes[key] forKeyedSubscript:key];
    }
    return product;
}

+ (MPPromotionAction)MPPromotionAction:(NSNumber *)json {
    // JS `PromotionActionType`: View = 0, Click = 1 (js/index.tsx).
    // Apple `MPPromotionAction`: Click = 0, View = 1 (MPPromotion.h).
    switch ([json intValue]) {
        case 0:
            return MPPromotionActionView;
        case 1:
            return MPPromotionActionClick;
        default:
            // Match Android `convertPromotionActionType`: non-zero → Click
            return MPPromotionActionClick;
    }
}

+ (MPCommerceEventAction)MPCommerceEventAction:(NSNumber *)json {
    int actionInt = [json intValue];
    MPCommerceEventAction action;
    switch (actionInt) {
        case MPReactCommerceEventActionAddToCart:
            action = MPCommerceEventActionAddToCart;
            break;

        case MPReactCommerceEventActionRemoveFromCart:
            action = MPCommerceEventActionRemoveFromCart;
            break;

        case MPReactCommerceEventActionCheckout:
            action = MPCommerceEventActionCheckout;
            break;

        case MPReactCommerceEventActionCheckoutOptions:
            action = MPCommerceEventActionCheckoutOptions;
            break;

        case MPReactCommerceEventActionClick:
            action = MPCommerceEventActionClick;
            break;

        case MPReactCommerceEventActionViewDetail:
            action = MPCommerceEventActionViewDetail;
            break;

        case MPReactCommerceEventActionPurchase:
            action = MPCommerceEventActionPurchase;
            break;

        case MPReactCommerceEventActionRefund:
            action = MPCommerceEventActionRefund;
            break;

        case MPReactCommerceEventActionAddToWishList:
            action = MPCommerceEventActionAddToWishList;
            break;

        case MPReactCommerceEventActionRemoveFromWishlist:
            action = MPCommerceEventActionRemoveFromWishlist;
            break;

        default:
            action = MPCommerceEventActionAddToCart;
            NSAssert(NO, @"Invalid commerce event action");
            break;
    }
    return action;
}

+ (MPIdentityApiRequest *)MPIdentityApiRequest:(id)json {
    NSDictionary *dict = json;
    MPIdentityApiRequest *request = [MPIdentityApiRequest requestWithEmptyUser];

    for (NSString *key in dict) {
        id value = dict[key];
        if (value == [NSNull null]) {
            continue;
        }
        
        if ([key isEqualToString:@"email"]) {
            request.email = (NSString *)value;
        } else if ([key isEqualToString:@"customerId"]) {
            request.customerId = (NSString *)value;
        } else if ([RNMParticle isNumericIdentityKey:key]) {
            MPIdentity identityType = (MPIdentity)[key integerValue];
            [request setIdentity:(NSString *)value identityType:identityType];
        }
    }

    return request;
}

+ (MPGDPRConsent *)MPGDPRConsent:(id)json {
    MPGDPRConsent *mpConsent = [[MPGDPRConsent alloc] init];

    mpConsent.consented = [RCTConvert BOOL:json[@"consented"]];
    mpConsent.document = RNMParticleNullableString(json[@"document"]);
    if (json[@"timestamp"] && json[@"timestamp"] != [NSNull null]) {
        mpConsent.timestamp = [NSDate dateWithTimeIntervalSince1970:[json[@"timestamp"] doubleValue] / 1000.0];
    }
    mpConsent.location = RNMParticleNullableString(json[@"location"]);
    mpConsent.hardwareId = RNMParticleNullableString(json[@"hardwareId"]);

    return mpConsent;
}

+ (MPCCPAConsent *)MPCCPAConsent:(id)json {
    MPCCPAConsent *mpConsent = [[MPCCPAConsent alloc] init];

    mpConsent.consented = [RCTConvert BOOL:json[@"consented"]];
    mpConsent.document = RNMParticleNullableString(json[@"document"]);
    if (json[@"timestamp"] && json[@"timestamp"] != [NSNull null]) {
        mpConsent.timestamp = [NSDate dateWithTimeIntervalSince1970:[json[@"timestamp"] doubleValue] / 1000.0];
    }
    mpConsent.location = RNMParticleNullableString(json[@"location"]);
    mpConsent.hardwareId = RNMParticleNullableString(json[@"hardwareId"]);

    return mpConsent;
}

+ (MPConsentState *)MPConsentState:(id)json
{
    if (![json isKindOfClass:[NSDictionary class]]) {
        return nil;
    }

    NSDictionary *dict = (NSDictionary *)json;
    MPConsentState *state = [[MPConsentState alloc] init];
    NSDictionary *gdpr = dict[@"gdpr"];
    if ([gdpr isKindOfClass:[NSDictionary class]]) {
        for (NSString *purpose in gdpr) {
            id consentJson = gdpr[purpose];
            if (consentJson == [NSNull null] || ![consentJson isKindOfClass:[NSDictionary class]]) {
                continue;
            }
            MPGDPRConsent *consent = [RCTConvert MPGDPRConsent:consentJson];
            if (consent != nil) {
                [state addGDPRConsentState:consent purpose:purpose];
            }
        }
    }

    id ccpaJson = dict[@"ccpa"];
    if (ccpaJson != nil && ccpaJson != [NSNull null] && [ccpaJson isKindOfClass:[NSDictionary class]]) {
        MPCCPAConsent *ccpa = [RCTConvert MPCCPAConsent:ccpaJson];
        if (ccpa != nil) {
            [state setCCPAConsentState:ccpa];
        }
    }

    return state;
}

@end
