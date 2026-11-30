#import <UIKit/UIKit.h>

@interface PSViewController : UIViewController
- (id)readPreferenceValue:(id)specifier;
- (void)setPreferenceValue:(id)value specifier:(id)specifier;
@end

@interface PSListController : PSViewController {
@protected
    NSMutableArray *_specifiers;
}
@property(nonatomic,retain) NSMutableArray *specifiers;
- (NSMutableArray *)loadSpecifiersFromPlistName:(NSString *)name target:(PSListController *)target;
- (NSMutableArray *)loadSpecifiersFromPlistName:(NSString *)name target:(PSListController *)target bundle:(NSBundle *)bundle;
@end

@interface PSSpecifier : NSObject
- (id)propertyForKey:(NSString *)key;
@end
