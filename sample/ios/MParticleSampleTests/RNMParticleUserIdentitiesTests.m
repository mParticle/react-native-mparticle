#import <XCTest/XCTest.h>
#import <objc/runtime.h>
#import "../../../ios/RNMParticle/RNMParticle.h"
#import "../../../ios/RNMParticle/RNMPSDKImports.h"

@interface RNMParticle (UserIdentitiesTests)
- (void)getUserIdentities:(NSString *)mpid callback:(RCTResponseSenderBlock)callback;
@end

static NSDictionary *RNMPStubbedUserIdentities = nil;

@interface MParticleUser (UserIdentitiesTestStub)
- (NSDictionary<NSNumber *, NSString *> *)rnmp_test_identities;
@end

@implementation MParticleUser (UserIdentitiesTestStub)
- (NSDictionary<NSNumber *, NSString *> *)rnmp_test_identities
{
    return RNMPStubbedUserIdentities;
}
@end

@interface RNMParticleUserIdentitiesTests : XCTestCase
@end

@implementation RNMParticleUserIdentitiesTests

- (void)withStubbedIdentities:(NSDictionary *)identities run:(void (^)(void))block
{
    Method originalMethod = class_getInstanceMethod([MParticleUser class], @selector(identities));
    Method stubMethod = class_getInstanceMethod([MParticleUser class], @selector(rnmp_test_identities));
    XCTAssertNotEqual(originalMethod, NULL, @"Expected MParticleUser to implement -identities");
    XCTAssertNotEqual(stubMethod, NULL, @"Expected stub method -rnmp_test_identities");
    if (originalMethod == NULL || stubMethod == NULL) {
        return;
    }

    RNMPStubbedUserIdentities = identities;
    method_exchangeImplementations(originalMethod, stubMethod);
    @try {
        block();
    } @finally {
        method_exchangeImplementations(originalMethod, stubMethod);
        RNMPStubbedUserIdentities = nil;
    }
}

- (void)testGetUserIdentitiesConvertsNumberKeysToStrings
{
    NSDictionary<NSNumber *, NSString *> *stubbed = @{
        @(MPIdentityEmail) : @"user@example.com",
        @(MPIdentityCustomerId) : @"customer-123",
    };

    [self withStubbedIdentities:stubbed run:^{
        RNMParticle *module = [[RNMParticle alloc] init];
        __block NSArray *callbackArgs = nil;

        [module getUserIdentities:@"42" callback:^(NSArray *response) {
            callbackArgs = response;
        }];

        XCTAssertNotNil(callbackArgs);
        XCTAssertEqual(callbackArgs.count, 2U);
        XCTAssertEqualObjects(callbackArgs[0], [NSNull null]);
        XCTAssertTrue([callbackArgs[1] isKindOfClass:[NSDictionary class]]);

        NSDictionary *result = callbackArgs[1];
        XCTAssertEqual(result.count, stubbed.count);
        for (id key in result) {
            XCTAssertTrue([key isKindOfClass:[NSString class]],
                          @"Expected NSString key in getUserIdentities callback dictionary, got %@",
                          NSStringFromClass([key class]));
        }

        NSDictionary<NSString *, NSString *> *expected = @{
            [@(MPIdentityEmail) stringValue] : @"user@example.com",
            [@(MPIdentityCustomerId) stringValue] : @"customer-123",
        };
        XCTAssertEqualObjects(result, expected);
    }];
}

- (void)testGetUserIdentitiesHandlesEmptyAndNilIdentities
{
    for (id stubbed in @[ @{}, [NSNull null] ]) {
        NSDictionary *identities = (stubbed == [NSNull null]) ? nil : stubbed;
        [self withStubbedIdentities:identities run:^{
            RNMParticle *module = [[RNMParticle alloc] init];
            __block NSArray *callbackArgs = nil;

            [module getUserIdentities:@"42" callback:^(NSArray *response) {
                callbackArgs = response;
            }];

            XCTAssertNotNil(callbackArgs);
            XCTAssertEqual(callbackArgs.count, 2U);
            XCTAssertEqualObjects(callbackArgs[0], [NSNull null]);
            XCTAssertEqualObjects(callbackArgs[1], @{});
        }];
    }
}

@end
