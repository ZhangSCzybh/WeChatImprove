#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "CSUICleanPreferences.h"

@interface NSIndexPath (CSDesktopLoginFixture)
@property(nonatomic,readonly) NSInteger section;
@property(nonatomic,readonly) NSInteger row;
@end
@implementation NSIndexPath (CSDesktopLoginFixture)
- (NSInteger)section { return (NSInteger)[self indexAtPosition:0]; }
- (NSInteger)row { return (NSInteger)[self indexAtPosition:1]; }
@end

@interface UIView : NSObject
@property(nonatomic) BOOL hidden;
@end
@implementation UIView @end
@interface UITableView : UIView @end
@implementation UITableView @end
@interface UITableViewCell : UIView @end
@implementation UITableViewCell @end
@interface MFWebMMBtn : UIView @end
@implementation MFWebMMBtn @end

@interface MainFrameHeaderLogic : NSObject
@property(nonatomic,copy) NSArray<UIView *> *banners;
@property(nonatomic,strong) UIView *m_webMMBtn;
- (NSUInteger)bannerCount;
- (id)getBanner:(NSUInteger)row;
@end
@implementation MainFrameHeaderLogic
- (NSUInteger)bannerCount { return self.banners.count; }
- (id)getBanner:(NSUInteger)row { return self.banners[row]; }
@end

@interface NewMainFrameViewController : NSObject
@property(nonatomic,strong) UITableView *ownedTable;
@property(nonatomic,strong) MainFrameHeaderLogic *m_headerLogic;
@property(nonatomic) NSUInteger reloads, appearances, deliveries, selections;
- (void)reloadAll;
- (void)viewWillAppear:(BOOL)animated;
- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path;
- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path;
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path;
@end

static UITableView *CSSessionTableForMainOwner(NewMainFrameViewController *owner) { return owner.ownedTable; }
static id CSGroupReadObject(id owner,NSString *name) { return [owner valueForKey:name]; }
static NSIndexPath *Path(NSUInteger section,NSUInteger row) {
    return [NSIndexPath indexPathWithIndexes:(NSUInteger[]){section,row} length:2];
}

#include "HideDesktopLoginProduction.inc"

@implementation NewMainFrameViewController
- (void)reloadAll { self.reloads++; }
- (void)nativeAppear:(__unused BOOL)animated { self.appearances++; }
- (CGFloat)nativeHeightForRow:(__unused NSIndexPath *)path { return 60; }
- (void)nativeDisplayCell:(__unused UITableViewCell *)cell path:(__unused NSIndexPath *)path { self.deliveries++; }
- (void)nativeSelectRow:(__unused NSIndexPath *)path { self.selections++; }
#include "HideDesktopLoginEntryPoints.inc"
@end

static NSUInteger checks;
#define CHECK(condition) do { \
    checks++; \
    if (!(condition)) { \
        fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#condition); \
        exit(1); \
    } \
} while (0)

static NSUserDefaults *testDefaults;
static NSUserDefaults *TestStandardDefaults(__unused id cls,__unused SEL selector) { return testDefaults; }

int main(void) {
    @autoreleasepool {
        NSString *suite=[@"wechat-desktop-login-" stringByAppendingString:NSUUID.UUID.UUIDString];
        testDefaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
        Method getter=class_getClassMethod(NSUserDefaults.class,@selector(standardUserDefaults));
        IMP nativeGetter=method_setImplementation(getter,(IMP)TestStandardDefaults);
        CSDesktopLoginOwners=[NSHashTable weakObjectsHashTable];
        CSDesktopLoginHiddenButtons=[NSHashTable weakObjectsHashTable];

        NewMainFrameViewController *main=[NewMainFrameViewController new];
        UITableView *table=[UITableView new], *otherTable=[UITableView new];
        UITableViewCell *cell=[UITableViewCell new];
        main.ownedTable=table;
        main.m_headerLogic=[MainFrameHeaderLogic new];
        UIView *otherBanner=[UIView new];
        MFWebMMBtn *desktop=[MFWebMMBtn new], *otherDesktop=[MFWebMMBtn new];
        main.m_headerLogic.m_webMMBtn=desktop;
        NSIndexPath *first=Path(0,0), *second=Path(0,1);
        [main viewWillAppear:NO];
        CHECK(main.appearances==1);
        CHECK([main tableView:table heightForRowAtIndexPath:first]==60);

        [testDefaults setBool:YES forKey:CSHideDesktopLoginEnabledKey];
        CSDesktopLoginRefresh();
        CHECK(main.reloads==1);
        // Native login arrives after the setting changed and after other banners.
        main.m_headerLogic.banners=@[otherBanner,desktop,otherDesktop];
        CHECK([main tableView:table heightForRowAtIndexPath:first]==60);
        CHECK([main tableView:table heightForRowAtIndexPath:second]==0);
        CHECK([main tableView:otherTable heightForRowAtIndexPath:second]==60);
        CHECK([main tableView:table heightForRowAtIndexPath:Path(1,1)]==60);
        CHECK([main tableView:table heightForRowAtIndexPath:Path(0,2)]==60);
        CHECK([main tableView:table heightForRowAtIndexPath:Path(0,4)]==60);
        [main tableView:table willDisplayCell:cell forRowAtIndexPath:first];
        [main tableView:table willDisplayCell:cell forRowAtIndexPath:second];
        CHECK(main.deliveries==2 && desktop.hidden && !otherBanner.hidden && !otherDesktop.hidden);
        [main tableView:table didSelectRowAtIndexPath:second];
        [main tableView:table didSelectRowAtIndexPath:first];
        CHECK(main.selections==1);
        CSDesktopLoginRefresh();
        CHECK(main.reloads==1);

        // Native removal and reinsertion may change the next native row index.
        main.m_headerLogic.banners=@[otherBanner];
        CHECK([main tableView:table heightForRowAtIndexPath:second]==60);
        main.m_headerLogic.banners=@[desktop,otherBanner];
        CHECK([main tableView:table heightForRowAtIndexPath:first]==0);
        [testDefaults setBool:NO forKey:CSHideDesktopLoginEnabledKey];
        CSDesktopLoginRefresh();
        CHECK(!desktop.hidden && main.reloads==2);
        CHECK([main tableView:table heightForRowAtIndexPath:first]==60);
        [main tableView:table didSelectRowAtIndexPath:first];
        CHECK(main.selections==2);

        desktop.hidden=YES;
        [testDefaults setBool:YES forKey:CSHideDesktopLoginEnabledKey];
        CSDesktopLoginRefresh();
        [main tableView:table willDisplayCell:cell forRowAtIndexPath:first];
        [testDefaults setBool:NO forKey:CSHideDesktopLoginEnabledKey];
        CSDesktopLoginRefresh();
        CHECK(desktop.hidden && main.reloads==4);

        method_setImplementation(getter,nativeGetter);
        [testDefaults removePersistentDomainForName:suite];
        printf("Desktop login banner: %lu checks passed\n",(unsigned long)checks);
    }
    return 0;
}
