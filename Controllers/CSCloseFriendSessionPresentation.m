#import "CSCloseFriendSessionPresentation.h"
#import "CSGroupProjection.h"
#import "CSCloseFriendBridge.h"
#import "CSSessionTableSurface.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>

@interface CSCloseFriendSessionCover : UIView
@property(nonatomic,strong) CSGroupRow *row;
@property(nonatomic,strong) UILabel *titleLabel;
@property(nonatomic,strong) UILabel *summaryLabel;
@property(nonatomic,weak) UILabel *nativeMessage;
@property(nonatomic,strong) UIView *nativePrefix;
@property(nonatomic,weak) UIView *quotingItem;
@property(nonatomic,copy) NSString *writtenMessage;
@property(nonatomic) CGRect messageBaseFrame;
@property(nonatomic,copy) NSArray *nativeRenderState;
@property(nonatomic,weak) UIView *fallbackCard;
@property(nonatomic,strong) NSMapTable<UIView *,NSNumber *> *hiddenStates;
@property(nonatomic,strong) id originalAccessibilityElements;
@property(nonatomic,copy) NSString *originalAccessibilityLabel;
@property(nonatomic) BOOL originalAccessibilityElement;
@end
@implementation CSCloseFriendSessionCover @end
static char CoverKey;
static UIView *CSFoldedViewIvar(id object, const char *name, UIView *container) {
    Ivar ivar=class_getInstanceVariable([object class],name);
    const char *type=ivar ? ivar_getTypeEncoding(ivar) : NULL;
    id value=type && type[0]=='@' ? object_getIvar(object,ivar) : nil;
    if (![value isKindOfClass:UIView.class] || value==container) return nil;
    for (UIView *view=value; view; view=view.superview) {
        if (view==container) return value;
        if ([view isKindOfClass:UITableViewCell.class] || [view isKindOfClass:UITableView.class]) break;
    }
    return nil;
}
static void CSFoldedRestoreHiddenViews(CSCloseFriendSessionCover *cover, UITableViewCell *cell) {
    for (UIView *child in cover.hiddenStates) {
        // Native layout can reparent a formerly concealed view into another row.
        UIView *owner=child.superview;
        while (owner && ![owner isKindOfClass:UITableViewCell.class] && ![owner isKindOfClass:UITableView.class]) owner=owner.superview;
        if ((!owner || owner==cell) && child.hidden) child.hidden=[[cover.hiddenStates objectForKey:child] boolValue];
    }
    [cover.hiddenStates removeAllObjects];
}
static void CSFoldedHideView(CSCloseFriendSessionCover *cover, UIView *child) {
    if (!child) return;
    if (![cover.hiddenStates objectForKey:child]) [cover.hiddenStates setObject:@(child.hidden) forKey:child];
    if (!child.hidden) child.hidden=YES;
}
static void CSFoldedKeepView(CSCloseFriendSessionCover *cover,UIView *view) {
    NSNumber *original=[cover.hiddenStates objectForKey:view];
    if (original) {
        if (view.hidden!=original.boolValue) view.hidden=original.boolValue;
        [cover.hiddenStates removeObjectForKey:view];
    }
}
static void CSFoldedConcealItem(CSCloseFriendSessionCover *cover, UIView *container, UIView *icon,UIView *title) {
    for (UIView *child in container.subviews) {
        if (child==cover) continue;
        if (child==icon || child==title || child==cover.nativeMessage || child==cover.nativePrefix) { CSFoldedKeepView(cover,child);continue; }
        if ([icon isDescendantOfView:child] || [title isDescendantOfView:child] || [cover.nativeMessage isDescendantOfView:child] || [cover.nativePrefix isDescendantOfView:child]) {
            CSFoldedKeepView(cover,child);CSFoldedConcealItem(cover,child,icon,title);
        }
        else CSFoldedHideView(cover,child);
    }
}
static BOOL CSFoldedValidFrame(CGRect frame) {
    return isfinite(frame.origin.x) && isfinite(frame.origin.y) && isfinite(frame.size.width) && isfinite(frame.size.height) && frame.size.width>0 && frame.size.height>0;
}
static void CSFoldedLayoutLabel(UILabel *label, UIView *nativeLabel, UIView *container, CGRect fallback, BOOL summary) {
    CGRect frame=nativeLabel ? [nativeLabel convertRect:nativeLabel.bounds toView:container] : CGRectZero;
    if (!CSFoldedValidFrame(frame)) frame=fallback;
    // Native aggregate labels can be sized to their old text or centered digest.
    // Only borrow their vertical metrics; concealed time/badges reserve no width.
    frame.origin.x=fallback.origin.x;frame.size.width=fallback.size.width;
    if (!CGRectEqualToRect(label.frame,frame)) label.frame=frame;
    UILabel *native=[nativeLabel isKindOfClass:UILabel.class] ? (UILabel *)nativeLabel : nil;
    label.font=native.font ?: [UIFont preferredFontForTextStyle:summary ? UIFontTextStyleSubheadline : UIFontTextStyleBody];
    label.textColor=native.textColor ?: (summary ? UIColor.secondaryLabelColor : UIColor.labelColor);
    label.numberOfLines=1;label.textAlignment=NSTextAlignmentLeft;
    label.lineBreakMode=summary ? NSLineBreakByTruncatingTail : NSLineBreakByClipping;
    label.adjustsFontSizeToFitWidth=NO;label.minimumScaleFactor=1;
}
// Keep the cover in front even when the card lives behind contentView or is removed.
// Card changes only repair an already installed fallback. They cannot bind a row or restore a reused cell.
static void CSFoldedLayoutFallback(UITableViewCell *cell) {
    CSCloseFriendSessionCover *cover=objc_getAssociatedObject(cell,&CoverKey);
    if (!cover || cover.superview!=cell) return;
    UIView *card=CSSessionTableCardSurface(cell);
    CGRect frame=card ? [card convertRect:card.bounds toView:cell] : CGRectZero;
    if (CSFoldedValidFrame(frame)) frame=CGRectIntersection(frame,cell.bounds);
    if (!CSFoldedValidFrame(frame)) card=nil;
    if (cover.fallbackCard!=card) {
        CSFoldedRestoreHiddenViews(cover,cell);
        cover.fallbackCard=card;
    }
    // Keep the card's paint and the path to it. Unknown children of the surface
    // can themselves contain private labels, as can siblings anywhere on that path.
    CSFoldedConcealItem(cover,cell,card,nil);
    if (card) CSFoldedConcealItem(cover,card,nil,nil);
    CGRect target=card ? frame : cell.bounds;
    if (!CGRectEqualToRect(cover.frame,target)) cover.frame=target;
    cover.backgroundColor=card ? UIColor.clearColor : UIColor.systemBackgroundColor;
    CGFloat middle=CGRectGetMidY(cover.bounds), width=MAX(1,cover.bounds.size.width-30);
    CSFoldedLayoutLabel(cover.titleLabel,nil,cover,CGRectMake(18,MAX(0,middle-24),width,22),NO);
    CSFoldedLayoutLabel(cover.summaryLabel,nil,cover,CGRectMake(18,middle+4,width,18),YES);
    if (cell.subviews.lastObject!=cover) [cell bringSubviewToFront:cover];
}
static UIView *CSFoldedNativePrefix(UIView *item) {
    for (UIView *child in item.subviews) if (child.tag==10001001) return child;
    return nil;
}
static id CSFoldedThemeValue(id object,NSString *name,NSArray *arguments) {
    @try {
    SEL selector=NSSelectorFromString(name);
    Method method=class_getInstanceMethod(object_getClass(object),selector);
    const char *types=method ? method_getTypeEncoding(method) : NULL;
    NSMethodSignature *sig=types ? [NSMethodSignature signatureWithObjCTypes:types] : nil;
    if (!sig || sig.numberOfArguments!=arguments.count+2 || sig.methodReturnType[0]!='@') return nil;
    for (NSUInteger i=0;i<arguments.count;i++) if (!strchr("@#",[sig getArgumentTypeAtIndex:i+2][0])) return nil;
    if (!arguments.count) return ((id(*)(id,SEL))objc_msgSend)(object,selector);
    if (arguments.count==1) return ((id(*)(id,SEL,id))objc_msgSend)(object,selector,arguments[0]);
    if (arguments.count==2) return ((id(*)(id,SEL,id,id))objc_msgSend)(object,selector,arguments[0],arguments[1]);
    return nil;
    } @catch (__unused NSException *exception) { return nil; }
}
static id CSFoldedFreezeThemeValue(id value,NSUInteger depth) {
    if (!value) return nil;
    if ([value isKindOfClass:NSString.class] || [value isKindOfClass:NSNumber.class]) return [value copy];
    if (depth>3 || ![value isKindOfClass:NSArray.class] || [value count]>32) return nil;
    NSMutableArray *copy=[NSMutableArray arrayWithCapacity:[value count]];
    for (id child in value) { id frozen=CSFoldedFreezeThemeValue(child,depth+1);if (!frozen) return nil;[copy addObject:frozen]; }
    return [copy copy];
}
static NSArray *CSFoldedNativeRenderState(UIView *item,UILabel *message,UILabel *prefix) {
    // quoteMessageLable: reads head-image metrics and, on 8.0.81, the name margin.
    // Copy their values: retaining a mutable theme collection cannot detect an
    // in-place change. Missing private theme APIs still retain the observed
    // native geometry, typography and traits. Otherwise every layout removes
    // and recreates the prefix, invalidating the same host layout again.
    id context=CSFoldedThemeValue(NSClassFromString(@"MMContext"),@"currentContext",@[]);
    Class themeClass=NSClassFromString(@"MMThemeManager");
    id manager=themeClass ? CSFoldedThemeValue(context,@"getService:",@[themeClass]) : nil;
    id margin=CSFoldedFreezeThemeValue(CSFoldedThemeValue(manager,@"getValueOfProperty:inRuleSet:",@[@"cell_headimg_left_margin",@"#mainframe_table"]),0);
    id size=CSFoldedFreezeThemeValue(CSFoldedThemeValue(manager,@"getValueOfProperty:inRuleSet:",@[@"cell_headimg_size",@"#mainframe_table"]),0);
    id nameMargin=CSFoldedFreezeThemeValue(CSFoldedThemeValue(manager,@"getValueOfProperty:inRuleSet:",@[@"cell_namelabel_left_margin",@"#mainframe_table"]),0);
    id null=NSNull.null;
    CGRect bounds=item.bounds,itemFrame=item.frame,messageFrame=message.frame,prefixFrame=prefix.frame;
    return @[[NSValue value:&bounds withObjCType:@encode(CGRect)],[NSValue value:&itemFrame withObjCType:@encode(CGRect)],
        [NSValue value:&messageFrame withObjCType:@encode(CGRect)],
        [NSValue value:&prefixFrame withObjCType:@encode(CGRect)],
        message.text ?: null,prefix.text ?: null,message.font ?: null,message.textColor ?: null,message.backgroundColor ?: null,
        message.highlightedTextColor ?: null,@(message.textAlignment),@(message.numberOfLines),@(message.lineBreakMode),
        @(message.adjustsFontSizeToFitWidth),@(message.minimumScaleFactor),
        prefix.font ?: null,prefix.textColor ?: null,prefix.backgroundColor ?: null,prefix.highlightedTextColor ?: null,
        @(prefix.textAlignment),@(prefix.numberOfLines),@(prefix.lineBreakMode),@(prefix.adjustsFontSizeToFitWidth),@(prefix.minimumScaleFactor),
        item.traitCollection ?: null,message.traitCollection ?: null,@(manager!=nil),margin ?: null,size ?: null,nameMargin ?: null];
}
static void CSFoldedReleaseNativeSummary(CSCloseFriendSessionCover *cover) {
    // Never restore a saved global digest. On ordinary reuse, preserve a fresh
    // native update; clear only our still-owned pair and geometry.
    UIView *prefix=cover.nativePrefix;
    if (cover.quotingItem) {
        // A synchronous reuse can arrive after native code inserts the prefix but before it returns it to us.
        UILabel *pending=(UILabel *)CSFoldedNativePrefix(cover.quotingItem);
        if ([pending isKindOfClass:UILabel.class] && [pending.text isEqual:cover.row.foldedEntryPrefix]) prefix=pending;
    }
    if ((prefix.superview || cover.quotingItem) && [cover.nativeMessage.text isEqual:cover.writtenMessage]) {
        cover.nativeMessage.text=nil;cover.nativeMessage.frame=cover.messageBaseFrame;
    }
    [prefix removeFromSuperview];
    cover.quotingItem=nil;cover.nativePrefix=nil;cover.nativeMessage=nil;cover.writtenMessage=nil;cover.nativeRenderState=nil;
}
static BOOL CSFoldedRenderNativeSummary(CSCloseFriendSessionCover *cover,UIView *item,UILabel *message,NSString *body,NSString *prefix) {
    SEL quote=NSSelectorFromString(@"quoteMessageLable:prefixText:"),remove=NSSelectorFromString(@"removeQuoteMessageLabel");
    NSMethodSignature *sig=[item methodSignatureForSelector:quote],*removeSig=[item methodSignatureForSelector:remove];
    if (!message || !body.length || !prefix.length || !sig || sig.numberOfArguments!=4 || strcmp(sig.methodReturnType,@encode(void)) ||
        [sig getArgumentTypeAtIndex:2][0]!='@' || [sig getArgumentTypeAtIndex:3][0]!='@' ||
        !removeSig || removeSig.numberOfArguments!=2 || strcmp(removeSig.methodReturnType,@encode(void))) return NO;
    CSGroupRow *request=cover.row;
    @try {
        UIView *previous=CSFoldedNativePrefix(item);
        if (message==cover.nativeMessage && previous==cover.nativePrefix && previous.superview==item &&
            [message isDescendantOfView:item] && [message.text isEqual:body] && [((UILabel *)previous).text isEqual:prefix] &&
            cover.nativeRenderState && [cover.nativeRenderState isEqual:CSFoldedNativeRenderState(item,message,(UILabel *)previous)]) {
            CSFoldedKeepView(cover,message);CSFoldedKeepView(cover,previous);
            message.hidden=NO;previous.hidden=NO;
            return YES;
        }
        CGRect base=message.frame;
        // A native or our prior quote has already moved the message to the
        // right. Its prefix carries the real unquoted origin. Never quote an
        // already-quoted origin and accumulate indentation on repeated layout.
        if (previous) base.origin.x=previous.frame.origin.x;
        if (message==cover.nativeMessage && previous==cover.nativePrefix) base.origin.x=cover.messageBaseFrame.origin.x;
        if (!isfinite(base.origin.x) || !isfinite(base.origin.y) || base.size.height<=0) return NO;
        if (cover.nativeMessage!=message) CSFoldedReleaseNativeSummary(cover);
        cover.quotingItem=item;
        cover.nativeMessage=message;cover.messageBaseFrame=base;cover.writtenMessage=body;
        ((void(*)(id,SEL))objc_msgSend)(item,remove);
        if (cover.row!=request) return NO;
        cover.nativePrefix=nil;
        message.frame=base;message.text=body;
        ((void(*)(id,SEL,id,id))objc_msgSend)(item,quote,message,prefix);
        if (cover.row!=request) return NO;
        UIView *created=CSFoldedNativePrefix(item);
        if (!created || ![created isKindOfClass:UILabel.class] || ![((UILabel *)created).text isEqual:prefix]) {
            message.text=nil;[created removeFromSuperview];return NO;
        }
        cover.nativePrefix=created;
        cover.nativeRenderState=CSFoldedNativeRenderState(item,message,(UILabel *)created);
        CSFoldedKeepView(cover,message);message.hidden=NO;created.hidden=NO;
        return YES;
    } @catch (__unused NSException *exception) {
        if (cover.row==request) { message.text=nil;CSFoldedReleaseNativeSummary(cover); }
        return NO;
    } @finally {
        if (cover.row==request) cover.quotingItem=nil;
    }
}
void CSCloseFriendUpdateSessionCover(UITableViewCell *cell, CSGroupRow *row) {
    CSCloseFriendSessionCover *view=objc_getAssociatedObject(cell,&CoverKey);
    if (!row && !view) return;
    CSCloseFriendSnapshot *policy=row ? CSCloseFriendCurrentSnapshot() : nil;
    BOOL privacyCover=row.privacyMasked && row.kind==CSGroupRowKindAggregate && [row.userName isEqual:@"chatroom_session_box"] && (policy.blocked ||
        (policy.enabled && !policy.revealed && [policy.options[@"hideSessions"] boolValue] && policy.protectedUserNames.count));
    BOOL cover=privacyCover || row.foldedEntryScoped;
    if (!cover) {
        if (!view) return;
        objc_setAssociatedObject(cell,&CoverKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CSSessionTableSetCardLayoutHandler(cell,nil);
        CSFoldedReleaseNativeSummary(view);
        view.row=nil;
        CSFoldedRestoreHiddenViews(view,cell);
        cell.isAccessibilityElement=view.originalAccessibilityElement;
        cell.accessibilityElements=view.originalAccessibilityElements;
        cell.accessibilityLabel=view.originalAccessibilityLabel;
        [view removeFromSuperview];
        return;
    }
    if (!view) {
        view=[[CSCloseFriendSessionCover alloc] initWithFrame:cell.bounds];
        view.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        view.userInteractionEnabled=NO;
        view.hiddenStates=[NSMapTable weakToStrongObjectsMapTable];
        view.originalAccessibilityElement=cell.isAccessibilityElement;
        view.originalAccessibilityElements=cell.accessibilityElements;
        view.originalAccessibilityLabel=cell.accessibilityLabel;
        view.titleLabel=[[UILabel alloc] initWithFrame:CGRectZero];[view addSubview:view.titleLabel];
        view.summaryLabel=[[UILabel alloc] initWithFrame:CGRectZero];[view addSubview:view.summaryLabel];
        view.isAccessibilityElement=YES;
        objc_setAssociatedObject(cell,&CoverKey,view,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (view.quotingItem) {
        if (view.row==row) return;
        CSFoldedReleaseNativeSummary(view);
    }
    view.row=row;
    // A policy transition may precede the next projection. Never retain a digest
    // across accounts/revisions or read it from the global aggregate cell.
    BOOL currentSummary=row.foldedEntryScoped && !policy.blocked && [policy.accountID isEqual:row.foldedEntryAccountID] &&
        policy.revision==row.foldedEntryPrivacyRevision && row.foldedEntryCount.unsignedIntegerValue>0 && row.foldedEntrySummaryUserName.length &&
        ![policy hidesUserName:row.foldedEntrySummaryUserName surface:CSCloseFriendSurfaceSession];
    NSString *title=@"折叠的聊天";
    view.titleLabel.text=title;view.accessibilityLabel=title;
    view.summaryLabel.text=@"折叠的聊天";

    // Borrow only verified foreground content. Ivars under a background or a nested row are not presentation anchors.
    UIView *item=CSFoldedViewIvar(cell,"m_itemView",cell);
    if (!item) item=CSFoldedViewIvar(cell,"_itemView",cell);
    if (item && ![item isDescendantOfView:cell.contentView]) item=nil;
    UIView *icon=CSFoldedViewIvar(item,"m_frameHeadView",item);
    UIView *name=CSFoldedViewIvar(item,"m_nameLabel",item);
    UIView *message=CSFoldedViewIvar(item,"m_messageLabel",item);
    BOOL nativeLayout=item && icon && name;
    NSNumber *nameWasHidden=name ? [view.hiddenStates objectForKey:name] : nil;
    BOOL nativeTitle=nativeLayout && [name isKindOfClass:UILabel.class] && [((UILabel *)name).text isEqual:title] &&
        !(nameWasHidden ? nameWasHidden.boolValue : name.hidden);
    view.titleLabel.hidden=nativeTitle;
    UIView *container=nativeLayout ? item : cell;
    if (view.superview!=container) {
        CSSessionTableSetCardLayoutHandler(cell,nil);
        CSFoldedRestoreHiddenViews(view,cell);
        view.fallbackCard=nil;
        [view removeFromSuperview]; [container addSubview:view];
        if (!nativeLayout) CSSessionTableSetCardLayoutHandler(cell, ^(UITableViewCell *updatedCell) {
            CSFoldedLayoutFallback(updatedCell);
        });
    }
    if (nativeLayout && !CGRectEqualToRect(view.frame,item.bounds)) view.frame=item.bounds;
    BOOL rendered=currentSummary && nativeLayout && [message isKindOfClass:UILabel.class] &&
        CSFoldedRenderNativeSummary(view,item,(UILabel *)message,row.foldedEntrySummary,row.foldedEntryPrefix);
    if (view.row!=row) return; // A synchronously rebound cell belongs to its newer presentation.
    CSCloseFriendSnapshot *afterRender=CSCloseFriendCurrentSnapshot();
    if (rendered && (afterRender.blocked || ![afterRender.accountID isEqual:row.foldedEntryAccountID] ||
        afterRender.revision!=row.foldedEntryPrivacyRevision || [afterRender hidesUserName:row.foldedEntrySummaryUserName surface:CSCloseFriendSurfaceSession])) {
        rendered=NO;
    }
    if (!rendered) CSFoldedReleaseNativeSummary(view);
    view.summaryLabel.hidden=rendered;
    if (nativeLayout) {
        CGRect nameFrame=[name convertRect:name.bounds toView:container];
        CGRect iconFrame=[icon convertRect:icon.bounds toView:container];
        CGFloat x=CSFoldedValidFrame(nameFrame) ? nameFrame.origin.x : CGRectGetMaxX(iconFrame)+12;
        view.backgroundColor=UIColor.clearColor;
        // The real native title is already correct. Preserve its text, font,
        // frame and ancestors; only the global message/time/badges are masked.
        CSFoldedConcealItem(view,item,icon,nativeTitle ? name : nil);
        CSFoldedHideView(view,CSFoldedViewIvar(item,"m_unreadCountView",item));
        CGFloat middle=CGRectGetMidY(view.bounds),width=MAX(1,view.bounds.size.width-x-12);
        if (!nativeTitle) CSFoldedLayoutLabel(view.titleLabel,name,container,CGRectMake(x,MAX(0,middle-24),width,22),NO);
        CSFoldedLayoutLabel(view.summaryLabel,message,container,CGRectMake(x,middle+4,width,18),YES);
        if (container.subviews.lastObject!=view) [container bringSubviewToFront:view];
    } else {
        CSFoldedLayoutFallback(cell);
    }
    cell.isAccessibilityElement=NO; cell.accessibilityLabel=nil; cell.accessibilityElements=@[view];
}

void CSCloseFriendRefreshSessionCover(UITableViewCell *cell) {
    CSCloseFriendSessionCover *cover=objc_getAssociatedObject(cell,&CoverKey);
    if (cover && !cover.quotingItem) CSCloseFriendUpdateSessionCover(cell,cover.row);
}
