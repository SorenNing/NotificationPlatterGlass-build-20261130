#import "PreferencesHeaders.h"
#import <CoreFoundation/CoreFoundation.h>
@interface NPGRootListController : PSListController
@property(nonatomic,retain) NSArray *npg_cachedSpecifiers;
@end

static CFStringRef const kNPGDomain = CFSTR("com.ning.notificationplatterglass");
static CFStringRef const kNPGNotify = CFSTR("com.ning.notificationplatterglass.preferences-changed");

@implementation NPGRootListController
- (NSArray *)specifiers {
    if (!self.npg_cachedSpecifiers)
        self.npg_cachedSpecifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    return self.npg_cachedSpecifiers;
}
- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (!key.length) return [specifier propertyForKey:@"default"];
    CFPropertyListRef value = CFPreferencesCopyAppValue((__bridge CFStringRef)key, kNPGDomain);
    return value ? CFBridgingRelease(value) : ([specifier propertyForKey:@"default"] ?: @9);
}
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (!key.length || !value) return;
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, kNPGDomain);
    CFPreferencesAppSynchronize(kNPGDomain);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), kNPGNotify, NULL, NULL, true);
}
@end
