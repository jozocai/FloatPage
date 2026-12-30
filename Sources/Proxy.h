#pragma once
#import <WebKit/WebKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, FPProxyMode) {
    FPProxySystem = 0, FPProxyCustom = 2  // 1 was the fixed local preset in older versions.
};

@interface FPProxy : NSObject
@property(nonatomic, readonly) FPProxyMode mode;
@property(nonatomic, readonly, copy) NSString *host;
@property(nonatomic, readonly) NSInteger port;
@property(nonatomic, readonly) BOOL socks;
@property(nonatomic, readonly, copy) NSString *displayName;
+ (BOOL)supported;
+ (instancetype)system;
+ (instancetype)savedOrDefault;
+ (BOOL)isValidPort:(NSString *)port;
+ (nullable instancetype)customHost:(NSString *)host port:(NSString *)port socks:(BOOL)socks;
+ (instancetype)current;
+ (nullable instancetype)savedCustom;
- (void)save;
- (BOOL)applyToStore:(WKWebsiteDataStore *)store;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
@end

NS_ASSUME_NONNULL_END
