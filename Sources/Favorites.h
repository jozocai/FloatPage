#pragma once
#import <Foundation/Foundation.h>

typedef NSArray<NSDictionary<NSString *, NSString *> *> FPWebsiteList;

FPWebsiteList *FPDefaultFavorites(void);
FPWebsiteList *FPFavorites(void);
// Only write after every row validates. On failure, identify the first bad field.
BOOL FPSaveFavorites(FPWebsiteList *sites, NSUInteger *invalidIndex, BOOL *invalidName, NSString **error);
