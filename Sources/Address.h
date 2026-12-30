#pragma once
#import <Foundation/Foundation.h>

NSURL *FPAddress(NSString *text);
// Like the address bar, but never turn an invalid bookmark into a search.
NSURL *FPWebsiteAddress(NSString *text);
BOOL FPIsWebURL(NSURL *url);
