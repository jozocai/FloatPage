// Standalone test. Run the same executable with --write, then --read to
// exercise persistence across separate processes, using its own preferences.
#import "../Sources/Shortcuts.h"
#include <assert.h>
#include <string.h>
#include <stdio.h>

// Only the three NSEvent properties used by the shortcut registry are needed.
@interface FPKeyProbe : NSObject {
    NSEventModifierFlags _modifierFlags;
    unsigned short _keyCode;
    NSString *_charactersIgnoringModifiers;
}
@property(nonatomic) NSEventModifierFlags modifierFlags;
@property(nonatomic) unsigned short keyCode;
@property(nonatomic, copy) NSString *charactersIgnoringModifiers;
@end
@implementation FPKeyProbe
@synthesize keyCode = _keyCode, modifierFlags = _modifierFlags, charactersIgnoringModifiers = _charactersIgnoringModifiers;
@end

static NSEvent *Key(NSEventModifierFlags flags, NSString *text, unsigned short keyCode) {
    FPKeyProbe *key = [FPKeyProbe new];
    key.modifierFlags = flags;
    key.charactersIgnoringModifiers = text;
    key.keyCode = keyCode;
    return (NSEvent *)key;
}
int main(int argc, const char **argv) {
    @autoreleasepool {
        if ([NSBundle.mainBundle.bundleIdentifier isEqual:@"app.floatpage.browser"]) return 2;
        BOOL read = argc > 1 && !strcmp(argv[1], "--read");
        BOOL write = argc > 1 && !strcmp(argv[1], "--write");
        const NSUInteger cmd = NSEventModifierFlagCommand, shift = NSEventModifierFlagShift;
        const NSUInteger opt = NSEventModifierFlagOption, ctrl = NSEventModifierFlagControl;
        NSEvent *original = Key(cmd | shift, @"J", 0x26);
        NSEvent *custom = Key(cmd | opt, @"k", 0x28);
        NSEvent *second = Key(ctrl | shift, @"\t", 48);
        if (!read) {
            // Check an upgrade from the previous action identifier, then a normal save.
            NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
            [defaults setObject:@{@"clash":@(cmd | opt | 'k')} forKey:@"KeyboardBindingsV1"];
            assert([FPShortcutForEvent(custom) isEqual:@"proxy"]);
            assert([FPShortcutTitle(@"proxy") isEqual:@"切换 Proxy"]);
            FPClearShortcut(@"prevAlt");
            NSDictionary *updated = [defaults dictionaryForKey:@"KeyboardBindingsV1"];
            assert([updated objectForKey:@"proxy"] && ![updated objectForKey:@"clash"]);
            FPResetShortcuts();
            assert(FPShortcutIDs().count == 21);
            NSMutableSet *names = [NSMutableSet set];
            for (NSString *identifier in FPShortcutIDs()) {
                assert(FPShortcutTitle(identifier).length && FPShortcutGroupName(identifier).length);
                NSString *label = FPKeyLabel(identifier);
                if (!label.length) continue;
                assert(![names containsObject:label]);
                [names addObject:label];
            }
            assert(names.count == 18);
            assert([FPShortcutForEvent(original) isEqual:@"borderless"]);
            assert([FPShortcutForEvent(Key(cmd|shift, @"", 0x26)) isEqual:@"borderless"]);
            assert([FPShortcutForEvent(Key(cmd|shift, @"文", 0x04)) isEqual:@"stealth"]);
            assert(!FPShortcutForEvent(Key(cmd|shift, @"B", 0x0b)));
            assert([FPShortcutForEvent(Key(cmd|shift, @"{", 33)) isEqual:@"prev"]);
            assert([FPShortcutForEvent(second) isEqual:@"prevAlt"]);
            assert(FPRecordShortcut(@"stealth", original).length);
            assert(FPRecordShortcut(@"stealth", Key(0, @"d", 2)).length);
            assert(FPRecordShortcut(@"stealth", Key(shift, @"D", 2)).length);
            assert(FPRecordShortcut(@"stealth", Key(cmd, @"q", 12)).length);
            assert(FPRecordShortcut(@"stealth", Key(cmd, @"c", 8)).length);
            assert(FPRecordShortcut(@"stealth", Key(cmd, @"\t", 48)).length);
            assert([FPKeyLabel(@"stealth") isEqual:@"⇧⌘H"]);
            assert(!FPRecordShortcut(@"borderless", custom));
            assert(!FPShortcutForEvent(original));
            assert(!FPRecordShortcut(@"proxy", original));
            assert(FPRecordShortcut(@"prevAlt", custom).length);
            FPClearShortcut(@"prevAlt");
            assert(!FPRecordShortcut(@"fresh", Key(opt | shift, @"?", 44)));
            assert(!FPRecordShortcut(@"reveal", Key(cmd|opt, @"\uf702", 123)));
        }
        assert([FPKeyLabel(@"borderless") isEqual:@"⌥⌘K"]);
        assert([FPShortcutForEvent(original) isEqual:@"proxy"]);
        assert([FPShortcutForEvent(custom) isEqual:@"borderless"]);
        assert([FPKeyLabel(@"fresh") isEqual:@"⌥⇧/"]);
        assert([FPKeyLabel(@"reveal") isEqual:@"⌥⌘←"]);
        assert([FPKeyHint(@"上一个", @"prevAlt") isEqual:@"上一个"]);
        assert(!FPShortcutForEvent(second));
        if (!write) {
            FPResetShortcuts();
            assert([FPShortcutForEvent(original) isEqual:@"borderless"]);
            assert([FPShortcutForEvent(second) isEqual:@"prevAlt"]);
            assert(!FPShortcutForEvent(custom));
            assert(!FPKeyLabel(@"proxy").length);
        }
        [NSUserDefaults.standardUserDefaults synchronize];
        puts(read ? "Shortcut restart and reset passed" : "Shortcut defaults, conflicts, recording and clearing passed");
        return 0;
    }
}
