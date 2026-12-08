#!/usr/bin/env python3
"""Exercise actual installed proxy dispatch after a logical delegate loses its target.

This extends the established real ObjC proxy/install/setter fixture with the
reported wrapper -> live adapter proxy -> nil native target state. UIKit caching
and rendering remain doubles. Production policy and index scopes are compiled.
An optional first argument selects an older CSGroupListAdapter.m for a red run.
"""
from pathlib import Path
import json
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parent.parent
base=ROOT/'Tests/verify-group-proxy.py'
# Reuse declarations and extraction, not that script's executable runner.
namespace={'__file__':str(base)}
exec(compile(base.read_text().split('with tempfile.TemporaryDirectory(',1)[0],str(base),'exec'),namespace)
prefix=namespace['prefix']
prefix=prefix.replace('#import "CSGroupInvocationMapper.h"','#import "CSGroupInvocationMapper.h"\n#import "CSGroupIndexScope.h"\n#import "CSListCornerSectionPolicy.h"\n#import <math.h>')
prefix=prefix.replace('static BOOL CSGroupUsesNativeIndices(id table) { (void)table; return NO; }','')
# Earlier lifetime/cycle probes did not need a host table. The real dispatcher
# requires the attached table when entering its native-index scope.
prefix=prefix.replace('_proxies=[NSMutableDictionary new];','_proxies=[NSMutableDictionary new];_table=[UITableView new];')
# Compile the complete production adapter dispatcher. Only its entry counter is
# added; model objects, swipe handling and recovery/viewport effects are spies.
forward=namespace['method'](namespace['source'],'- (void)forwardInvocation:(NSInvocation *)inv target:(id)target {')
forward=forward.replace('{','{\n    self.forwards++;',1)
stub=namespace['method'](prefix,'- (void)forwardInvocation:(NSInvocation *)inv target:(id)target {')
prefix=prefix.replace(stub,forward)
prefix=prefix.replace('@interface CSGroupListAdapter : NSObject',r'''
@interface UITableViewCell : NSObject @end
@implementation UITableViewCell @end
@interface CSGroupRow : NSObject
@property(nonatomic,copy) NSString *userName;
@property(nonatomic,strong) NSIndexPath *nativePath;
@end
@implementation CSGroupRow @end
@interface ForwardingProjection : NSObject
@property(nonatomic,copy) NSArray<NSArray *> *sections;
@property(nonatomic,strong) CSGroupRow *row;
- (CSGroupRow *)rowAtDisplayPath:(NSIndexPath *)path;
@end
@implementation ForwardingProjection
- (CSGroupRow *)rowAtDisplayPath:(NSIndexPath *)path { (void)path;return self.row; }
@end
static char CellRowKey;
static NSString *CSGroupCurrentAccountID(void) { return @"fixture-account"; }
static void CSCloseFriendRefreshSessionCover(UITableViewCell *cell) { (void)cell; }
@interface CSGroupListAdapter : NSObject''')
prefix=prefix.replace('@property(nonatomic) NSUInteger forwards,refreshes;',r'''
@property(nonatomic) NSUInteger forwards,refreshes;
@property(nonatomic) BOOL dirty;
@property(nonatomic,strong) ForwardingProjection *projection;
@property(nonatomic,strong) NSMutableSet<NSIndexPath *> *prefetchedPaths;
@property(nonatomic) NSUInteger pathMappings,swipeQueries,recoveryCalls,restoreCalls,scheduledRefreshes;
- (BOOL)forwardSwipeInvocation:(NSInvocation *)inv target:(id)target;
- (NSIndexPath *)currentPathForRow:(CSGroupRow *)row;
- (NSIndexPath *)displayPath:(NSIndexPath *)path;
- (void)beginUserDragging;
- (void)beginUserScrolling;
- (void)scheduleRefresh;
- (void)restorePendingViewport;
- (void)requestRecovery;''')
prefix=prefix.replace('- (void)requestRefresh { self.refreshes++; }',r'''
- (void)requestRefresh { self.refreshes++; }
- (BOOL)forwardSwipeInvocation:(NSInvocation *)inv target:(id)target { (void)inv;(void)target;self.swipeQueries++;return NO; }
- (NSIndexPath *)currentPathForRow:(CSGroupRow *)row { self.pathMappings++;return row.nativePath; }
- (NSIndexPath *)displayPath:(NSIndexPath *)path { return path; }
- (void)beginUserDragging {}
- (void)beginUserScrolling {}
- (void)scheduleRefresh { self.scheduledRefreshes++; }
- (void)restorePendingViewport { self.restoreCalls++; }
- (void)requestRecovery { self.recoveryCalls++; }''')
suffix=namespace['suffix'].replace('INSTALL_PROXIES',namespace['install']).replace('RETARGET_PROXY',namespace['retarget']).replace('DELEGATE_INSTALL',namespace['delegate_install'])
suffix=suffix.replace('BASE_DELEGATE_HOOK',namespace['delegate_hook']('UITableView','[self assignNativeDelegate:'))
suffix=suffix.replace('LOGICAL_DELEGATE_HOOK',namespace['delegate_hook']('MMTableView','[self assignLogicalDelegate:'))
suffix=suffix.replace('@property(nonatomic) BOOL wrapNativeDelegate;','@property(nonatomic) BOOL wrapNativeDelegate,rejectNextLogicalDelegate,throwNextLogicalDelegate;\n@property(nonatomic,copy) void (^beforeLogicalDelegate)(void);')
suffix=suffix.replace('- (void)assignLogicalDelegate:(id)delegate {','- (void)assignLogicalDelegate:(id)delegate {\n    void (^before)(void)=self.beforeLogicalDelegate;self.beforeLogicalDelegate=nil;if (before) before();\n    if (self.rejectNextLogicalDelegate) { self.rejectNextLogicalDelegate=NO;return; }\n    if (self.throwNextLogicalDelegate) { self.throwNextLogicalDelegate=NO;[NSException raise:@"NativeSetterFailure" format:@"defensive setter fixture"]; }')
prefix=prefix.replace('@property(nonatomic) NSUInteger delegateAssignments;', '@property(nonatomic) NSUInteger delegateAssignments;\n@property(nonatomic,copy) void (^afterNativeDelegate)(void);')
suffix=suffix.replace('_delegate=delegate;\n    self.delegateAssignments++;','_delegate=delegate;\n    void (^after)(void)=self.afterNativeDelegate;self.afterNativeDelegate=nil;if (after) after();\n    self.delegateAssignments++;')
suffix=suffix.replace('@property(nonatomic) BOOL wrapNativeDelegate,rejectNextLogicalDelegate,throwNextLogicalDelegate;', '@property(nonatomic) BOOL wrapNativeDelegate,rejectNextLogicalDelegate,throwNextLogicalDelegate;\n@property(nonatomic,copy) void (^afterOverridingDelegate)(void);')
suffix=suffix.replace('@implementation MMTableView\n', '@implementation MMTableView\n@synthesize overridingDelegate=_overridingDelegate;\n- (void)setOverridingDelegate:(MMTableViewOverridingDelegate *)value {\n    _overridingDelegate=value;\n    void (^after)(void)=self.afterOverridingDelegate;self.afterOverridingDelegate=nil;if (after) after();\n}\n')
# The native direct branch publishes through super before clearing its wrapper.
suffix=suffix.replace('self.overridingDelegate=nil;\n        [super setDelegate:delegate];', '[super setDelegate:delegate];\n        self.overridingDelegate=nil;')

tests=r'''
@interface GapView : NSObject
@property(nonatomic) double height;
@end
@implementation GapView @end
@interface NewMainFrameViewController : HeaderDelegate {
@public UITableView *m_tableView;
}
@property(nonatomic) BOOL gapEnabled;
@property(nonatomic) double pinnedGap,normalGap;
@property(nonatomic) NSUInteger heightHits,viewHits;
@property(nonatomic) NSUInteger nativeHeightHits,nativeViewHits;
@property(nonatomic) NSUInteger auxiliaryHits,nativeAuxiliaryHits,unsupportedHits,rowHits;
@property(nonatomic) NSInteger lastAuxiliarySection;
@property(nonatomic,weak) id lastAuxiliaryTable,lastAuxiliaryView;
@property(nonatomic,strong) NSIndexPath *lastRowPath;
- (id)tableView:(id)table viewForHeaderInSection:(NSInteger)section;
- (id)tableView:(id)table trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path;
@end
@implementation NewMainFrameViewController
- (double)tableView:(id)table heightForHeaderInSection:(NSInteger)section {
    self.heightHits++;
    if (CSGroupUsesNativeIndices(table)) self.nativeHeightHits++;
    return CSListCornerHeaderHeight(CSListCornerPageSession,self.gapEnabled && table==m_tableView,0,section,self.pinnedGap,self.normalGap);
}
- (id)tableView:(id)table viewForHeaderInSection:(NSInteger)section {
    self.viewHits++;
    if (CSGroupUsesNativeIndices(table)) self.nativeViewHits++;
    if (!self.gapEnabled || table!=m_tableView) return nil;
    GapView *view=[GapView new];
    view.height=CSListCornerSectionGap(CSListCornerPageSession,section,self.pinnedGap,self.normalGap);
    return view;
}
- (void)recordAuxiliarySection:(NSInteger)section table:(id)table {
    self.auxiliaryHits++;if (CSGroupUsesNativeIndices(table)) self.nativeAuxiliaryHits++;
    self.lastAuxiliarySection=section;self.lastAuxiliaryTable=table;
}
- (double)tableView:(id)table estimatedHeightForHeaderInSection:(NSInteger)section { [self recordAuxiliarySection:section table:table];return 100+section; }
- (double)tableView:(id)table heightForFooterInSection:(NSInteger)section { [self recordAuxiliarySection:section table:table];return 200+section; }
- (double)tableView:(id)table estimatedHeightForFooterInSection:(NSInteger)section { [self recordAuxiliarySection:section table:table];return 300+section; }
- (id)tableView:(id)table viewForFooterInSection:(NSInteger)section {
    [self recordAuxiliarySection:section table:table];GapView *view=[GapView new];view.height=400+section;return view;
}
- (void)tableView:(id)table willDisplayHeaderView:(id)view forSection:(NSInteger)section { [self recordAuxiliarySection:section table:table];self.lastAuxiliaryView=view; }
- (void)tableView:(id)table willDisplayFooterView:(id)view forSection:(NSInteger)section { [self recordAuxiliarySection:section table:table];self.lastAuxiliaryView=view; }
- (void)tableView:(id)table didEndDisplayingHeaderView:(id)view forSection:(NSInteger)section { [self recordAuxiliarySection:section table:table];self.lastAuxiliaryView=view; }
- (void)tableView:(id)table didEndDisplayingFooterView:(id)view forSection:(NSInteger)section { [self recordAuxiliarySection:section table:table];self.lastAuxiliaryView=view; }
- (double)tableView:(id)table heightForRowAtIndexPath:(NSIndexPath *)path { (void)table;self.rowHits++;self.lastRowPath=path;return 71; }
- (id)tableView:(id)table trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path { (void)table;(void)path;self.unsupportedHits++;return [GapView new]; }
@end
@interface NSKVONotifying_NewMainFrameViewController : NewMainFrameViewController @end
@implementation NSKVONotifying_NewMainFrameViewController
- (Class)class { return NewMainFrameViewController.class; }
@end
@interface MainFrameTableView : MMTableView @end
@implementation MainFrameTableView @end
@interface NSKVONotifying_MainFrameTableView : MainFrameTableView @end
@implementation NSKVONotifying_MainFrameTableView
- (Class)class { return MainFrameTableView.class; }
@end
@interface NativeWrapperSubclass : MMTableViewOverridingDelegate @end
@implementation NativeWrapperSubclass @end
@interface NSKVONotifying_MMTableViewOverridingDelegate : MMTableViewOverridingDelegate @end
@implementation NSKVONotifying_MMTableViewOverridingDelegate
- (Class)class { return MMTableViewOverridingDelegate.class; }
@end
@interface ProxySubclass : CSGroupTableProxy @end
@implementation ProxySubclass @end
@interface NSKVONotifying_CSGroupTableProxy : CSGroupTableProxy @end
@implementation NSKVONotifying_CSGroupTableProxy
- (Class)class { return CSGroupTableProxy.class; }
@end
static NSUInteger SpacingChecks,SpacingFailures;
static void SpacingCheck(BOOL passed,NSString *message) {
    SpacingChecks++;
    if (!passed) { SpacingFailures++;if (SpacingFailures<=8) fprintf(stderr,"SPACING FAIL: %s\n",message.UTF8String); }
}
static void QuerySpacing(MMTableView *table,NewMainFrameViewController *owner) {
    BOOL nativeBefore=CSGroupUsesNativeIndices(table);
    SEL height=@selector(tableView:heightForHeaderInSection:),view=@selector(tableView:viewForHeaderInSection:);
    for (NSNumber *pinned in @[@0,@10,@50]) for (NSNumber *normal in @[@0,@10,@50]) {
        owner.pinnedGap=pinned.doubleValue;owner.normalGap=normal.doubleValue;
        for (NSInteger section=0;section<3;section++) {
            double expected=section<2 ? owner.pinnedGap : owner.normalGap;
            NSUInteger heightHits=owner.heightHits,viewHits=owner.viewHits,nativeHeightHits=owner.nativeHeightHits,nativeViewHits=owner.nativeViewHits;
            CSGroupListAdapter *adapter=[CSGroupListAdapter adapterForTable:table];
            NSUInteger pathMappings=adapter.pathMappings;
            id delegate=table.delegate;
            BOOL heightAvailable=[delegate respondsToSelector:height],viewAvailable=[delegate respondsToSelector:view];
            SpacingCheck(heightAvailable && viewAvailable,@"installed wrapped proxy advertises both live header methods");
            if (!heightAvailable || !viewAvailable) continue;
            double actual=((double(*)(id,SEL,id,NSInteger))objc_msgSend)(delegate,height,table,section);
            GapView *gap=((id(*)(id,SEL,id,NSInteger))objc_msgSend)(delegate,view,table,section);
            SpacingCheck(fabs(actual-expected)<.001 && gap && fabs(gap.height-expected)<.001,
                @"wrapped proxy dispatch returns independent banner/pinned/normal height and view geometry");
            SpacingCheck(owner.heightHits==heightHits+1 && owner.viewHits==viewHits+1,
                @"each wrapped callback reaches the real owner exactly once");
            if (!adapter.usesNativeSessionModel)
                SpacingCheck(owner.nativeHeightHits==nativeHeightHits+1 && owner.nativeViewHits==nativeViewHits+1,
                    @"production adapter dispatch enters native indices while invoking both owner header methods");
            SpacingCheck(adapter.pathMappings==pathMappings,@"plain section header callbacks never run row-path mapping");
            SpacingCheck(CSGroupUsesNativeIndices(table)==nativeBefore,@"proxy dispatch restores the caller's index scope");
        }
    }
}
static NSArray<NSString *> *NumericHeaderSelectors(void) {
    return @[@"tableView:estimatedHeightForHeaderInSection:",@"tableView:heightForFooterInSection:",@"tableView:estimatedHeightForFooterInSection:"];
}
static NSArray<NSString *> *HeaderLifecycleSelectors(void) {
    return @[@"tableView:willDisplayHeaderView:forSection:",@"tableView:willDisplayFooterView:forSection:",
        @"tableView:didEndDisplayingHeaderView:forSection:",@"tableView:didEndDisplayingFooterView:forSection:"];
}
static void QueryHeaderProtocol(MMTableView *table,NewMainFrameViewController *owner) {
    CSGroupListAdapter *adapter=[CSGroupListAdapter adapterForTable:table];
    BOOL nativeBefore=CSGroupUsesNativeIndices(table);
    NSUInteger nativeHits=owner.nativeAuxiliaryHits,hits=owner.auxiliaryHits,mappings=adapter.pathMappings;
    for (NSInteger section=0;section<3;section++) {
        NSUInteger index=0;
        for (NSString *name in NumericHeaderSelectors()) {
            SEL selector=NSSelectorFromString(name);index++;
            SpacingCheck([table.delegate respondsToSelector:selector],@"installed delegate advertises each native optional numeric section callback");
            double value=((double(*)(id,SEL,id,NSInteger))objc_msgSend)(table.delegate,selector,table,section);
            SpacingCheck(value==100*index+section, @"production dispatcher preserves numeric header/footer and estimated results");
            SpacingCheck(owner.lastAuxiliaryTable==table && owner.lastAuxiliarySection==section,
                @"plain header/footer integer section and table arguments pass through unchanged");
        }
        SpacingCheck([table.delegate respondsToSelector:@selector(tableView:viewForFooterInSection:)],@"installed delegate advertises the native optional footer view callback");
        GapView *footer=((id(*)(id,SEL,id,NSInteger))objc_msgSend)(table.delegate,@selector(tableView:viewForFooterInSection:),table,section);
        SpacingCheck(footer.height==400+section,@"production dispatcher preserves native footer view result");
        GapView *marker=[GapView new];
        for (NSString *name in HeaderLifecycleSelectors()) {
            SpacingCheck([table.delegate respondsToSelector:NSSelectorFromString(name)],@"installed delegate advertises each native optional section display callback");
            ((void(*)(id,SEL,id,id,NSInteger))objc_msgSend)(table.delegate,NSSelectorFromString(name),table,marker,section);
            SpacingCheck(owner.lastAuxiliaryTable==table && owner.lastAuxiliaryView==marker && owner.lastAuxiliarySection==section,
                @"header/footer display lifecycle retains view identity, table and section");
        }
    }
    SpacingCheck(owner.auxiliaryHits==hits+24 && owner.nativeAuxiliaryHits==nativeHits+24,
        @"all 24 auxiliary section callbacks enter the owner exactly once inside production native scope");
    SpacingCheck(adapter.pathMappings==mappings && CSGroupUsesNativeIndices(table)==nativeBefore,
        @"header/footer protocol callbacks avoid row mapping and restore the caller index scope");
}
static void QueryNeutralHeaders(MMTableView *table,NewMainFrameViewController *owner) {
    NSUInteger hits=owner.heightHits+owner.viewHits+owner.auxiliaryHits;
    BOOL nativeBefore=CSGroupUsesNativeIndices(table);
    @try {
        for (NSInteger section=0;section<3;section++) {
            for (NSString *name in [NumericHeaderSelectors() arrayByAddingObject:@"tableView:heightForHeaderInSection:"])
                SpacingCheck(((double(*)(id,SEL,id,NSInteger))objc_msgSend)(table.delegate,NSSelectorFromString(name),table,section)==0,
                    @"native wrapper protocol-signature fallback gives neutral numeric results for a late nil-target callback");
            for (NSString *name in @[@"tableView:viewForHeaderInSection:",@"tableView:viewForFooterInSection:"])
                SpacingCheck(((id(*)(id,SEL,id,NSInteger))objc_msgSend)(table.delegate,NSSelectorFromString(name),table,section)==nil,
                    @"native wrapper protocol-signature fallback gives nil for a late missing-target view callback");
            for (NSString *name in HeaderLifecycleSelectors())
                ((void(*)(id,SEL,id,id,NSInteger))objc_msgSend)(table.delegate,NSSelectorFromString(name),table,nil,section);
        }
    } @catch (NSException *exception) {
        SpacingCheck(NO,[NSString stringWithFormat:@"late missing-target header protocol callback must not throw: %@",exception]);
    }
    SpacingCheck(owner.heightHits+owner.viewHits+owner.auxiliaryHits==hits && CSGroupUsesNativeIndices(table)==nativeBefore,
        @"nil-target full header callbacks do not enter the former owner or leak an index scope");
}
static void QueryProductionGateAndMapper(MMTableView *table,NewMainFrameViewController *owner) {
    CSGroupListAdapter *adapter=[CSGroupListAdapter adapterForTable:table];
    CSGroupTableProxy *proxy=adapter.proxies[@1];
    SEL selector=@selector(tableView:trailingSwipeActionsConfigurationForRowAtIndexPath:);
    NSIndexPath *display=[NSIndexPath indexPathWithIndex:2],*native=[NSIndexPath indexPathWithIndex:9];
    NSInvocation *invocation=[NSInvocation invocationWithMethodSignature:[proxy methodSignatureForSelector:selector]];
    invocation.selector=selector;[invocation setArgument:&table atIndex:2];[invocation setArgument:&display atIndex:3];
    NSUInteger before=owner.unsupportedHits;
    [invocation invokeWithTarget:proxy];
    __unsafe_unretained id result=nil;[invocation getReturnValue:&result];
    SpacingCheck(adapter.isActive ? result==nil && owner.unsupportedHits==before : result!=nil && owner.unsupportedHits==before+1,
        @"the actual production selector gate blocks unsupported captured-index callbacks only while projected");
    CSGroupWithNativeIndices(table, ^{
        NSUInteger hits=owner.unsupportedHits;
        id allowed=((id(*)(id,SEL,id,id))objc_msgSend)(table.delegate,selector,table,display);
        SpacingCheck(allowed!=nil && owner.unsupportedHits==hits+1,
            @"an explicit native-index scope permits the original captured-index callback");
    });
    CSGroupRow *row=[CSGroupRow new];row.userName=@"fixture-user";row.nativePath=native;
    adapter.projection=[ForwardingProjection new];adapter.projection.row=row;
    NSUInteger mappings=adapter.pathMappings,hits=owner.rowHits;
    double height=((double(*)(id,SEL,id,id))objc_msgSend)(table.delegate,@selector(tableView:heightForRowAtIndexPath:),table,display);
    SpacingCheck(height==71 && owner.rowHits==hits+1 && [owner.lastRowPath isEqual:(adapter.isActive ? native : display)],
        @"the production row mapper converts display paths only in the projected domain");
    SpacingCheck(adapter.pathMappings==mappings+(adapter.isActive ? 1 : 0),
        @"the actual row callback exercises the production mapping boundary exactly once when projected");
}
static void CheckPendingSetter(MMTableView *table,CSGroupTableProxy *previous,NewMainFrameViewController *owner) {
    SpacingCheck(table.externalTableDelegate==previous && previous.target==owner,
        @"the native setter still sees its previously installed live proxy while publication is pending");
    SEL selector=@selector(tableView:heightForHeaderInSection:);
    BOOL available=[table.delegate respondsToSelector:selector];
    SpacingCheck(available,@"the previous installed proxy advertises its callback inside the native setter");
    if (available) {
        NSUInteger before=owner.heightHits;
        double height=((double(*)(id,SEL,id,NSInteger))objc_msgSend)(table.delegate,selector,table,1);
        SpacingCheck(height==15 && owner.heightHits==before+1,
            @"a callback dispatched inside the native setter still reaches the previous owner exactly once");
    }
}
static void TestSubclassWrapperInputs(void) {
    for (Class incomingClass in @[MMTableViewOverridingDelegate.class,NativeWrapperSubclass.class,
            NSKVONotifying_MMTableViewOverridingDelegate.class,CSGroupTableProxy.class,
            ProxySubclass.class,NSKVONotifying_CSGroupTableProxy.class]) {
        MMTableView *table=[MMTableView new];table.wrapNativeDelegate=YES;
        NewMainFrameViewController *owner=[NSKVONotifying_NewMainFrameViewController new];
        owner->m_tableView=table;owner.gapEnabled=YES;owner.pinnedGap=15;owner.normalGap=30;
        table.delegate=owner;
        CSGroupListAdapter *adapter=[CSGroupListAdapter new];adapter.table=table;adapter.controller=owner;adapter.isActive=YES;
        objc_setAssociatedObject(table,&AdapterKey,adapter,OBJC_ASSOCIATION_ASSIGN);[adapter installProxies];
        __weak id temporary;
        @autoreleasepool {
            id incoming=[incomingClass new];temporary=incoming;
            [incoming setTarget:owner];
            if ([incoming isKindOfClass:CSGroupTableProxy.class]) [(CSGroupTableProxy *)incoming setAdapter:adapter];
            table.delegate=incoming;
            SpacingCheck(adapter.proxies[@1].target==owner && table.externalTableDelegate==adapter.proxies[@1],
                @"base, ordinary subclass and KVO wrapper inputs unwrap to the real owner before delegate publication");
        }
        SpacingCheck(temporary==nil && adapter.proxies[@1].target==owner,
            @"a temporary wrapper can leave scope without zeroing the installed proxy's weak native target");
        SEL selector=@selector(tableView:heightForHeaderInSection:);
        BOOL available=[table.delegate respondsToSelector:selector];
        SpacingCheck(available,@"wrapped delegate callback stays available after temporary wrapper deallocation");
        if (available) {
            NSUInteger before=owner.heightHits;
            double height=((double(*)(id,SEL,id,NSInteger))objc_msgSend)(table.delegate,selector,table,1);
            SpacingCheck(height==15 && owner.heightHits==before+1,
                @"the installed wrapper continues dispatching gap callbacks to the actual owner after input deallocation");
        }
        objc_setAssociatedObject(table,&AdapterKey,nil,OBJC_ASSOCIATION_ASSIGN);
    }
}
static CSGroupTableProxy *InstalledProxy(MMTableView *table) {
    id physical=table.delegate;
    for (NSUInteger depth=0;physical && depth<16;depth++) {
        if ([physical isKindOfClass:CSGroupTableProxy.class]) return physical;
        if (![physical isKindOfClass:MMTableViewOverridingDelegate.class]) return nil;
        physical=[physical target];
    }
    return nil;
}
static NewMainFrameViewController *GapOwner(MMTableView *table,double gap) {
    NewMainFrameViewController *owner=[NSKVONotifying_NewMainFrameViewController new];
    owner->m_tableView=table;owner.gapEnabled=YES;owner.pinnedGap=gap;owner.normalGap=gap+5;
    return owner;
}
static void CheckPublishedOwner(MMTableView *table,CSGroupListAdapter *adapter,
        NewMainFrameViewController *expected,CSGroupTableProxy *previous,NSString *scenario) {
    CSGroupTableProxy *installed=InstalledProxy(table);
    SpacingCheck(installed && installed.target==expected,
        [scenario stringByAppendingString:@": final physical delegate retains the actually published live owner"]);
    SpacingCheck(installed && adapter.proxies[@1]==installed,
        [scenario stringByAppendingString:@": adapter current identity equals the final physical delegate proxy"]);
    SEL selector=@selector(tableView:heightForHeaderInSection:);
    BOOL available=[table.delegate respondsToSelector:selector];
    SpacingCheck(available,[scenario stringByAppendingString:@": published header remains available"]);
    if (available) {
        NSUInteger before=expected.heightHits;
        double height=((double(*)(id,SEL,id,NSInteger))objc_msgSend)(table.delegate,selector,table,1);
        SpacingCheck(height==expected.pinnedGap && expected.heightHits==before+1,
            [scenario stringByAppendingString:@": final physical chain dispatches once to the published owner"]);
    }
    SpacingCheck(previous!=installed && previous.target==nil,
        [scenario stringByAppendingString:@": the no-longer-installed previous proxy is retired"]);
    SpacingCheck(adapter.delegatePublicationDepth==0 && !adapter.delegatePublicationCandidates,
        [scenario stringByAppendingString:@": the outermost transaction releases its candidate set and depth"]);
}
static void TestNestedDelegatePublication(void) {
    // No manual target clearing: the pre-fix production finally block itself
    // retires P2 while its outer native setter still intends to publish it.
    for (NSNumber *wrapped in @[@YES,@NO]) for (NSNumber *active in @[@YES,@NO])
        for (NSString *innerMode in @[@"live",@"nil",@"throw",@"reject"]) {
        MMTableView *table=[MMTableView new];table.wrapNativeDelegate=wrapped.boolValue;
        NewMainFrameViewController *initial=GapOwner(table,5),*outer=GapOwner(table,15),*inner=GapOwner(table,30);
        table.delegate=initial;
        CSGroupListAdapter *adapter=[CSGroupListAdapter new];adapter.table=table;adapter.controller=initial;adapter.isActive=active.boolValue;
        objc_setAssociatedObject(table,&AdapterKey,adapter,OBJC_ASSOCIATION_ASSIGN);[adapter installProxies];
        CSGroupTableProxy *previous=InstalledProxy(table);
        __weak MMTableView *weakTable=table;__weak CSGroupListAdapter *weakAdapter=adapter;
        __block CSGroupTableProxy *outerPrepared,*innerPrepared;
        __block BOOL caught=NO;__block NSUInteger callbacks=0;
        table.beforeLogicalDelegate=^{
            callbacks++;outerPrepared=weakAdapter.proxies[@1];
            weakTable.beforeLogicalDelegate=^{ innerPrepared=weakAdapter.proxies[@1]; };
            weakTable.throwNextLogicalDelegate=[innerMode isEqual:@"throw"];
            weakTable.rejectNextLogicalDelegate=[innerMode isEqual:@"reject"];
            @try { weakTable.delegate=[innerMode isEqual:@"nil"] ? nil : inner; }
            @catch (NSException *exception) { caught=[exception.name isEqual:@"NativeSetterFailure"]; }
        };
        table.delegate=outer;
        NSString *scenario=[NSString stringWithFormat:@"nested %@/%@/%@",wrapped,active,innerMode];
        SpacingCheck(callbacks==1 && caught==[innerMode isEqual:@"throw"],
            [scenario stringByAppendingString:@": inner failure semantics and single native reentry are preserved"]);
        CheckPublishedOwner(table,adapter,outer,previous,scenario);
        SpacingCheck(InstalledProxy(table)==outerPrepared,
            [scenario stringByAppendingString:@": the outer setter can publish P2 after the inner setter finishes"]);
        if (innerPrepared && innerPrepared!=outerPrepared)
            SpacingCheck(innerPrepared.target==nil,[scenario stringByAppendingString:@": inner candidate not ultimately installed is retired"]);
        objc_setAssociatedObject(table,&AdapterKey,nil,OBJC_ASSOCIATION_ASSIGN);
    }
    // Faithful host mutation boundaries: outer wrapped branch re-reads the
    // wrapper after its setter; outer direct branch clears it only after super.
    for (NSNumber *active in @[@YES,@NO]) for (NSNumber *direct in @[@YES,@NO]) {
        MMTableView *table=[MMTableView new];table.wrapNativeDelegate=YES;
        NewMainFrameViewController *initial=GapOwner(table,5),*outer=GapOwner(table,15),*inner=GapOwner(table,30);
        table.delegate=initial;
        CSGroupListAdapter *adapter=[CSGroupListAdapter new];adapter.table=table;adapter.controller=initial;adapter.isActive=active.boolValue;
        objc_setAssociatedObject(table,&AdapterKey,adapter,OBJC_ASSOCIATION_ASSIGN);[adapter installProxies];
        CSGroupTableProxy *previous=InstalledProxy(table);
        __weak MMTableView *weakTable=table;
        __block NSUInteger callbacks=0;
        void (^reenter)(void)=^{ callbacks++;weakTable.wrapNativeDelegate=YES;weakTable.delegate=inner; };
        table.wrapNativeDelegate=!direct.boolValue;
        if (direct.boolValue) table.afterNativeDelegate=reenter;
        else table.afterOverridingDelegate=reenter;
        table.delegate=outer;
        NSString *scenario=direct.boolValue ? @"native direct-super reentry" : @"native wrapper-property reentry";
        SpacingCheck(callbacks==1,[scenario stringByAppendingString:@": native mutation callback reenters once"]);
        CheckPublishedOwner(table,adapter,direct.boolValue ? inner : outer,previous,scenario);
        if (direct.boolValue) {
            SpacingCheck(!table.overridingDelegate && [table.externalTableDelegate isKindOfClass:MMTableViewOverridingDelegate.class],
                @"direct branch can leave a physical wrapper while externalTableDelegate returns that wrapper object");
            if ([table.externalTableDelegate isKindOfClass:MMTableViewOverridingDelegate.class])
                SpacingCheck([table.externalTableDelegate target]==InstalledProxy(table),
                    @"physical-wrapper traversal finds the inner proxy despite the cleared wrapper property");
        }
        objc_setAssociatedObject(table,&AdapterKey,nil,OBJC_ASSOCIATION_ASSIGN);
    }
    // If the outer native setter aborts after the inner one publishes, the
    // inner chain (including an explicit nil) is the final committed result.
    for (NSNumber *wrapped in @[@YES,@NO]) for (NSNumber *innerNil in @[@YES,@NO])
        for (NSNumber *outerThrows in @[@YES,@NO]) {
        MMTableView *table=[MMTableView new];table.wrapNativeDelegate=wrapped.boolValue;
        NewMainFrameViewController *initial=GapOwner(table,5),*outer=GapOwner(table,15),*inner=GapOwner(table,30);
        table.delegate=initial;
        CSGroupListAdapter *adapter=[CSGroupListAdapter new];adapter.table=table;adapter.controller=initial;adapter.isActive=YES;
        objc_setAssociatedObject(table,&AdapterKey,adapter,OBJC_ASSOCIATION_ASSIGN);[adapter installProxies];
        CSGroupTableProxy *previous=InstalledProxy(table);
        __weak MMTableView *weakTable=table;__weak CSGroupListAdapter *weakAdapter=adapter;
        __block CSGroupTableProxy *outerPrepared;
        table.beforeLogicalDelegate=^{
            outerPrepared=weakAdapter.proxies[@1];
            weakTable.delegate=innerNil.boolValue ? nil : inner;
            weakTable.throwNextLogicalDelegate=outerThrows.boolValue;
            weakTable.rejectNextLogicalDelegate=!outerThrows.boolValue;
        };
        BOOL caught=NO;
        @try { table.delegate=outer; }
        @catch (NSException *exception) { caught=[exception.name isEqual:@"NativeSetterFailure"]; }
        SpacingCheck(caught==outerThrows.boolValue,@"an aborting outer setter propagates only the native exception");
        if (innerNil.boolValue) {
            SpacingCheck(!InstalledProxy(table) && !adapter.proxies[@1],
                @"an aborted outer publication preserves the inner explicitly nil delegate and removes stale current identity");
            SpacingCheck(previous.target==nil && outerPrepared.target==nil,
                @"explicit nil ultimately installed retires every pending own proxy candidate");
            double neutral=((double(*)(id,SEL,id,NSInteger))objc_msgSend)(table.delegate,@selector(tableView:heightForHeaderInSection:),table,1);
            SpacingCheck(neutral==0,@"the inner explicit-nil final chain returns a neutral late header callback");
        } else {
            CheckPublishedOwner(table,adapter,inner,previous,@"outer native abort after inner publication");
            SpacingCheck(outerPrepared.target==nil,@"an outer candidate never published after inner success is retired");
        }
        SpacingCheck(adapter.delegatePublicationDepth==0 && !adapter.delegatePublicationCandidates,
            @"native abort at the outer boundary still unwinds the entire publication transaction");
        objc_setAssociatedObject(table,&AdapterKey,nil,OBJC_ASSOCIATION_ASSIGN);
    }
}
static BOOL TestSpacingAfterTargetLoss(void) {
    NSUInteger nestedChecks=SpacingChecks,nestedFailures=SpacingFailures;
    TestNestedDelegatePublication();
    printf("Group nested delegate publication: %lu checks, %lu failures; no manual weak-target clearing\n",
        (unsigned long)(SpacingChecks-nestedChecks),(unsigned long)(SpacingFailures-nestedFailures));
    TestSubclassWrapperInputs();
    for (NSNumber *wrapped in @[@YES,@NO]) for (NSNumber *active in @[@YES,@NO]) {
        MMTableView *table=[NSKVONotifying_MainFrameTableView new];table.wrapNativeDelegate=wrapped.boolValue;
        NewMainFrameViewController *owner=[NSKVONotifying_NewMainFrameViewController new];owner->m_tableView=table;owner.gapEnabled=YES;
        table.delegate=owner;
        CSGroupListAdapter *adapter=[CSGroupListAdapter new];adapter.table=table;adapter.controller=owner;adapter.isActive=active.boolValue;
        objc_setAssociatedObject(table,&AdapterKey,adapter,OBJC_ASSOCIATION_ASSIGN);
        [adapter installProxies];
        CSGroupTableProxy *proxy=adapter.proxies[@1];
        QuerySpacing(table,owner);
        QueryHeaderProtocol(table,owner);
        QueryProductionGateAndMapper(table,owner);
        [proxy respondsToSelector:@selector(tableView:heightForHeaderInSection:)];
        [proxy respondsToSelector:@selector(tableView:viewForHeaderInSection:)];
        proxy.target=nil;
        SpacingCheck(table.externalTableDelegate==proxy && owner->m_tableView==table,
            @"failure fixture preserves the actual owner/table and the installed proxy with a missing target");
        NSUInteger hits=owner.heightHits;
        double missing=((double(*)(id,SEL,id,NSInteger))objc_msgSend)(proxy,@selector(tableView:heightForHeaderInSection:),table,1);
        SpacingCheck(missing==0 && owner.heightHits==hits,@"lost proxy target reproduces zero height without entering owner Hook");
        QueryNeutralHeaders(table,owner);
        [adapter installProxies];
        SpacingCheck(table.externalTableDelegate!=nil && ((CSGroupTableProxy *)table.externalTableDelegate).target==owner,
            @"reinstallation recovers the verified native owner instead of perpetuating the dead proxy");
        NSUInteger restoredHits=owner.heightHits;
        double stale=((double(*)(id,SEL,id,NSInteger))objc_msgSend)(proxy,@selector(tableView:heightForHeaderInSection:),table,1);
        SpacingCheck(stale==0 && owner.heightHits==restoredHits,
            @"a queued callback to the old retired proxy remains neutral after recovery");
        QuerySpacing(table,owner);
        QueryHeaderProtocol(table,owner);
        CSGroupWithNativeIndices(table, ^{ QuerySpacing(table,owner); });
        CSGroupWithNativeIndices(table, ^{ QueryHeaderProtocol(table,owner); });
        SpacingCheck(!CSGroupUsesNativeIndices(table),@"native-scope spacing probe releases the outer scope");
        SEL captured=@selector(tableView:trailingSwipeActionsConfigurationForRowAtIndexPath:);
        SpacingCheck([table.delegate respondsToSelector:captured]==!adapter.isActive,
            @"recovery retains the projected captured-index callback gate");
        owner.gapEnabled=NO;
        BOOL available=[table.delegate respondsToSelector:@selector(tableView:heightForHeaderInSection:)];
        double disabled=available ? ((double(*)(id,SEL,id,NSInteger))objc_msgSend)(table.delegate,@selector(tableView:heightForHeaderInSection:),table,1) : -1;
        SpacingCheck(disabled==0,@"disabled list rounding preserves native zero header height after recovery");
        objc_setAssociatedObject(table,&AdapterKey,nil,OBJC_ASSOCIATION_ASSIGN);
    }
    // The native model never installs a second projection delegate.
    MMTableView *nativeTable=[MMTableView new];nativeTable.wrapNativeDelegate=YES;
    NewMainFrameViewController *nativeOwner=[NewMainFrameViewController new];nativeOwner->m_tableView=nativeTable;nativeOwner.gapEnabled=YES;
    nativeTable.delegate=nativeOwner;
    CSGroupListAdapter *nativeAdapter=[CSGroupListAdapter new];nativeAdapter.table=nativeTable;nativeAdapter.controller=nativeOwner;
    nativeAdapter.usesNativeSessionModel=YES;nativeAdapter.isActive=YES;
    objc_setAssociatedObject(nativeTable,&AdapterKey,nativeAdapter,OBJC_ASSOCIATION_ASSIGN);
    [nativeAdapter installProxies];
    SpacingCheck(nativeTable.externalTableDelegate==nativeOwner && !nativeAdapter.proxies.count,
        @"native session mode retains the established native delegate");
    QuerySpacing(nativeTable,nativeOwner);
    objc_setAssociatedObject(nativeTable,&AdapterKey,nil,OBJC_ASSOCIATION_ASSIGN);
    for (NSNumber *mode in @[@0,@1,@2,@3]) {
        MMTableView *table=[MMTableView new];table.wrapNativeDelegate=YES;
        NewMainFrameViewController *owner=[NewMainFrameViewController new];owner->m_tableView=table;
        table.delegate=owner;
        CSGroupListAdapter *adapter=[CSGroupListAdapter new];adapter.table=table;adapter.controller=owner;adapter.isActive=YES;
        objc_setAssociatedObject(table,&AdapterKey,adapter,OBJC_ASSOCIATION_ASSIGN);
        [adapter installProxies];
        HeaderDelegate *other=[HeaderDelegate new];
        CSGroupListAdapter *foreignAdapter=[CSGroupListAdapter new];
        CSGroupTableProxy *foreign=[CSGroupTableProxy new];foreign.adapter=foreignAdapter;
        if (mode.integerValue==0) {
            owner->m_tableView=[UITableView new];adapter.proxies[@1].target=nil;
        } else if (mode.integerValue==1) {
            table.delegate=nil;
        } else if (mode.integerValue==2) {
            table.delegate=other;
        } else {
            [table assignLogicalDelegate:foreign];
        }
        [adapter installProxies];
        id logical=table.externalTableDelegate;
        id target=[logical isKindOfClass:CSGroupTableProxy.class] ? ((CSGroupTableProxy *)logical).target : logical;
        SpacingCheck(target!=owner,@"owner recovery cannot claim an unowned table, explicit nil, live replacement or foreign adapter proxy");
        if (mode.integerValue==1) SpacingCheck(logical==nil,@"an explicit native nil delegate remains nil");
        if (mode.integerValue==2) SpacingCheck(target==other,@"a different live native delegate remains installed");
        objc_setAssociatedObject(table,&AdapterKey,nil,OBJC_ASSOCIATION_ASSIGN);
    }
    // Defensive publication boundaries; these are not a claim about the
    // device's native setter refusing or throwing for this request.
    for (NSNumber *throws in @[@NO,@YES]) {
        MMTableView *table=[MMTableView new];table.wrapNativeDelegate=YES;
        NewMainFrameViewController *owner=[NewMainFrameViewController new];owner->m_tableView=table;
        owner.gapEnabled=YES;owner.pinnedGap=15;owner.normalGap=30;table.delegate=owner;
        CSGroupListAdapter *adapter=[CSGroupListAdapter new];adapter.table=table;adapter.controller=owner;adapter.isActive=YES;
        objc_setAssociatedObject(table,&AdapterKey,adapter,OBJC_ASSOCIATION_ASSIGN);[adapter installProxies];
        CSGroupTableProxy *previous=adapter.proxies[@1];
        [previous respondsToSelector:@selector(tableView:heightForHeaderInSection:)];
        HeaderDelegate *replacement=[HeaderDelegate new];
        table.rejectNextLogicalDelegate=!throws.boolValue;table.throwNextLogicalDelegate=throws.boolValue;
        __block NSUInteger setterCallbacks=0;
        __weak MMTableView *pendingTable=table;
        __weak NewMainFrameViewController *pendingOwner=owner;
        table.beforeLogicalDelegate=^{ setterCallbacks++;CheckPendingSetter(pendingTable,previous,pendingOwner); };
        BOOL caught=NO;
        @try { table.delegate=replacement; }
        @catch (NSException *exception) { caught=[exception.name isEqual:@"NativeSetterFailure"]; }
        SpacingCheck(caught==throws.boolValue,@"setter publication propagates native failure without swallowing it");
        SpacingCheck(table.externalTableDelegate==previous && previous.target==owner && adapter.proxies[@1]==previous,
            @"a rejected or throwing setter preserves the installed live proxy and adapter identity");
        NSUInteger before=owner.heightHits;
        double height=((double(*)(id,SEL,id,NSInteger))objc_msgSend)(previous,@selector(tableView:heightForHeaderInSection:),table,1);
        SpacingCheck(height==15 && owner.heightHits==before+1,@"failed delegate publication leaves native spacing dispatch alive");
        table.beforeLogicalDelegate=^{ setterCallbacks++;CheckPendingSetter(pendingTable,previous,pendingOwner); };
        table.delegate=replacement;
        SpacingCheck(setterCallbacks==2,@"the pending-publication callback executes exactly once for each attempted native setter");
        SpacingCheck(table.externalTableDelegate==adapter.proxies[@1] && adapter.proxies[@1].target==replacement,
            @"a later successful native setter installs the requested replacement");
        before=owner.heightHits;
        double retired=((double(*)(id,SEL,id,NSInteger))objc_msgSend)(previous,@selector(tableView:heightForHeaderInSection:),table,1);
        SpacingCheck(retired==0 && owner.heightHits==before,@"only successful replacement retires the previous proxy's callbacks");
        objc_setAssociatedObject(table,&AdapterKey,nil,OBJC_ASSOCIATION_ASSIGN);
    }
    printf("Group proxy spacing: %lu checks, %lu failures; production proxy/install/setter/forwardInvocation/policy and real ObjC messages, host table doubles\n",
        (unsigned long)SpacingChecks,(unsigned long)SpacingFailures);
    return SpacingFailures==0;
}
'''
suffix=suffix.replace('int main(void)',tests+'\nint main(void)',1)
suffix=suffix.replace('return !(lifetime && nativeInstallation && cycles);','BOOL spacing=TestSpacingAfterTargetLoss();\n    return !(lifetime && nativeInstallation && cycles && spacing);')
with tempfile.TemporaryDirectory(prefix='wechat-proxy-spacing-') as directory:
    work=Path(directory)
    probe=work/'probe.m'
    probe.write_text(prefix+namespace['proxy']+suffix)
    subprocess.run(['xcrun','--sdk','macosx','clang','-fobjc-arc','-fblocks','-Wall','-Wextra','-Werror',
        '-framework','Foundation','-I'+str(ROOT/'Controllers'),str(probe),
        str(ROOT/'Controllers/CSGroupInvocationMapper.m'),str(ROOT/'Controllers/CSGroupIndexScope.m'),
        str(ROOT/'Controllers/CSListCornerSectionPolicy.m'),'-o',str(work/'probe')],check=True)
    completed=subprocess.run([str(work/'probe')],capture_output=True,text=True)
    print('\n'.join(line for line in completed.stdout.splitlines() if line.startswith(('Group proxy spacing:','Group nested delegate publication:'))))
    print(completed.stderr,end='',file=sys.stderr)
raise SystemExit(completed.returncode)
