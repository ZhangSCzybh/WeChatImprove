#import "CSTimeMachineOriginal.h"
#import "CSTimeMachineSession.h"
#import "CSMessageNativeActionAdapter.h"
#import "CSMessageNavigation.h"
#import "CSChatNativeBridge.h"
#import <objc/message.h>

static NSString *const CSOriginalMissing = @"这条消息可能已删除，或当前设备没有保存原文。";
static NSString *const CSOriginalUnsupported = @"当前微信版本无法定位这条消息。";

static void CSOriginalAlert(UIViewController *page, NSString *message) {
    if (!page.viewIfLoaded.window || page.presentedViewController || page.navigationController.topViewController != page) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"无法定位原消息" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleCancel handler:nil]];
    [page presentViewController:alert animated:YES completion:nil];
}

// Re-read the exact message at tap time and again before a deferred scroll.
// A local number alone can be reused after deleting or restoring chat history.
static id CSOriginalMessage(id manager, NSDictionary *config, NSDictionary *item) {
    NSString *account = config[@"account"], *chat = config[@"conversation"], *sender = item[@"senderID"];
    uint64_t local = [item[@"localID"] unsignedLongLongValue], server = [item[@"serverID"] unsignedLongLongValue];
    NSDate *date = item[@"date"];
    if (!account.length || !chat.length || !sender.length || ![date isKindOfClass:NSDate.class] ||
        (!local && !server) || local > UINT_MAX) return nil;
    id wrap = nil;
    if (local && CSMessageNativeSupports(manager,@"GetMsg:LocalID:",@"@",@[@"@",@"I"]))
        wrap = CSMessageNativeInvoke(manager,@"GetMsg:LocalID:",@[chat,@(local)]);
    if (!wrap && server && CSMessageNativeSupports(manager,@"GetMsg:n64SvrID:",@"@",@[@"@",@"q"]))
        wrap = CSMessageNativeInvoke(manager,@"GetMsg:n64SvrID:",@[chat,@(server)]);
    NSNumber *type = item[@"messageType"] ?: @1;
    if (![@[@1,@3,@34,@43,@47] containsObject:type] || !wrap ||
        CSMessageNativeUnsigned(wrap,@"m_uiMessageType") != type.unsignedLongLongValue ||
        (local && CSMessageNativeUnsigned(wrap,@"m_uiMesLocalID") != local) ||
        (server && CSMessageNativeUnsigned(wrap,@"m_n64MesSvrID") != server) ||
        CSMessageNativeUnsigned(wrap,@"m_uiCreateTime") != date.timeIntervalSince1970) return nil;
    NSString *from = CSMessageActionNativeObject(wrap,@"m_nsFromUsr"), *to = CSMessageActionNativeObject(wrap,@"m_nsToUsr");
    NSString *route = CSMessageActionNativeObject(wrap,@"m_nsSpecifiedChatName");
    if ([route hasSuffix:@"@chatroom"] && ![route isEqual:chat]) return nil;
    if ([account isEqual:from] && [chat isEqual:to]) return [account isEqual:sender] ? wrap : nil;
    if (![chat isEqual:from] || ![account isEqual:to]) return nil;
    NSString *author = [chat hasSuffix:@"@chatroom"] ? CSMessageActionNativeObject(wrap,@"m_nsRealChatUsr") : from;
    return [sender isEqual:author] ? wrap : nil;
}

// The native history search takes the actual CMessageWrap and owns both loading
// the surrounding history and highlighting it. A successful call may enqueue its
// push on the next run loop, so never follow it with a second push or scroll.
static BOOL CSOriginalPushSearch(id logic, id contact, UINavigationController *navigation, id wrap) {
    NSString *toolbar = @"PushSearchLogicControllerWithToolBarByContact:navigationController:ForMessageWrap:ForKeywordList:highlighted:animated:";
    NSString *extra = [toolbar stringByAppendingString:@"extraInfo:"];
    NSString *scene = @"PushSearchLogicControllerByContact:navigationController:ForMessageWrap:animated:fromeScene:";
    NSString *search = [scene stringByAppendingString:@"highlighted:"];
    NSString *userData = [scene stringByAppendingString:@"userData:highlighted:"];
    NSString *simple = @"PushSearchLogicControllerWithToolBarByContact:navigationController:ForMessageWrap:ForKeywordList:animated:";
    if (CSMessageNativeSupports(logic,toolbar,@"v",@[@"@",@"@",@"@",@"@",@"B",@"B"]))
        CSMessageNativeInvoke(logic,toolbar,@[contact,navigation,wrap,@[],@YES,@YES]);
    else if (CSMessageNativeSupports(logic,extra,@"v",@[@"@",@"@",@"@",@"@",@"B",@"B",@"@"]))
        CSMessageNativeInvoke(logic,extra,@[contact,navigation,wrap,@[],@YES,@YES,NSNull.null]);
    else if (CSMessageNativeSupports(logic,search,@"v",@[@"@",@"@",@"@",@"B",@"Q",@"B"]))
        CSMessageNativeInvoke(logic,search,@[contact,navigation,wrap,@YES,@0,@YES]);
    else if (CSMessageNativeSupports(logic,userData,@"v",@[@"@",@"@",@"@",@"B",@"Q",@"@",@"B"]))
        CSMessageNativeInvoke(logic,userData,@[contact,navigation,wrap,@YES,@0,NSNull.null,@YES]);
    else if (CSMessageNativeSupports(logic,simple,@"v",@[@"@",@"@",@"@",@"@",@"B"]))
        CSMessageNativeInvoke(logic,simple,@[contact,navigation,wrap,@[],@YES]);
    else if (CSMessageNativeSupports(logic,scene,@"v",@[@"@",@"@",@"@",@"B",@"Q"]))
        CSMessageNativeInvoke(logic,scene,@[contact,navigation,wrap,@YES,@0]);
    else return NO;
    return YES;
}

static NSString *CSOriginalChatName(UIViewController *page) {
    NSString *name = CSMessageActionNativeObject(page,@"getCurrentChatName");
    if ([name isKindOfClass:NSString.class] && name.length) return name;
    if (![page isKindOfClass:NSClassFromString(@"BaseMsgContentViewController")]) return nil;
    for (NSString *getter in @[@"GetCContact",@"GetContact",@"getChatContact"]) {
        id contact = CSMessageActionNativeObject(page,getter);
        name = CSMessageActionNativeObject(contact,@"m_nsUsrName");
        if ([name isKindOfClass:NSString.class] && name.length) return name;
    }
    return nil;
}

static BOOL CSOriginalLocate(UIViewController *page, id manager, id wrap, NSString *chat) {
    UITableView *table = CSMessageNativeTable(page);
    NSString *name = @"scrollToMessage:highlight:marginTop:animated:";
    BOOL animatedAPI = CSMessageNativeSupports(page,name,@"v",@[@"@",@"B",@"d",@"B"]);
    long long server = (long long)CSMessageNativeUnsigned(wrap,@"m_n64MesSvrID");
    if (server > 0 && animatedAPI && table.window && [chat isEqual:CSMessageActionNativeObject(page,@"getCurrentChatName")] &&
        CSMessageNativeSupports(manager,@"GetMsg:n64SvrID:",@"@",@[@"@",@"q"]) &&
        CSMessageNativeSupports(wrap,@"m_n64MesSvrID",@"q",@[])) {
        // Reuse native history loading, settled layout and deferred highlighting.
        if (CSMessageNavigateToRevoke(page,manager,chat,server)) return YES;
    }
    // Older controllers can expose just one scroll method, or hide their table.
    double margin = CGRectGetHeight((table ?: page.viewIfLoaded).bounds) * .35;
    if (animatedAPI)
        ((void (*)(id,SEL,id,BOOL,double,BOOL))objc_msgSend)(page,NSSelectorFromString(name),wrap,YES,margin,NO);
    else if (CSMessageNativeSupports(page,@"scrollToMessage:highlight:marginTop:",@"v",@[@"@",@"B",@"d"]))
        ((void (*)(id,SEL,id,BOOL,double))objc_msgSend)(page,NSSelectorFromString(@"scrollToMessage:highlight:marginTop:"),wrap,YES,margin);
    else if (CSMessageNativeSupports(page,@"locateToMsg:",@"v",@[@"@"]))
        CSMessageNativeInvoke(page,@"locateToMsg:",@[wrap]);
    else return NO;
    return YES;
}

static void CSOriginalAwaitChat(UIViewController *source, CSTimeMachineSession *session, NSDictionary *item, NSUInteger attempts) {
    UINavigationController *navigation = source.navigationController;
    UIViewController *page = navigation.topViewController;
    if (!session.current || !page || UIApplication.sharedApplication.applicationState != UIApplicationStateActive ||
        ![navigation.viewControllers containsObject:source] || page.presentedViewController) return;
    @try {
        NSString *chat = session.config[@"conversation"];
        NSString *current = page != source ? CSOriginalChatName(page) : nil;
        if (current.length && ![current isEqual:chat]) return;
        BOOL visible = !navigation.transitionCoordinator && [current isEqual:chat] && page.viewIfLoaded.window;
        UITableView *table = visible ? CSMessageNativeTable(page) : nil;
        if (visible && (!table || table.window)) {
            id manager = [[CSMessageNativeEnvironment new] serviceNamed:@"CMessageMgr"];
            id wrap = CSOriginalMessage(manager,session.config,item);
            if (!session.current || page != navigation.topViewController) return;
            if (!wrap) CSOriginalAlert(page,CSOriginalMissing);
            else if (!CSOriginalLocate(page,manager,wrap,chat)) CSOriginalAlert(page,CSOriginalUnsupported);
            return;
        }
        if (!attempts) { CSOriginalAlert(page,@"聊天页面尚未加载完成，请稍后重试。"); return; }
        __weak UIViewController *weakSource = source;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,50*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            CSOriginalAwaitChat(weakSource,session,item,attempts-1);
        });
    } @catch (__unused NSException *e) { CSOriginalAlert(page,CSOriginalUnsupported); }
}

void CSTimeMachineOpenOriginal(UIViewController *source, CSTimeMachineSession *session, NSDictionary *item) {
    UINavigationController *navigation = source.navigationController;
    if (!NSThread.isMainThread || !session.current || !source.viewIfLoaded.window ||
        navigation.topViewController != source || source.presentedViewController || navigation.transitionCoordinator ||
        UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    @try {
        CSMessageNativeEnvironment *environment = [CSMessageNativeEnvironment new];
        id manager = [environment serviceNamed:@"CMessageMgr"];
        id wrap = CSOriginalMessage(manager,session.config,item);
        if (!wrap) { CSOriginalAlert(source,CSOriginalMissing); return; }
        NSString *chat = session.config[@"conversation"];
        id contacts = [environment serviceNamed:@"CContactMgr"];
        id contact = nil;
        for (NSString *lookup in @[@"getContactByNameFromCache:",@"getContactByNameFromDB:",@"getContactByName:"]) {
            if (!CSMessageNativeSupports(contacts,lookup,@"@",@[@"@"])) continue;
            contact = CSMessageNativeInvoke(contacts,lookup,@[chat]);
            if ([contact isKindOfClass:NSClassFromString(@"CContact")] && [chat isEqual:CSMessageActionNativeObject(contact,@"m_nsUsrName")]) break;
            contact = nil;
        }
        if (!contact) { CSOriginalAlert(source,@"找不到对应的好友或群聊。"); return; }
        id logic = [environment serviceNamed:@"MMMsgLogicManager"];
        if (!session.current || source != navigation.topViewController || navigation.transitionCoordinator ||
            !source.viewIfLoaded.window || source.presentedViewController || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
        if (CSOriginalPushSearch(logic,contact,navigation,wrap)) return;

        NSString *push = @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:";
        NSString *extended = [push stringByAppendingString:@"reuse:extraInfo:"];
        if (CSMessageNativeSupports(logic,push,@"v",@[@"@",@"@",@"B",@"@"]))
            CSMessageNativeInvoke(logic,push,@[contact,navigation,@YES,NSNull.null]);
        else if (CSMessageNativeSupports(logic,extended,@"v",@[@"@",@"@",@"B",@"@",@"B",@"@"]))
            CSMessageNativeInvoke(logic,extended,@[contact,navigation,@YES,NSNull.null,@NO,NSNull.null]);
        else {
            // Some versions only expose chat opening on the native main frame.
            // Its msgWrapToAdd: is for inserting a message, never pass the original.
            UIViewController *main = navigation.viewControllers.firstObject;
            NSString *open = @"newMessageByContact:msgWrapToAdd:";
            if (![main isKindOfClass:NSClassFromString(@"NewMainFrameViewController")] ||
                !CSMessageNativeSupports(main,open,@"v",@[@"@",@"@"])) {
                CSOriginalAlert(source,CSOriginalUnsupported);
                return;
            }
            CSMessageNativeInvoke(main,open,@[contact,NSNull.null]);
        }
        CSOriginalAwaitChat(source,session,item,80);
    } @catch (__unused NSException *e) { CSOriginalAlert(source,CSOriginalUnsupported); }
}

NSString *CSTimeMachineReadOriginalText(CSTimeMachineSession *session, NSDictionary *item) {
    if (!NSThread.isMainThread || !session.current || UIApplication.sharedApplication.applicationState!=UIApplicationStateActive) return nil;
    @try {
        id wrap = CSOriginalMessage([[CSMessageNativeEnvironment new] serviceNamed:@"CMessageMgr"],session.config,item);
        if (!wrap || !session.current) return nil;
        NSString *kind = @{@3:@"[图片]",@34:@"[语音]",@43:@"[视频]",@47:@"[表情]"}[item[@"messageType"] ?: @1];
        if (kind) return kind;
        NSString *text = CSMessageActionNativeObject(wrap,@"m_nsContent");
        if (![text isKindOfClass:NSString.class]) return nil;
        if ([session.config[@"conversation"] hasSuffix:@"@chatroom"] && ![item[@"senderID"] isEqual:session.config[@"account"]]) {
            NSString *prefix = [item[@"senderID"] stringByAppendingString:@":\n"];
            if ([text hasPrefix:prefix]) text = [text substringFromIndex:prefix.length];
        }
        return text.length ? text : nil;
    } @catch (__unused NSException *exception) { return nil; }
}
