"""Exercise production proxy and delegate hooks on macOS Foundation.

This is a host lifetime probe, not an iOS/UIKit animation reproduction.
Production files and user preferences are never modified.
"""
from pathlib import Path
import json
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent.parent
source = Path(sys.argv[1]).read_text() if len(sys.argv)>1 else (ROOT / 'Controllers/CSGroupListAdapter.m').read_text()
hooks = Path(sys.argv[2]).read_text() if len(sys.argv)>2 else (ROOT / 'Hooks/SessionGroupHooks.xm').read_text()
start = source.index('@interface CSGroupTableProxy : NSObject')
end = source.index('@implementation CSGroupListAdapter', start)
proxy = source[start:end]

def method(text, marker):
    start = text.index(marker)
    brace = text.index('{', start)
    depth = 0
    for end in range(brace, len(text)):
        if text[end] == '{':
            depth += 1
        elif text[end] == '}':
            depth -= 1
            if depth == 0:
                return text[start:end+1]
    raise AssertionError(marker)

install = method(source, '- (void)installProxies {')
retarget = method(source, '- (id)proxyForTarget:')
delegate_install = method(source, '- (void)setDelegateTarget:') if '- (void)setDelegateTarget:' in source else ''
def delegate_hook(cls, original):
    marker = '%hook ' + cls + '\n'
    setter = '- (void)setDelegate:(id)delegate'
    if marker not in hooks or setter not in hooks.split(marker, 1)[1].split('%end', 1)[0]:
        return setter + ' { ' + original + 'delegate]; }'
    body = method(hooks.split(marker, 1)[1].split('%end', 1)[0], setter)
    return re.sub(r'%orig\(([^\n]+)\);', lambda m: original + m[1] + '];', body).replace('%orig;', original + 'delegate];')

prefix = r'''
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "CSGroupInvocationMapper.h"
#import "CSListCornerSectionPolicy.h"
@class UITableViewCell, CSGroupTableProxy;
@interface UITableView : NSObject
@property(nonatomic,strong) id delegate,dataSource,prefetchDataSource;
@property(nonatomic) BOOL headerCapability;
@property(nonatomic) NSUInteger delegateAssignments;
@end
static BOOL CSGroupUsesNativeIndices(id table) { (void)table; return NO; }
@interface CSGroupListAdapter : NSObject
@property(nonatomic,strong) UITableView *table;
@property(nonatomic,weak) id controller;
@property(nonatomic) BOOL isActive;
@property(nonatomic) BOOL usesNativeSessionModel,publishing;
@property(nonatomic,strong) NSMutableDictionary<NSNumber *,CSGroupTableProxy *> *proxies;
@property(nonatomic,strong) NSMutableSet<CSGroupTableProxy *> *delegatePublicationCandidates;
@property(nonatomic) NSUInteger delegatePublicationDepth;
@property(nonatomic) NSUInteger forwards,refreshes;
+ (instancetype)adapterForTable:(id)table;
- (void)requestRefresh;
- (UITableViewCell *)cellForDisplayPath:(NSIndexPath *)path target:(id)target;
- (void)forwardInvocation:(NSInvocation *)inv target:(id)target;
@end
@interface CSGroupListAdapter (DelegateInstallation)
- (void)installProxies;
- (id)proxyForTarget:(id)target role:(NSUInteger)role;
- (void)setDelegateTarget:(id)target usingSetter:(void (^)(id))setter;
@end
static char AdapterKey;
@implementation CSGroupListAdapter
- (instancetype)init {
    if ((self=[super init])) _proxies=[NSMutableDictionary new];
    return self;
}
+ (instancetype)adapterForTable:(id)table { return objc_getAssociatedObject(table,&AdapterKey); }
- (void)requestRefresh { self.refreshes++; }
- (UITableViewCell *)cellForDisplayPath:(NSIndexPath *)path target:(id)target { (void)path; (void)target; return nil; }
- (void)forwardInvocation:(NSInvocation *)inv target:(id)target {
    self.forwards++;
    NSUInteger length=inv.methodSignature.methodReturnLength;
    if (length) { void *zero=calloc(1,length); [inv setReturnValue:zero]; free(zero); }
    if (target) [inv invokeWithTarget:target];
}
@end
@protocol HeaderCapability <NSObject> @end
@protocol UITableViewDelegate <NSObject>
@optional
- (double)tableView:(id)table heightForHeaderInSection:(NSInteger)section;
- (double)tableView:(id)table heightForRowAtIndexPath:(NSIndexPath *)path;
- (double)tableView:(id)table estimatedHeightForHeaderInSection:(NSInteger)section;
- (double)tableView:(id)table heightForFooterInSection:(NSInteger)section;
- (double)tableView:(id)table estimatedHeightForFooterInSection:(NSInteger)section;
- (id)tableView:(id)table viewForHeaderInSection:(NSInteger)section;
- (id)tableView:(id)table viewForFooterInSection:(NSInteger)section;
- (void)tableView:(id)table willDisplayHeaderView:(id)view forSection:(NSInteger)section;
- (void)tableView:(id)table willDisplayFooterView:(id)view forSection:(NSInteger)section;
- (void)tableView:(id)table didEndDisplayingHeaderView:(id)view forSection:(NSInteger)section;
- (void)tableView:(id)table didEndDisplayingFooterView:(id)view forSection:(NSInteger)section;
@end
@protocol UIScrollViewDelegate <NSObject>
@optional
- (BOOL)scrollViewShouldScrollToTop:(id)scrollView;
@end
@interface HeaderDelegate : NSObject <HeaderCapability>
- (double)tableView:(id)table heightForHeaderInSection:(NSInteger)section;
@end
@implementation HeaderDelegate
- (double)tableView:(id)table heightForHeaderInSection:(NSInteger)section { (void)table; (void)section; return 23.0; }
@end
'''
surface=(ROOT/'Controllers/CSSessionTableSurface.h').read_text()
prefix+='\n'+method(surface, 'NS_INLINE UITableView * _Nullable CSSessionTableForMainOwner(')+'\n'
if 'CSListCornerOwnsTable(' in install:  # Optional older adapter for the negative control.
    context=(ROOT/'Controllers/CSListCornerPageContext.m').read_text()
    prefix+='\n'.join(method(context,marker) for marker in [
        'static NSString *CSListCornerOwnerName(', 'static id CSListCornerObjectIvar(',
        'UITableView *CSListCornerOwnedTable(', 'BOOL CSListCornerOwnsTable('])+'\n'
if not delegate_install:
    prefix=prefix.replace('- (void)setDelegateTarget:(id)target usingSetter:(void (^)(id))setter;\n','')
suffix = r'''
@implementation CSGroupListAdapter (DelegateInstallation)
INSTALL_PROXIES
RETARGET_PROXY
DELEGATE_INSTALL
@end

@implementation UITableView
@synthesize delegate=_delegate;
- (void)assignNativeDelegate:(id)delegate {
    _delegate=delegate;
    self.delegateAssignments++;
    self.headerCapability=[delegate respondsToSelector:@selector(tableView:heightForHeaderInSection:)];
}
BASE_DELEGATE_HOOK
@end

@interface MMTableViewOverridingDelegate : NSObject
@property(nonatomic,weak) id target;
@property(nonatomic) NSUInteger queryDepth;
@end
@implementation MMTableViewOverridingDelegate
- (BOOL)respondsToSelector:(SEL)selector {
    if ([super respondsToSelector:selector]) return YES;
    if (self.queryDepth>=3)
        [NSException raise:@"NativeDelegateCycle" format:@"Repeated native wrapper capability lookup"];
    self.queryDepth++;
    @try { return [self.target respondsToSelector:selector]; }
    @finally { self.queryDepth--; }
}
- (id)forwardingTargetForSelector:(SEL)selector {
    id target=self.target;
    return [target respondsToSelector:selector] ? target : [super forwardingTargetForSelector:selector];
}
- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector {
    NSMethodSignature *signature=[self.target methodSignatureForSelector:selector];
    if (signature) return signature;
    struct objc_method_description description=protocol_getMethodDescription(@protocol(UITableViewDelegate),selector,NO,YES);
    if (!description.types) description=protocol_getMethodDescription(@protocol(UIScrollViewDelegate),selector,NO,YES);
    return description.types ? [NSMethodSignature signatureWithObjCTypes:description.types] : [super methodSignatureForSelector:selector];
}
- (void)forwardInvocation:(NSInvocation *)invocation {
    id target=self.target;
    if ([target respondsToSelector:invocation.selector]) [invocation invokeWithTarget:target];
    else if (invocation.methodSignature.methodReturnLength) {
        NSMutableData *zero=[NSMutableData dataWithLength:invocation.methodSignature.methodReturnLength];
        [invocation setReturnValue:zero.mutableBytes];
    }
}
@end

@interface MMTableView : UITableView
@property(nonatomic,strong) MMTableViewOverridingDelegate *overridingDelegate;
@property(nonatomic) BOOL wrapNativeDelegate;
@end
@implementation MMTableView
- (id)externalTableDelegate {
    return self.overridingDelegate ? self.overridingDelegate.target : [super delegate];
}
- (void)assignLogicalDelegate:(id)delegate {
    if (delegate==self.externalTableDelegate || delegate==[super delegate]) return;
    if (self.wrapNativeDelegate) {
        self.overridingDelegate=[MMTableViewOverridingDelegate new];
        self.overridingDelegate.target=delegate;
        [super setDelegate:self.overridingDelegate];
    } else {
        self.overridingDelegate=nil;
        [super setDelegate:delegate];
    }
}
LOGICAL_DELEGATE_HOOK
@end

@interface ReentrantDelegate : HeaderDelegate
@property(nonatomic,weak) CSGroupTableProxy *proxy;
@property(nonatomic) NSUInteger calls;
@end
@implementation ReentrantDelegate
- (double)tableView:(id)table heightForHeaderInSection:(NSInteger)section {
    if (++self.calls>3)
        [NSException raise:@"DelegateInvocationCycle" format:@"Repeated delegate invocation"];
    return ((double(*)(id,SEL,id,NSInteger))objc_msgSend)(self.proxy,_cmd,table,section);
}
@end

static BOOL Check(BOOL match,NSString *name) {
    if (!match) fprintf(stderr,"FAIL: %s\n",name.UTF8String);
    return match;
}

static BOOL TestNativeDelegateInstallation(void) {
    BOOL passed=YES;
    for (NSNumber *wrapped in @[@YES,@NO]) {
        @try {
            MMTableView *table=[MMTableView new];
            table.wrapNativeDelegate=wrapped.boolValue;
            HeaderDelegate *original=[HeaderDelegate new];
            NSObject *replacement=[NSObject new];
            table.delegate=original;
            CSGroupListAdapter *adapter=[CSGroupListAdapter new];
            adapter.table=table; adapter.isActive=YES;
            objc_setAssociatedObject(table,&AdapterKey,adapter,OBJC_ASSOCIATION_ASSIGN);
            [adapter installProxies];
            CSGroupTableProxy *proxy=adapter.proxies[@1];
            passed &= Check(proxy && proxy.target==original && table.externalTableDelegate==proxy && table.headerCapability,
                @"installation forwards native options through the logical delegate");
            passed &= Check((table.overridingDelegate!=nil)==wrapped.boolValue && adapter.refreshes==1,
                @"optional native wrapper is preserved and has no duplicate refresh");
            NSUInteger before=table.delegateAssignments;
            table.delegate=replacement;
            CSGroupTableProxy *retargeted=adapter.proxies[@1];
            passed &= Check(retargeted!=proxy && table.externalTableDelegate==retargeted &&
                retargeted.target==replacement && !proxy.target && !table.headerCapability &&
                table.delegateAssignments==before+1,
                @"a different logical delegate invalidates cached UIKit capabilities");
            double delayed=((double(*)(id,SEL,id,NSInteger))objc_msgSend)(proxy,
                @selector(tableView:heightForHeaderInSection:),table,0);
            passed &= Check(delayed==0,@"retired proxy keeps the old signature and ignores an already queued callback");
            MMTableViewOverridingDelegate *nativeWrapper=table.overridingDelegate;
            if (nativeWrapper) {
                table.delegate=nativeWrapper;
                passed &= Check(table.externalTableDelegate==retargeted && retargeted.target==replacement,
                    @"host wrapper handed back to the setter does not become a proxy target");
            }
            objc_setAssociatedObject(table,&AdapterKey,nil,OBJC_ASSOCIATION_ASSIGN);
            table.delegate=retargeted.target;
            passed &= Check(table.externalTableDelegate==replacement,@"retiring adapter restores the real logical delegate");
            table.delegate=nil;
            passed &= Check(table.externalTableDelegate==nil,@"host's nil logical delegate remains nil");
        } @catch (NSException *exception) {
            passed &= Check(NO,exception.reason);
        }
    }
    UITableView *legacy=[UITableView new];
    HeaderDelegate *hostDelegate=[HeaderDelegate new];
    CSGroupListAdapter *legacyAdapter=[CSGroupListAdapter new];
    legacyAdapter.table=legacy;
    objc_setAssociatedObject(legacy,&AdapterKey,legacyAdapter,OBJC_ASSOCIATION_ASSIGN);
    legacy.delegate=hostDelegate;
    passed &= Check(legacy.headerCapability && legacy.delegate==legacyAdapter.proxies[@1] &&
        legacyAdapter.proxies[@1].target==hostDelegate && legacyAdapter.refreshes==1,
        @"plain UITableView retains legacy delegate wrapping");
    return passed;
}

static BOOL TestProxyCycles(void) {
    BOOL passed=YES;
    CSGroupListAdapter *adapter=[CSGroupListAdapter new];
    CSGroupTableProxy *proxy=[CSGroupTableProxy new];
    proxy.adapter=adapter; adapter.isActive=YES;
    SEL selector=@selector(tableView:heightForHeaderInSection:);
    HeaderDelegate *live=[HeaderDelegate new];
    proxy.target=live;
    passed &= Check([proxy respondsToSelector:selector] && [proxy conformsToProtocol:@protocol(HeaderCapability)],
        @"ordinary target advertises its optional callback and protocol");
    MMTableViewOverridingDelegate *wrapper=[MMTableViewOverridingDelegate new];
    wrapper.target=proxy; proxy.target=wrapper;
    @try {
        passed &= Check(![proxy respondsToSelector:selector] && [proxy methodSignatureForSelector:selector]!=nil,
            @"capability cycle terminates and earlier callback signature remains usable");
    } @catch (NSException *exception) {
        passed &= Check(NO,exception.reason);
    }
    ReentrantDelegate *reentrant=[ReentrantDelegate new];
    reentrant.proxy=proxy; proxy.target=reentrant;
    @try {
        double value=((double(*)(id,SEL,id,NSInteger))objc_msgSend)(proxy,selector,nil,0);
        passed &= Check(value==0.0 && adapter.forwards==1 && reentrant.calls==1,
            @"delegate invocation that forwards back to the same proxy terminates");
    } @catch (NSException *exception) {
        passed &= Check(NO,exception.reason);
    }
    proxy.target=live;
    CSGroupTableProxy *own=[adapter proxyForTarget:proxy role:1];
    passed &= Check(own!=proxy && own.target==live &&
        [adapter proxyForTarget:own role:1]==own &&
        [adapter proxyForTarget:own role:0]!=own,@"each role retains its own proxy over the native target");
    wrapper.target=wrapper;
    passed &= Check([adapter proxyForTarget:wrapper role:1]==nil,@"target cycle cannot be installed");
    return passed;
}

static NSMutableDictionary *Query(CSGroupTableProxy *proxy, CSGroupListAdapter *adapter, NSString *scenario) {
    SEL selector=@selector(tableView:heightForHeaderInSection:);
    NSMutableDictionary *result=[@{@"scenario":scenario, @"responds":@([proxy respondsToSelector:selector]),
        @"hasSignature":@([proxy methodSignatureForSelector:selector]!=nil), @"targetIsNil":@(proxy.target==nil)} mutableCopy];
    NSUInteger before=adapter.forwards;
    @try {
        double value=((double(*)(id,SEL,id,NSInteger))objc_msgSend)(proxy,selector,nil,0);
        result[@"value"]=@(value); result[@"threw"]=@NO;
    } @catch (NSException *exception) {
        result[@"threw"]=@YES; result[@"exception"]=exception.name; result[@"reason"]=exception.reason;
    }
    result[@"enteredAdapterForwarding"]=@(adapter.forwards!=before);
    return result;
}
int main(void) { @autoreleasepool {
    CSGroupListAdapter *adapter=[CSGroupListAdapter new]; adapter.isActive=YES;
    CSGroupTableProxy *proxy=[CSGroupTableProxy new]; proxy.adapter=adapter;
    NSMutableArray *results=[NSMutableArray array];
    @autoreleasepool {
        HeaderDelegate *target=[HeaderDelegate new]; proxy.target=target;
        [results addObject:Query(proxy,adapter,@"live_target")];
    }
    [results addObject:Query(proxy,adapter,@"weak_target_released_before_delayed_callback")];
    NSObject *replacement=[NSObject new]; proxy.target=replacement;
    [results addObject:Query(proxy,adapter,@"same_proxy_retargeted_without_header_method")];
    HeaderDelegate *restored=[HeaderDelegate new]; proxy.target=restored;
    [results addObject:Query(proxy,adapter,@"live_target_restored")];
    proxy.adapter=nil;
    [results addObject:Query(proxy,adapter,@"adapter_released_before_delayed_callback")];
    NSData *data=[NSJSONSerialization dataWithJSONObject:results options:NSJSONWritingPrettyPrinted error:NULL];
    puts([[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding].UTF8String);
    BOOL lifetime=!([results[0][@"threw"] boolValue] || [results[1][@"threw"] boolValue]) &&
        ![results[2][@"threw"] boolValue] && ![results[3][@"threw"] boolValue] &&
        [results[1][@"value"] doubleValue]==0 && [results[2][@"value"] doubleValue]==0 && ![results[4][@"threw"] boolValue] &&
        [results[4][@"value"] doubleValue]==0;
    BOOL nativeInstallation=TestNativeDelegateInstallation();
    BOOL cycles=TestProxyCycles();
    return !(lifetime && nativeInstallation && cycles);
} }
'''
with tempfile.TemporaryDirectory(prefix='wechat-proxy-lifetime-probe-') as directory:
    work = Path(directory)
    probe = work / 'probe.m'
    fixture = suffix.replace('INSTALL_PROXIES', install).replace('RETARGET_PROXY', retarget).replace('DELEGATE_INSTALL', delegate_install)
    fixture = fixture.replace('BASE_DELEGATE_HOOK', delegate_hook('UITableView', '[self assignNativeDelegate:'))
    fixture = fixture.replace('LOGICAL_DELEGATE_HOOK', delegate_hook('MMTableView', '[self assignLogicalDelegate:'))
    probe.write_text(prefix + proxy + fixture)
    command = ['xcrun', '--sdk', 'macosx', 'clang', '-fobjc-arc', '-fblocks', '-Wall', '-Wextra', '-Werror',
               '-framework', 'Foundation', '-I' + str(ROOT / 'Controllers'), str(probe),
               str(ROOT / 'Controllers/CSGroupInvocationMapper.m'), '-o', str(work / 'probe')]
    subprocess.run(command, check=True)
    completed = subprocess.run([str(work / 'probe')], capture_output=True, text=True)
    result = {'scope': 'macOS Foundation; production proxy, installation and delegate hooks; UIKit/host delegate doubles',
              'cases': json.loads(completed.stdout), 'stderr': completed.stderr.strip().splitlines()}
    print(json.dumps(result, indent=2, ensure_ascii=False))

raise SystemExit(completed.returncode)
