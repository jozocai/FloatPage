#pragma once
#import <AppKit/AppKit.h>

@interface FPTabBar : NSView <NSMenuDelegate>
@property(nonatomic, copy) void (^onSelect)(NSInteger index);
@property(nonatomic, copy) void (^onClose)(NSInteger index);
@property(nonatomic, copy) void (^onAdd)(void);
- (void)updateTitles:(NSArray<NSString *> *)titles selected:(NSInteger)selected;
@end
