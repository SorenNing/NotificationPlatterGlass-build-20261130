#import <UIKit/UIKit.h>

@interface PSListController : UIViewController
@property(nonatomic,retain) NSArray *specifiers;
- (NSArray *)loadSpecifiersFromPlistName:(NSString *)name target:(id)target;
@end

@interface PSSpecifier : NSObject
- (id)propertyForKey:(NSString *)key;
@end

@interface PSListItemsController : PSListController
@end
