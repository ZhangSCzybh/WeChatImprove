#import <Foundation/Foundation.h>

// Only presentation values and action handlers are modeled. The methods under
// test below are extracted unchanged from the production settings controller.
typedef NS_ENUM(NSInteger,UIAlertActionStyle){UIAlertActionStyleDefault,UIAlertActionStyleCancel,UIAlertActionStyleDestructive};
typedef NS_ENUM(NSInteger,UIAlertControllerStyle){UIAlertControllerStyleActionSheet,UIAlertControllerStyleAlert};
@interface UIView : NSObject
@property NSRect bounds;
@property id window;
@end
@implementation UIView @end
@interface UIPopoverPresentationController : NSObject
@property UIView *sourceView;
@property NSRect sourceRect;
@end
@implementation UIPopoverPresentationController @end
@interface UINavigationController : NSObject
@property id pushedController;
@property(weak) id topViewController;
- (void)pushViewController:(id)controller animated:(BOOL)animated;
@end
@implementation UINavigationController
- (void)pushViewController:(id)controller animated:(BOOL)animated{(void)animated;self.pushedController=controller;}
@end
@interface UITableView : UIView
@property UIView *anchor;
@property NSUInteger reloads;
- (UIView *)cellForRowAtIndexPath:(NSIndexPath *)path;
- (void)reloadData;
@end
@implementation UITableView
- (UIView *)cellForRowAtIndexPath:(NSIndexPath *)path{CHECK(path.length==2);return self.anchor;}
- (void)reloadData{self.reloads++;}
@end
@interface NSIndexPath (BackupDeletionUI)
+ (instancetype)indexPathForRow:(NSInteger)row inSection:(NSInteger)section;
@end
@implementation NSIndexPath (BackupDeletionUI)
+ (instancetype)indexPathForRow:(NSInteger)row inSection:(NSInteger)section{NSUInteger values[]={(NSUInteger)section,(NSUInteger)row};return [self indexPathWithIndexes:values length:2];}
@end
@interface UIViewController : NSObject
@property NSString *title;
@property UIView *view;
@property(readonly) UIView *viewIfLoaded;
@property BOOL isBeingDismissed,isMovingFromParentViewController;
@property UITableView *tableView;
@property UINavigationController *navigationController;
@property id presentedViewController;
@property NSUInteger presentations;
- (void)presentViewController:(id)controller animated:(BOOL)animated completion:(dispatch_block_t)completion;
@end
@implementation UIViewController
- (UIView *)viewIfLoaded{return self.view;}
- (instancetype)init{if((self=[super init])){_view=[UIView new];_tableView=[UITableView new];_tableView.anchor=[UIView new];_navigationController=[UINavigationController new];}return self;}
- (void)presentViewController:(id)controller animated:(BOOL)animated completion:(dispatch_block_t)completion{(void)animated;CHECK(NSThread.isMainThread);self.presentedViewController=controller;self.presentations++;if(completion)completion();}
@end
@interface UIAlertAction : NSObject
@property NSString *title;
@property UIAlertActionStyle style;
@property(copy) void (^handler)(UIAlertAction *);
+ (instancetype)actionWithTitle:(NSString *)title style:(UIAlertActionStyle)style handler:(void (^)(UIAlertAction *))handler;
- (void)activate;
@end
@implementation UIAlertAction
+ (instancetype)actionWithTitle:(NSString *)title style:(UIAlertActionStyle)style handler:(void (^)(UIAlertAction *))handler{UIAlertAction *action=[self new];action.title=title;action.style=style;action.handler=handler;return action;}
- (void)activate{if(self.handler)self.handler(self);}
@end
@interface UIAlertController : UIViewController
@property NSString *message;
@property UIAlertControllerStyle preferredStyle;
@property NSMutableArray<UIAlertAction *> *actions;
@property UIPopoverPresentationController *popoverPresentationController;
+ (instancetype)alertControllerWithTitle:(NSString *)title message:(NSString *)message preferredStyle:(UIAlertControllerStyle)style;
- (void)addAction:(UIAlertAction *)action;
@end
@implementation UIAlertController
+ (instancetype)alertControllerWithTitle:(NSString *)title message:(NSString *)message preferredStyle:(UIAlertControllerStyle)style{UIAlertController *alert=[self new];alert.title=title;alert.message=message;alert.preferredStyle=style;alert.actions=[NSMutableArray array];alert.popoverPresentationController=[UIPopoverPresentationController new];return alert;}
- (void)addAction:(UIAlertAction *)action{[self.actions addObject:action];}
@end
@interface CSBackupPreviewViewController : UIViewController
@property NSDictionary *snapshot;
- (instancetype)initWithSnapshot:(NSDictionary *)snapshot;
@end
@implementation CSBackupPreviewViewController
- (instancetype)initWithSnapshot:(NSDictionary *)snapshot{if((self=[super init]))_snapshot=snapshot;return self;}
@end

static UIAlertAction *Action(UIAlertController *alert,NSString *title){
    CHECK([alert isKindOfClass:UIAlertController.class]);UIAlertAction *found=nil;
    for(UIAlertAction *action in alert.actions)if([action.title isEqual:title]){CHECK(!found);found=action;}
    CHECK(found);return found;
}
