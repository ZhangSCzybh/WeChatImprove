#import "../Controllers/CSBackupBootstrap.h"
#import <UIKit/UIKit.h>
#import "CSMessageActionMenuAdapter.h"
#import "CSBackupFileHelperMenu.h"
#import "CSCalendarMemoMenu.h"
#import "CSTimeJournal.h"
#import "CSClownMenuAdapter.h"
#import "CSMessageNativeActionAdapter.h"
#import "CSVideoParseCoordinator.h"
#import "CSVideoParseCore.h"
#import <objc/message.h>
#import <objc/runtime.h>

// Centralized policy and native actions; these are compatibility entry points only.

@interface CSVideoParseMenuInvocation : NSObject
@property(nonatomic, weak) id cell;
@property(nonatomic, strong) id wrap;
- (void)cs_parseSharedVideo:(id)sender;
@end

@implementation CSVideoParseMenuInvocation
- (void)cs_parseSharedVideo:(__unused id)sender {
    id cell=self.cell;
    if (CSMessageActionResolveSourceWrap(cell)!=self.wrap || !CSVideoParseCanOfferForMessage(self.wrap)) return;
    CSMessageNativeEnvironment *environment=[CSMessageNativeEnvironment new];
    UIViewController *chat=[environment controllerForCell:cell];
    if (chat) CSVideoParseOpenMessage(chat,self.wrap);
}
- (BOOL)canPerformAction:(SEL)action withSender:(__unused id)sender {
    return action==@selector(cs_parseSharedVideo:) && CSMessageActionResolveSourceWrap(self.cell)==self.wrap &&
        CSVideoParseCanOfferForMessage(self.wrap);
}
@end

static NSArray *CSAppendMessageMenuItem(NSArray *items, NSString *title, NSString *symbol,
                                       id target, SEL action, unsigned long long menuType) {
    NSMutableSet<NSNumber *> *usedTypes=[NSMutableSet set];
    for (id item in items) {
        if (CSMessageNativeSupports(item,@"action",@":",@[]) &&
            ((SEL (*)(id,SEL))objc_msgSend)(item,@selector(action))==action) return items;
        if (CSMessageNativeSupports(item,@"menuType",@"q",@[])) [usedTypes addObject:@(CSMessageNativeUnsigned(item,@"menuType"))];
    }
    while ([usedTypes containsObject:@(menuType)]) menuType++;

    id allocated=[NSClassFromString(@"MMMenuItem") alloc];
    if (!allocated) return items;
    UIImage *icon=[[[UIImage systemImageNamed:symbol] imageWithTintColor:UIColor.whiteColor]
        imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    id created=nil;
    @try {
        if (CSMessageNativeSupports(allocated,@"initWithTitle:icon:target:action:",@"@",@[@"@",@"@",@"@",@":"]))
            created=CSMessageNativeInvoke(allocated,@"initWithTitle:icon:target:action:",@[title,icon ?: NSNull.null,target,NSStringFromSelector(action)]);
        else if (CSMessageNativeSupports(allocated,@"initWithTitle:target:action:",@"@",@[@"@",@"@",@":"]))
            created=CSMessageNativeInvoke(allocated,@"initWithTitle:target:action:",@[title,target,NSStringFromSelector(action)]);
        if (!created || !CSMessageNativeSet(created,@"setMenuType:",@(menuType),YES)) return items;
        CSMessageNativeSet(created,@"setIconImage:",icon,NO);
        CSMessageNativeSet(created,@"setLinePosition:",@0,NO);
        if (CSMessageNativeSupports(created,@"setPrefersTemplateIcon:",@"v",@[@"B"]))
            CSMessageNativeSet(created,@"setPrefersTemplateIcon:",@YES,NO);
        objc_setAssociatedObject(created,action,target,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @catch (__unused NSException *exception) { return items; }
    return [items arrayByAddingObject:created];
}

static NSArray *CSVideoParseMenuItems(id cell, NSArray *items) {
    if (![items isKindOfClass:NSArray.class] || items.count==0 || !CSVideoParseMenuEnabled()) return items;
    id wrap=CSMessageActionResolveSourceWrap(cell);
    if (!wrap || !CSVideoParseCanOfferForMessage(wrap)) return items;
    id model=CSMessageActionNativeObject(cell,@"viewModel");
    for (NSString *restriction in @[@"isRecordDetail",@"isChatRoomMessageUnsafe"]) {
        @try {
            if (CSMessageNativeSupports(model,restriction,@"B",@[]) &&
                [CSMessageNativeInvoke(model,restriction,@[]) boolValue]) return items;
        } @catch (__unused NSException *exception) { return items; }
    }
    CSVideoParseMenuInvocation *target=[CSVideoParseMenuInvocation new];
    target.cell=cell;
    target.wrap=wrap;
    return CSAppendMessageMenuItem(items,@"解析链接",@"arrow.down.to.line",target,@selector(cs_parseSharedVideo:),0x43535010ULL);
}

static NSArray *CSCalendarMemoMenuItems(id cell, NSArray *items) {
    if (![items isKindOfClass:NSArray.class] || !items.count) return items;
    if ([cell isKindOfClass:NSClassFromString(@"TextMessageCellView")]) {
        CSCalendarMemoMenu *memo=[CSCalendarMemoMenu targetForCell:cell];
        if (memo) items=CSAppendMessageMenuItem(items,@"添加到备忘录",@"calendar.badge.plus",memo,@selector(cs_addToMemo:),0x43535012ULL);
    }
    CSTimeJournalMenu *target=[CSTimeJournalMenu targetForCell:cell];
    return target ? CSAppendMessageMenuItem(items,@"加入时光机",@"clock.arrow.circlepath",target,@selector(cs_addToTimeJournal:),0x43535013ULL) : items;
}

static NSArray *CSBackupRestoreMenuItems(id cell, NSArray *items) {
    if (![items isKindOfClass:NSArray.class] || !items.count || ![cell isKindOfClass:NSClassFromString(@"AppFileMessageCellView")]) return items;
    CSBackupFileHelperMenu *target=[CSBackupFileHelperMenu targetForCell:cell];
    if (!target) return items;
    return CSAppendMessageMenuItem(items,@"恢复备份",@"arrow.counterclockwise",target,@selector(cs_restoreBackup:),0x43535011ULL);
}

%hook CommonMessageCellView
- (id)operationMenuItems { return [CSMessageActionMenuAdapter itemsByAddingActionsForCell:self items:%orig]; }
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if ([CSMessageActionMenuAdapter isPluginSelector:action]) return [CSMessageActionMenuAdapter canPerformSelector:action cell:self];
    return %orig;
}
%new
- (void)cs_handleRepeatMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%new
- (void)cs_handleVoiceForwardMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%end

%hook TextMessageCellView
- (id)operationMenuItems {
    id items=[CSMessageActionMenuAdapter itemsByAddingActionsForCell:self items:%orig];
    return CSCalendarMemoMenuItems(self,CSVideoParseMenuItems(self,[CSClownMenuAdapter itemsByAddingActionsForCell:self items:items]));
}
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if ([CSClownMenuAdapter isPluginSelector:action]) return [CSClownMenuAdapter canPerformSelector:action cell:self];
    if ([CSMessageActionMenuAdapter isPluginSelector:action]) return [CSMessageActionMenuAdapter canPerformSelector:action cell:self];
    return %orig;
}
%new
- (void)cs_handleRepeatMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%new
- (void)cs_handleVoiceForwardMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%new
- (void)cs_clownEditText:(id)sender { [CSClownMenuAdapter performSelector:_cmd cell:self]; }
%end

%hook ImageMessageCellView
- (id)operationMenuItems { return CSCalendarMemoMenuItems(self,[CSClownMenuAdapter itemsByAddingActionsForCell:self items:[CSMessageActionMenuAdapter itemsByAddingActionsForCell:self items:%orig]]); }
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if ([CSClownMenuAdapter isPluginSelector:action]) return [CSClownMenuAdapter canPerformSelector:action cell:self];
    if ([CSMessageActionMenuAdapter isPluginSelector:action]) return [CSMessageActionMenuAdapter canPerformSelector:action cell:self];
    return %orig;
}
%new
- (void)cs_handleRepeatMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%new
- (void)cs_handleVoiceForwardMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%new
- (void)cs_handleAddStickerMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%new
- (void)cs_clownEditImage:(id)sender { [CSClownMenuAdapter performSelector:_cmd cell:self]; }
%end

%hook EmoticonMessageCellView
- (id)operationMenuItems { return CSCalendarMemoMenuItems(self,[CSMessageActionMenuAdapter itemsByAddingActionsForCell:self items:%orig]); }
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if ([CSMessageActionMenuAdapter isPluginSelector:action]) return [CSMessageActionMenuAdapter canPerformSelector:action cell:self];
    return %orig;
}
%new
- (void)cs_handleRepeatMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%new
- (void)cs_handleVoiceForwardMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%end

// Dice and rock-paper-scissors build their menu without calling the common builder.
%hook GameMessageCellView
- (id)operationMenuItems { return [CSMessageActionMenuAdapter itemsByAddingActionsForCell:self items:%orig]; }
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if ([CSMessageActionMenuAdapter isPluginSelector:action]) return [CSMessageActionMenuAdapter canPerformSelector:action cell:self];
    return %orig;
}
%new
- (void)cs_handleRepeatMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%new
- (void)cs_handleVoiceForwardMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%end

%hook VideoMessageCellView
- (id)operationMenuItems { return CSCalendarMemoMenuItems(self,[CSMessageActionMenuAdapter itemsByAddingActionsForCell:self items:%orig]); }
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if ([CSMessageActionMenuAdapter isPluginSelector:action]) return [CSMessageActionMenuAdapter canPerformSelector:action cell:self];
    return %orig;
}
%new
- (void)cs_handleRepeatMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%new
- (void)cs_handleVoiceForwardMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%end

%hook VoiceMessageCellView
- (id)operationMenuItems { return CSCalendarMemoMenuItems(self,[CSMessageActionMenuAdapter itemsByAddingActionsForCell:self items:%orig]); }
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if ([CSMessageActionMenuAdapter isPluginSelector:action]) return [CSMessageActionMenuAdapter canPerformSelector:action cell:self];
    return %orig;
}
%new
- (void)cs_handleRepeatMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%new
- (void)cs_handleVoiceForwardMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%end

%hook AppEmoticonMessageCellView
- (id)operationMenuItems { return CSCalendarMemoMenuItems(self,[CSMessageActionMenuAdapter itemsByAddingActionsForCell:self items:%orig]); }
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if ([CSMessageActionMenuAdapter isPluginSelector:action]) return [CSMessageActionMenuAdapter canPerformSelector:action cell:self];
    return %orig;
}
%new
- (void)cs_handleRepeatMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%new
- (void)cs_handleVoiceForwardMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%end

%hook AppFileMessageCellView
- (id)operationMenuItems { return CSBackupRestoreMenuItems(self,[CSMessageActionMenuAdapter itemsByAddingActionsForCell:self items:%orig]); }
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if ([CSMessageActionMenuAdapter isPluginSelector:action]) return [CSMessageActionMenuAdapter canPerformSelector:action cell:self];
    return %orig;
}
%new
- (void)cs_handleRepeatMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%new
- (void)cs_handleVoiceForwardMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%end

%hook ShareCardMessageCellView
- (id)operationMenuItems { return CSVideoParseMenuItems(self,[CSMessageActionMenuAdapter itemsByAddingActionsForCell:self items:%orig]); }
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if ([CSMessageActionMenuAdapter isPluginSelector:action]) return [CSMessageActionMenuAdapter canPerformSelector:action cell:self];
    return %orig;
}
%new
- (void)cs_handleRepeatMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%new
- (void)cs_handleVoiceForwardMenuItem:(id)sender { [CSMessageActionMenuAdapter performSelector:_cmd cell:self]; }
%end

// The device's alternate sticker menu path reaches uniq even when its builder is bypassed.
%hook BaseMessageCellView
- (id)uniqMenuItems:(id)items {
    id prepared=[CSMessageActionMenuAdapter itemsBeforeNativeDedupForCell:self items:items];
    return %orig(CSBackupRestoreMenuItems(self,CSCalendarMemoMenuItems(self,CSVideoParseMenuItems(self,prepared))));
}
%end

%ctor {
    CSBackupWhenReady(^{ %init; });
}
