// Offscreen Mac Catalyst fixture. UIKit owns the entire drag-end dispatch,
// including the header pass and the later call to the scroll delegate.
#import <UIKit/UIKit.h>
#import "CSCloseFriendSignatures.h"

@interface UITableView (DragReplay)
- (void)_performScrollViewWillEndDraggingInvocationsWithVelocity:(CGPoint)velocity
        targetContentOffset:(CGPoint *)target unclampedOriginalTarget:(CGPoint)original;
@end
@interface MainFrameTableView : UITableView @end
@implementation MainFrameTableView @end

static char AdapterKey;
@interface CSGroupListAdapter : NSObject <UITableViewDelegate>
@property(nonatomic,strong) UITableView *table;
@property(nonatomic,strong) UIView *nativeHeader,*headerContainer,*calendarCard;
@property(nonatomic,strong) id controller;
@property(nonatomic) BOOL searching,presentationSuspended,nativePresentation,updatingHeader,swipeActive,groupPan;
@property(nonatomic) CGFloat delegateY;
@property(nonatomic) NSUInteger calls;
@end
@implementation CSGroupListAdapter
+ (instancetype)adapterForTable:(id)table { return objc_getAssociatedObject(table,&AdapterKey); }
- (BOOL)groupPanMoving { return self.groupPan; }
- (void)scrollViewWillEndDragging:(UIScrollView *)scroll withVelocity:(CGPoint)velocity
             targetContentOffset:(inout CGPoint *)target {
    self.calls++;
    self.delegateY=target->y;
    target->x=17;
}
#include "CardScrollBodies.h"
@end

// Only replace Substrate's registration with adding the inherited method to
// the test subclass. Keep the exact production selector and signature check.
static BOOL CSCloseFriendInstallHook(NSString *name,NSString *selector,IMP replacement,IMP *original,const char *types) {
    Class cls=NSClassFromString(name);
    SEL sel=NSSelectorFromString(selector);
    Method method=class_getInstanceMethod(cls,sel);
    if (cls!=MainFrameTableView.class || !CSCloseFriendMethodMatches(method,types)) return NO;
    *original=method_getImplementation(method);
    return class_addMethod(cls,sel,replacement,method_getTypeEncoding(method));
}
#include "CardScrollHook.h"

static int checks,failures;
static void Check(BOOL result, const char *caseName) {
    checks++;
    if (!result) { failures++; fprintf(stderr,"FAIL %s\n",caseName); }
}
static CGFloat Release(CSGroupListAdapter *a,CGFloat current,CGFloat natural,CGFloat velocity) {
    UITableView *table=a.table;
    CGFloat top=table.adjustedContentInset.top,rate=table.decelerationRate;
    table.contentOffset=CGPointMake(0,current-top);
    CGPoint before=table.contentOffset;
    CGPoint target=CGPointMake(0,natural-top);
    NSUInteger calls=a.calls;
    [table _performScrollViewWillEndDraggingInvocationsWithVelocity:CGPointMake(0,velocity)
        targetContentOffset:&target unclampedOriginalTarget:target];
    Check(a.calls==calls+1 && target.x==17 && a.delegateY==target.y,"native delegate sees final y exactly once");
    Check(CGPointEqualToPoint(before,table.contentOffset) && rate==table.decelerationRate,"inertia and current offset unchanged");
    return target.y+top;
}
int main(void) { @autoreleasepool {
    CSGroupListAdapter *a=[CSGroupListAdapter new];
    a.controller=[NSObject new];
    UITableView *table=[[MainFrameTableView alloc] initWithFrame:CGRectMake(0,0,430,900) style:UITableViewStylePlain];
    a.table=table;
    table.delegate=a;
    objc_setAssociatedObject(table,&AdapterKey,a,OBJC_ASSOCIATION_ASSIGN);
    table.contentInset=UIEdgeInsetsMake(103,0,83,0);
    a.nativeHeader=[[UISearchBar alloc] initWithFrame:CGRectMake(0,0,430,47)];
    table.tableHeaderView=a.nativeHeader;
    a.headerContainer=[[UIView alloc] initWithFrame:CGRectMake(0,0,430,299)];
    a.calendarCard=[[UIView alloc] initWithFrame:CGRectMake(15,57,400,232)];
    [a.headerContainer addSubview:a.calendarCard];
    table.tableHeaderView=a.headerContainer;
    table.contentSize=CGSizeMake(430,3200);

    CGFloat up=Release(a,90,147,.1), down=Release(a,210,147,-.1);
    Check(up==299 && down==0,"unchanged delegate gets the two snapped targets before the fix");
    InstallMainHeaderAutoHideHook();
    Check(MainHeaderAutoHideOriginal!=NULL,"real UIKit selector and ABI match");
    CGFloat fixedUp=Release(a,90,147,.1), fixedDown=Release(a,210,147,-.1);
    printf("147 pt projection, before %.1f / %.1f, after %.1f / %.1f\n",up,down,fixedUp,fixedDown);
    Check(fixedUp==147 && fixedDown==147,"either direction can land halfway");
    Check(Release(a,147,147,0)==147,"stationary release");
    Check(Release(a,200,216,.03)==216,"partially visible weather");
    Check(Release(a,400,180,-.44)==180,"return from the conversation rows");
    Check(Release(a,76,800,1.45)==800,"fast fling into rows");
    Check(Release(a,10,-40,-.1)==-40,"pull-down");
    for (NSString *flag in @[@"searching",@"nativePresentation",@"presentationSuspended",@"groupPan",@"swipeActive",@"updatingHeader"]) {
        [a setValue:@YES forKey:flag];
        Check(Release(a,90,147,.1)==299,flag.UTF8String);
        [a setValue:@NO forKey:flag];
    }
    [a.headerContainer addSubview:a.nativeHeader];
    Check(Release(a,32,20,-.02)==0,"native search bar still auto-hides");
    Check(Release(a,185,90,-.19)==90,"card below native search remains free");
    [a.calendarCard removeFromSuperview];
    Check(Release(a,90,147,.1)==299,"unmounted card restores native behavior");
    objc_setAssociatedObject(table,&AdapterKey,nil,OBJC_ASSOCIATION_ASSIGN);
    printf("UIKit card scroll: %d checks, %d failures\n",checks,failures);
    return failures!=0;
} }
