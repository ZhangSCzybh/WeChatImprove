#import "Fixture.h"
#import "substrate.h"
#import <math.h>
#import <string.h>

static void (^PendingStartup)(void);
static NSUInteger Registrations,HookAttempts,HooksInstalled,NativeViewCalls,GapViews,Checks,Failures;
static BOOL FullShim;
static UIView *NativeView;

static void Check(BOOL passed,NSString *message) {
    Checks++;
    if (!passed) { Failures++;fprintf(stderr,"FAIL: %s\n",message.UTF8String); }
}
static BOOL Near(CGFloat a,CGFloat b) { return fabs(a-b)<0.001; }
static Method LocalMethod(Class owner,SEL selector) {
    unsigned int count=0;Method result=NULL;
    Method *methods=class_copyMethodList(owner,&count);
    for (unsigned int index=0;index<count;index++) if (method_getName(methods[index])==selector) { result=methods[index];break; }
    free(methods);return result;
}
void CSBackupWhenReady(void (^callback)(void)) {
    @autoreleasepool { Registrations++;PendingStartup=[callback copy]; }
}
void MSHookMessageEx(Class owner,SEL selector,IMP replacement,IMP *original) {
    HookAttempts++;
    // The weak model admits only a method owned by this exact target class.
    // The normal model also knows how to localize an inherited method itself.
    Method local=LocalMethod(owner,selector);
    if (!local && FullShim) {
        Method inherited=class_getInstanceMethod(owner,selector);
        if (inherited) class_addMethod(owner,selector,method_getImplementation(inherited),method_getTypeEncoding(inherited));
        local=LocalMethod(owner,selector);
    }
    if (!local) { *original=NULL;return; }
    *original=method_setImplementation(local,replacement);HooksInstalled++;
}
@implementation MMUIViewController
- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section { table.originalCalls++;return 7; }
- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section { NativeViewCalls++;return NativeView; }
@end
@implementation MMTabBarBaseViewController @end
@implementation NewMainFrameViewController @end
static CGFloat OwnHeight(id self,SEL command,UITableView *table,NSInteger section) { table.originalCalls++;return 11; }
static UIView *OwnView(id self,SEL command,UITableView *table,NSInteger section) { NativeViewCalls++;return NativeView; }

// Only unrelated decoration/lifecycle boundaries are doubles. SectionView,
// OwnsTable, numeric configuration/policy, Logos and method dispatch are real.
void CSListCornerContactsDecorateSection(UIView *view,UITableView *table,id owner) {}
void CSListCornerTrackPageCanvas(UITableView *table,UIView *view) {}
UIView *CSListCornerCreateSessionGap(UITableView *table,NSInteger section,BOOL footer,CGRect frame) {
    GapViews++;return [[UIView alloc] initWithFrame:frame];
}

int main(int argc,const char **argv) { @autoreleasepool {
    if (argc!=2) return 2;
    NSString *scenario=@(argv[1]);FullShim=[scenario isEqualToString:@"normal"];
    BOOL owns=[scenario isEqualToString:@"own"],idempotent=[scenario isEqualToString:@"idempotent"];
    Class target=NewMainFrameViewController.class;
    SEL height=@selector(tableView:heightForHeaderInSection:),view=@selector(tableView:viewForHeaderInSection:);
    Method parentHeight=class_getInstanceMethod(MMUIViewController.class,height),parentView=class_getInstanceMethod(MMUIViewController.class,view);
    IMP parentHeightIMP=method_getImplementation(parentHeight),parentViewIMP=method_getImplementation(parentView);
    Check(Registrations==1 && PendingStartup && HookAttempts==0,@"startup defers the entire production installer until ready");
    Check(!LocalMethod(target,height) && !LocalMethod(target,view),@"host starts with both optional header methods inherited through the real runtime");
    if (owns) {
        class_addMethod(target,height,(IMP)OwnHeight,method_getTypeEncoding(parentHeight));
        class_addMethod(target,view,(IMP)OwnView,method_getTypeEncoding(parentView));
    }
    IMP beforeHeight=class_getMethodImplementation(target,height),beforeView=class_getMethodImplementation(target,view);
    const char *heightType=method_getTypeEncoding(class_getInstanceMethod(target,height));
    const char *viewType=method_getTypeEncoding(class_getInstanceMethod(target,view));
    if (owns || idempotent) {
        CSListCornerPrepareSessionHeaderHooks();
        Method preparedHeight=LocalMethod(target,height),preparedView=LocalMethod(target,view);
        Check(preparedHeight && preparedView && HookAttempts==0,
            @"preparation makes both methods local without installing the Logos hooks");
        CSListCornerPrepareSessionHeaderHooks();
        Check(LocalMethod(target,height)==preparedHeight && LocalMethod(target,view)==preparedView && HookAttempts==0,
            @"repeated preparation leaves both native method slots in place");
        Check(class_getMethodImplementation(target,height)==beforeHeight && class_getMethodImplementation(target,view)==beforeView,
            @"preparation preserves both original native implementations");
    }
    void (^ready)(void)=PendingStartup;PendingStartup=nil;ready();
    Method localHeight=LocalMethod(target,height),localView=LocalMethod(target,view);
    Check(HookAttempts==2 && HooksInstalled==2,@"both real Logos replacements install through the selected shim");
    Check(localHeight && localView,@"both header methods are now local to the intended subclass");
    Check(class_getMethodImplementation(target,height)!=beforeHeight && class_getMethodImplementation(target,view)!=beforeView,@"both target implementations change after hook installation");
    Check(method_getImplementation(parentHeight)==parentHeightIMP && method_getImplementation(parentView)==parentViewIMP,@"local hook installation leaves both parent methods untouched");
    Check(localHeight && strcmp(method_getTypeEncoding(localHeight),heightType)==0,
        @"the installed height method preserves the original runtime type encoding");
    Check(localView && strcmp(method_getTypeEncoding(localView),viewType)==0,
        @"the installed view method preserves the original runtime type encoding");
    if (idempotent) {
        IMP installedHeight=class_getMethodImplementation(target,height),installedView=class_getMethodImplementation(target,view);
        CSListCornerPrepareSessionHeaderHooks();
        Check(class_getMethodImplementation(target,height)==installedHeight && class_getMethodImplementation(target,view)==installedView,
            @"preparing again after installation preserves both Logos replacements");
    }

    NSString *suite=[@"wechat-hook-install-" stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
    CSListCornerConfiguration *configuration=[[CSListCornerConfiguration alloc] initWithDefaults:(id)defaults];
    static CSListCornerConfiguration *currentConfiguration;currentConfiguration=configuration;
    IMP shared=imp_implementationWithBlock(^id(id self){return currentConfiguration;});
    method_setImplementation(class_getClassMethod(CSListCornerConfiguration.class,@selector(sharedConfiguration)),shared);
    [configuration saveEnabled:YES];
    UITableView *table=[[UITableView alloc] initWithFrame:CGRectMake(0,0,390,700)];table.throwsOnQuery=YES;
    NewMainFrameViewController *owner=[NewMainFrameViewController new];owner->m_tableView=table;
    NativeView=[[UIView alloc] initWithFrame:CGRectMake(0,0,390,3)];
    CGFloat native=owns ? 11 : 7;
    CGFloat (*sendHeight)(id,SEL,id,NSInteger)=(CGFloat(*)(id,SEL,id,NSInteger))objc_msgSend;
    UIView *(*sendView)(id,SEL,id,NSInteger)=(UIView *(*)(id,SEL,id,NSInteger))objc_msgSend;
    for (NSNumber *pinned in @[@0,@10,@50]) for (NSNumber *normal in @[@0,@10,@50]) {
        [configuration saveNumber:pinned.doubleValue forKey:kListTopSessionTopMarginKey];
        [configuration saveNumber:normal.doubleValue forKey:kListNormalSessionTopMarginKey];
        for (NSInteger section=1;section<=2;section++) {
            CGFloat gap=section==1 ? pinned.doubleValue : normal.doubleValue;
            NSUInteger originals=table.originalCalls,views=NativeViewCalls;
            CGFloat actual=sendHeight(owner,height,table,section);
            UIView *actualView=sendView(owner,view,table,section);
            Check(Near(actual,native+gap),@"runtime-dispatched header returns the configured pinned/normal spacing");
            Check(actualView!=NativeView && CGRectEqualToRect(actualView.frame,CGRectMake(0,0,390,gap)),@"runtime-dispatched header view uses the production SectionView gap geometry");
            Check(table.originalCalls==originals+1 && NativeViewCalls==views+1,@"each dispatched header callback invokes its native original exactly once");
        }
    }
    [configuration saveEnabled:NO];
    Check(Near(sendHeight(owner,height,table,1),native) && sendView(owner,view,table,1)==NativeView,@"disabled hook preserves original height and original header view");
    [configuration saveEnabled:YES];
    UITableView *other=[[UITableView alloc] initWithFrame:table.frame];other.throwsOnQuery=YES;
    Check(Near(sendHeight(owner,height,other,1),native) && sendView(owner,view,other,1)==NativeView,@"hook preserves native behavior for a table outside the owner gate");
    Check(table.queries==0 && table.reloads==0 && other.queries==0 && other.reloads==0,@"installed header callbacks never query or reload either table");
    [defaults removePersistentDomainForName:suite];
    fprintf(stdout,"Header hook installation (%s): %lu checks, %lu failures; real Logos + ObjC runtime, modeled shim\n",argv[1],(unsigned long)Checks,(unsigned long)Failures);
    return Failures ? 1 : 0;
} }
