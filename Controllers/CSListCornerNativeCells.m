#import "CSListCornerNativeCells.h"
#import "CSListCornerConfiguration.h"
#import "CSListCornerRenderer.h"
#import "CSSessionTableSurface.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

@protocol CSNativeListCardCell <NSObject>
- (void)configureRedesignCardWithHorizontalInset:(CGFloat)inset isFirstRow:(BOOL)first isLastRow:(BOOL)last showsSeparator:(BOOL)separator separatorLeadingInset:(CGFloat)leading backgroundColor:(UIColor *)color;
@property(nonatomic) UIEdgeInsets contentViewInsets, selectedBackgroundViewInsets;
@property(nonatomic) BOOL hasRedesignCardConfiguration, usesContentViewAccessoryLayout;
@property(nonatomic, readonly) NSUInteger redesignCardCorners;
@property(nonatomic, readonly) CGFloat redesignCardHorizontalInset, redesignSeparatorLeadingInset;
@property(nonatomic, readonly) BOOL redesignShowsSeparator;
@property(nonatomic, strong) UIView *redesignCardView, *redesignSeparatorView;
@property(nonatomic, readonly) UIView *redesignSelectedBackgroundView;
- (void)layoutContentViewPreservingSystemInsets;
- (void)layoutRedesignCardSubviews;
- (void)layoutRedesignSelectionBackground;
- (void)setCustomSeparatorLineEdges:(NSUInteger)edges topInset:(UIEdgeInsets)top bottomInset:(UIEdgeInsets)bottom separatorColor:(UIColor *)color;
@end
@protocol CSNativeListContactCell <NSObject>
- (UIView *)contactsItemView;
@end

#define CSNativeList_CONFIG @selector(configureRedesignCardWithHorizontalInset:isFirstRow:isLastRow:showsSeparator:separatorLeadingInset:backgroundColor:)
static char CSNativeListRowKey, CSNativeListCapabilityKey, CSNativeListSeparatorKey;

typedef UITableViewCell<CSNativeListCardCell> CSNativeListCell;

// Strongly retain only the original mask. UIKit owns the view and may replace it independently.
@interface CSNativeListSurfaceStyle : NSObject {
@public
    __weak UIView *view;
    CGRect originalFrame, appliedFrame;
    CGFloat originalRadius, appliedRadius;
    CACornerMask originalCorners, appliedCorners;
    BOOL originalClip;
    CALayer *originalMask;
    UIColor *originalColor, *appliedColor;
    BOOL placed;
}
@end
@implementation CSNativeListSurfaceStyle @end

@interface CSNativeListSeparatorRequest : NSObject {
@public
    NSUInteger edges;
    UIEdgeInsets top, bottom;
    UIColor *color;
}
@end
@implementation CSNativeListSeparatorRequest @end

// All references belong to this one delivery. Never retain its table, cell, or owner.
@interface CSNativeListRow : NSObject {
@public
    __weak UITableView *table;
    CSListCornerPage page;
    BOOL first, last, busy, configuringNative, configured, hasHostRequest, wroteInsets, suppressedHostSeparator;
    BOOL configuredWhileSuspended;
    CSListCornerNativeArguments applied, host;
    UIColor *hostColor, *appliedColor;
    __weak UIView *publishedCard;
    CGRect publishedFrame;
    Ivar itemIvar, contentIvar;
    __weak UIView *bannerContent;
    UIView *oldBackground, *oldSelection, *oldCard, *oldSeparator;
    __weak UIView *writtenBackground, *writtenSelection, *writtenCard, *writtenSeparator;
    __weak UIView *hiddenSeparator;
    BOOL nativeSeparatorHidden;
    UIEdgeInsets oldContentInsets, oldSelectionInsets, writtenContentInsets, writtenSelectionInsets;
    BOOL oldAccessoryLayout, wroteSeparator, wroteCellColor;
    UIEdgeInsets previousSeparator, appliedSeparator;
    UIColor *previousCellColor, *appliedCellColor;
    CSNativeListSurfaceStyle *surfaces[3];
    NSMapTable<UIView *,id> *nativeColors;
    __weak UIView *item, *itemParent;
    CGRect itemOriginal, itemApplied;
}
@end
@implementation CSNativeListRow @end

static BOOL CSNativeListMethodMatches(Class type, Protocol *protocol, SEL selector) {
    Method method = class_getInstanceMethod(type, selector);
    struct objc_method_description description = protocol_getMethodDescription(protocol, selector, YES, YES);
    return method && description.types && !strcmp(method_getTypeEncoding(method), description.types);
}
static BOOL CSNativeListCardClass(Class type) {
    if (!type) return NO;
    NSNumber *cached = objc_getAssociatedObject(type, &CSNativeListCapabilityKey);
    if (cached) return cached.boolValue;
    SEL required[] = { CSNativeList_CONFIG, @selector(redesignCardView), @selector(setRedesignCardView:),
        @selector(hasRedesignCardConfiguration), @selector(setHasRedesignCardConfiguration:),
        @selector(redesignCardCorners), @selector(redesignCardHorizontalInset),
        @selector(redesignSeparatorLeadingInset), @selector(redesignShowsSeparator),
        @selector(contentViewInsets), @selector(setContentViewInsets:),
        @selector(selectedBackgroundViewInsets), @selector(setSelectedBackgroundViewInsets:),
        @selector(layoutContentViewPreservingSystemInsets), @selector(layoutRedesignCardSubviews),
        @selector(layoutRedesignSelectionBackground) };
    for (NSUInteger index = 0; index < sizeof(required) / sizeof(required[0]); index++) {
        if (!CSNativeListMethodMatches(type, @protocol(CSNativeListCardCell), required[index])) {
            objc_setAssociatedObject(type, &CSNativeListCapabilityKey, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return NO;
        }
    }
    objc_setAssociatedObject(type, &CSNativeListCapabilityKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return YES;
}
BOOL CSListCornerNativeSupportsHost(void) {
    return CSNativeListCardClass(NSClassFromString(@"MMTableViewCell"));
}
BOOL CSListCornerNativeCanBindCell(UITableViewCell *cell) {
    Class native = NSClassFromString(@"MMTableViewCell");
    return native && [cell isKindOfClass:native] && CSNativeListCardClass(object_getClass(cell));
}
static CSNativeListRow *CSNativeListState(UITableViewCell *cell) { return objc_getAssociatedObject(cell,&CSNativeListRowKey); }
static char SuspendedTableKey;
void CSListCornerNativeSuspendTable(UITableView *table, BOOL suspended) {
    if (table) objc_setAssociatedObject(table, &SuspendedTableKey, suspended ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static BOOL CSNativeListRowSuspended(CSNativeListRow *state) {
    return objc_getAssociatedObject(state->table, &SuspendedTableKey) != nil;
}
NSUInteger CSListCornerNativeSeparatorEdges(UITableViewCell *cell, NSUInteger edges, UIEdgeInsets top, UIEdgeInsets bottom, UIColor *color) {
    if (!NSThread.isMainThread) return edges;
    CSNativeListRow *state = CSNativeListState(cell);
    CSNativeListSeparatorRequest *request = objc_getAssociatedObject(cell, &CSNativeListSeparatorKey);
    // Calls made by a card configuration we altered cannot replace the host request.
    if (!state || !state->busy) {
        if (!request && edges) {
            request = [CSNativeListSeparatorRequest new];
            objc_setAssociatedObject(cell, &CSNativeListSeparatorKey, request, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (request) { request->edges = edges; request->top = top; request->bottom = bottom; request->color = color; }
    }
    if (!state || !state->table || CSNativeListRowSuspended(state) || (!state->configured && !state->configuringNative) ||
        !CSListCornerConfiguration.sharedConfiguration.snapshot.enabled) return edges;
    if (request && request->edges) state->suppressedHostSeparator = YES;
    return 0;
}
static UIView *CSNativeListViewIvar(id object,Ivar ivar) {
    if (!ivar || ivar_getTypeEncoding(ivar)[0]!='@') return nil;
    id value=object_getIvar(object,ivar);
    return [value isKindOfClass:UIView.class] ? value : nil;
}
static UIColor *CSNativeListColor(CSNativeListRow *state, CSNativeListCell *cell, CSListCornerSnapshot *configuration) {
    UIUserInterfaceStyle style=state->table.traitCollection.userInterfaceStyle;
    if (style==UIUserInterfaceStyleUnspecified) style=cell.traitCollection.userInterfaceStyle;
    return [configuration backgroundForStyle:style];
}
static void CSNativeListConfigure(CSNativeListCell *cell, CSListCornerNativeArguments a, UIColor *color) {
    [cell configureRedesignCardWithHorizontalInset:a.inset isFirstRow:a.first isLastRow:a.last showsSeparator:a.separator separatorLeadingInset:a.leading backgroundColor:color];
}
static void CSNativeListRememberPaint(CSNativeListRow *state, UIView *view) {
    if (!view || [state->nativeColors objectForKey:view]) return;
    [state->nativeColors setObject:view.backgroundColor ?: NSNull.null forKey:view];
}
static void CSNativeListClearPaint(CSNativeListRow *state, UIView *view) {
    UIColor *color=view.backgroundColor;
    if (!color || [color isEqual:UIColor.clearColor]) return;
    [state->nativeColors setObject:color forKey:view];
    view.backgroundColor=UIColor.clearColor;
}
static void CSNativeListRememberNativeRequest(CSNativeListCell *cell,CSNativeListRow *state) {
    if (!cell.hasRedesignCardConfiguration) return;
    state->host=(CSListCornerNativeArguments){cell.redesignCardHorizontalInset,cell.redesignSeparatorLeadingInset,
        (cell.redesignCardCorners & UIRectCornerTopLeft)!=0,(cell.redesignCardCorners & UIRectCornerBottomLeft)!=0,cell.redesignShowsSeparator};
    state->hostColor=cell.redesignCardView.backgroundColor;
    state->hasHostRequest=YES;
}
static void CSNativeListRememberNativeSurface(CSNativeListRow *state, NSUInteger slot, UIView *view, CSNativeListCell *cell) {
    if (!view || view == cell || view == cell.contentView || ![view isDescendantOfView:cell]) return;
    CSNativeListSurfaceStyle *style = state->surfaces[slot] = [CSNativeListSurfaceStyle new];
    style->view = view;
    style->originalFrame = view.frame;
    style->originalRadius = view.layer.cornerRadius;
    style->originalCorners = view.layer.maskedCorners;
    style->originalClip = view.layer.masksToBounds;
    style->originalMask = view.layer.mask;
    style->originalColor = view.backgroundColor;
}
static UIEdgeInsets CSNativeListMargins(CSNativeListCell *cell, CSListCornerSnapshot *configuration) {
    CGFloat left = configuration.leftMargin, right = configuration.rightMargin;
    CGFloat width = cell.bounds.size.width;
    CGFloat total = left + right;
    if (width > 0 && total >= width) {
        CGFloat scale = MAX(0, width - 1) / total;
        left *= scale;
        right *= scale;
    }
    return UIEdgeInsetsMake(0, left, 0, right);
}
static CSListCornerNativeArguments CSNativeListDesired(CSNativeListCell *cell, CSNativeListRow *state, CSListCornerSnapshot *configuration) {
    UIEdgeInsets margins = CSNativeListMargins(cell, configuration);
    return (CSListCornerNativeArguments){(margins.left + margins.right) / 2, 0, state->first, state->last, NO};
}
static void CSNativeListSetInsets(CSNativeListCell *cell,CSNativeListRow *state,CSListCornerSnapshot *configuration,BOOL layout, BOOL rememberHost) {
    if (!CSListCornerValidRect(cell.bounds)) return;
    UIEdgeInsets margins = CSNativeListMargins(cell, configuration);
    CGFloat left = margins.left, right = margins.right;
    UIEdgeInsets content=cell.contentViewInsets;
    if (rememberHost && (!state->wroteInsets || !UIEdgeInsetsEqualToEdgeInsets(content, state->writtenContentInsets))) state->oldContentInsets = content;
    BOOL changed=content.left!=left || content.right!=right;
    content.left=left; content.right=right;
    state->writtenContentInsets=content;
    if (changed) cell.contentViewInsets=content;

    UIEdgeInsets selection=cell.selectedBackgroundViewInsets;
    if (rememberHost && (!state->wroteInsets || !UIEdgeInsetsEqualToEdgeInsets(selection, state->writtenSelectionInsets))) state->oldSelectionInsets = selection;
    BOOL selectionChanged=selection.left!=left || selection.right!=right;
    selection.left=left; selection.right=right;
    state->writtenSelectionInsets=selection;
    if (selectionChanged) cell.selectedBackgroundViewInsets=selection;
    state->wroteInsets = YES;
    if (changed && layout) [cell layoutContentViewPreservingSystemInsets];
}
void CSListCornerNativeBindCell(UITableViewCell *raw,UITableView *table,CSListCornerPage page,BOOL first,BOOL last) {
    if (!NSThread.isMainThread || !CSListCornerNativeCanBindCell(raw)) return;
    if (objc_getAssociatedObject(table, &SuspendedTableKey)) return;
    CSNativeListCell *cell=(CSNativeListCell *)raw;
    CSNativeListRow *state=CSNativeListState(cell);
    CSListCornerSnapshot *configuration=CSListCornerConfiguration.sharedConfiguration.snapshot;
    if (!table || !configuration.enabled) { if (state) CSListCornerNativeResetCell(cell); return; }
    if (state && (state->table!=table || state->page!=page)) { CSListCornerNativeResetCell(cell); state=nil; }
    if (!state) {
        state=[CSNativeListRow new]; state->page=page; state->table=table;
        state->nativeColors=[NSMapTable weakToStrongObjectsMapTable];
        state->contentIvar=class_getInstanceVariable([cell class],"m_subContentView");
        if (page==CSListCornerPageSession) state->itemIvar=class_getInstanceVariable([cell class],"m_itemView");
        state->oldBackground=cell.backgroundView; state->oldSelection=cell.selectedBackgroundView;
        CSNativeListRememberPaint(state,cell); CSNativeListRememberPaint(state,cell.contentView); CSNativeListRememberPaint(state,cell.backgroundView);
        state->oldCard=cell.redesignCardView;
        if ([cell respondsToSelector:@selector(redesignSeparatorView)]) state->oldSeparator=cell.redesignSeparatorView;
        if ([cell respondsToSelector:@selector(usesContentViewAccessoryLayout)]) state->oldAccessoryLayout=cell.usesContentViewAccessoryLayout;
        CSNativeListRememberNativeRequest(cell,state);
        CSNativeListRememberNativeSurface(state, 0, state->oldCard, cell);
        CSNativeListRememberNativeSurface(state, 1, state->oldSelection, cell);
        UIView *selection = [cell respondsToSelector:@selector(redesignSelectedBackgroundView)] ? cell.redesignSelectedBackgroundView : nil;
        if (selection != state->oldSelection) CSNativeListRememberNativeSurface(state, 2, selection, cell);
        state->hiddenSeparator = state->oldSeparator;
        state->nativeSeparatorHidden = state->oldSeparator.hidden;
        objc_setAssociatedObject(cell,&CSNativeListRowKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    state->first=first; state->last=last;
    if (!state->busy) {
        state->busy=YES;
        @try { CSNativeListSetInsets(cell,state,configuration,NO,YES); }
        @finally { state->busy=NO; }
    }
}
UIView *CSListCornerNativeCardSurface(UITableViewCell *cell) {
    CSNativeListRow *state=CSNativeListState(cell);
    UIView *card = state && state->configured ? state->writtenCard : nil;
    return [card isDescendantOfView:cell] ? card : nil;
}

static void CSNativeListShape(UIView *view,CGFloat radius,CACornerMask corners) {
    if (!view) return;
    CALayer *layer=view.layer;
    // Preserve the host's smooth-corner bookkeeping. Only replace the active layer mask.
    if (layer.mask) layer.mask = nil;
    if (layer.cornerRadius!=radius) layer.cornerRadius=radius;
    if (layer.maskedCorners!=corners) layer.maskedCorners=corners;
    if (layer.masksToBounds!=(radius>0)) layer.masksToBounds=radius>0;
}
static void CSNativeListRestoreStyle(CSNativeListSurfaceStyle *style) {
    UIView *view=style ? style->view : nil;
    if (!view || !style->placed) return;
    CALayer *layer=view.layer;
    if (CGRectEqualToRect(view.frame,style->appliedFrame) && !CGRectEqualToRect(view.frame,style->originalFrame)) view.frame=style->originalFrame;
    if (layer.cornerRadius==style->appliedRadius) layer.cornerRadius=style->originalRadius;
    if (layer.maskedCorners==style->appliedCorners) layer.maskedCorners=style->originalCorners;
    if (layer.masksToBounds==(style->appliedRadius>0)) layer.masksToBounds=style->originalClip;
    if (!layer.mask && style->originalMask) layer.mask=style->originalMask;
    if (style->appliedColor && [view.backgroundColor isEqual:style->appliedColor]) view.backgroundColor = style->originalColor;
}
static void CSNativeListPlace(CSNativeListRow *state,NSUInteger slot,UIView *surface,CSNativeListCell *cell,CGRect rect,CGFloat radius,CACornerMask corners,UIColor *color) {
    CSNativeListSurfaceStyle *style=state->surfaces[slot];
    if (!style || surface!=style->view) {
        CSNativeListRestoreStyle(style);
        state->surfaces[slot]=nil;
        CSNativeListRememberNativeSurface(state, slot, surface, cell);
        style = state->surfaces[slot];
    }
    if (!style || ![surface isDescendantOfView:cell]) return;
    CGRect target=[cell convertRect:rect toView:surface.superview];
    CALayer *layer = surface.layer;
    BOOL frameChanged = !CGRectEqualToRect(surface.frame, target);
    BOOL shapeChanged = layer.mask || layer.cornerRadius != radius || layer.maskedCorners != corners || layer.masksToBounds != (radius > 0);
    BOOL paintChanged = color && ![surface.backgroundColor isEqual:color];
    if (frameChanged || shapeChanged || paintChanged) {
        [UIView performWithoutAnimation:^{
            if (frameChanged) surface.frame = target;
            if (frameChanged || shapeChanged) CSNativeListShape(surface, radius, corners);
            if (paintChanged) surface.backgroundColor = color;
        }];
    }
    style->placed = YES;
    style->appliedFrame=target; style->appliedRadius=radius; style->appliedCorners=corners; style->appliedColor = color;
}
static void CSNativeListSelection(CSNativeListCell *cell,CSNativeListRow *state,CGRect rect,CGFloat radius,CACornerMask corners) {
    UIView *selected=cell.selectedBackgroundView;
    CSNativeListPlace(state,1,selected,cell,rect,radius,corners,nil);
    UIView *other=[cell respondsToSelector:@selector(redesignSelectedBackgroundView)] ? cell.redesignSelectedBackgroundView : nil;
    CSNativeListPlace(state,2,other==selected ? nil : other,cell,rect,radius,corners,nil);
}
static CGRect CSNativeListRect(CSNativeListCell *cell,CSListCornerSnapshot *config) {
    CGRect rect = cell.bounds;
    UIEdgeInsets margins = CSNativeListMargins(cell, config);
    rect.origin.x += margins.left;
    rect.size.width -= margins.left + margins.right;
    return rect;
}
static CACornerMask CSNativeListCorners(CSNativeListRow *state) {
    return (state->first ? kCALayerMinXMinYCorner|kCALayerMaxXMinYCorner : 0) |
           (state->last ? kCALayerMinXMaxYCorner|kCALayerMaxXMaxYCorner : 0);
}
static void CSNativeListHideTableSeparator(CSNativeListCell *cell, CSNativeListRow *state) {
    UIEdgeInsets separator=cell.separatorInset;
    if (!state->wroteSeparator || !UIEdgeInsetsEqualToEdgeInsets(separator,state->appliedSeparator)) state->previousSeparator=separator;
    state->appliedSeparator=UIEdgeInsetsMake(0,cell.bounds.size.width,0,0); state->wroteSeparator=YES;
    if (!UIEdgeInsetsEqualToEdgeInsets(separator,state->appliedSeparator)) cell.separatorInset=state->appliedSeparator;
}

static void CSNativeListSessionPaint(CSNativeListCell *cell, CSNativeListRow *state) {
    // NewMainFrameCell's setBackgroundColor: rejects transparent paint. The table canvas
    // is the only visible backing outside the card, including pinned and fake rows.
    UIColor *canvas=CSListCornerCanvasColorForStyle(state->table.traitCollection.userInterfaceStyle);
    UIColor *current=cell.backgroundColor;
    if (!state->wroteCellColor || ![current isEqual:state->appliedCellColor]) state->previousCellColor=current;
    state->appliedCellColor=canvas; state->wroteCellColor=YES;
    if (![current isEqual:canvas]) cell.backgroundColor=canvas;
}

static void CSNativeListPaintBacking(CSNativeListCell *cell, CSNativeListRow *state, UIView *card) {
    if (state->page==CSListCornerPageSession) CSNativeListSessionPaint(cell,state);
    else CSNativeListClearPaint(state,cell);
    CSNativeListClearPaint(state,cell.contentView);
    if (cell.backgroundView != card) CSNativeListClearPaint(state,cell.backgroundView);
    CSNativeListClearPaint(state,CSNativeListViewIvar(cell,state->contentIvar));
}

void CSListCornerNativeRepairCellPaint(UITableViewCell *raw) {
    if (!NSThread.isMainThread) return;
    CSNativeListRow *state = CSNativeListState(raw);
    if (!state || !state->configured || state->busy || !state->table || CSNativeListRowSuspended(state) ||
        !CSListCornerConfiguration.sharedConfiguration.snapshot.enabled) return;
    CSNativeListCell *cell = (CSNativeListCell *)raw;
    UIView *card = cell.redesignCardView;
    if (!card || card != state->writtenCard || ![card isDescendantOfView:cell]) return;
    state->busy = YES;
    @try {
        UIColor *color = state->appliedColor;
        if (color && ![card.backgroundColor isEqual:color]) {
            [UIView performWithoutAnimation:^{ card.backgroundColor = color; }];
        }
        CSNativeListPaintBacking(cell,state,card);
    } @finally { state->busy = NO; }
}

static UIView *CSNativeListItem(CSNativeListCell *cell,CSNativeListRow *state) {
    if (state->page==CSListCornerPageSession) {
        UIView *item=CSNativeListViewIvar(cell,state->itemIvar);
        if (item) return item;
        // Banner buttons are direct children. Only inspect on delivery/replacement.
        if (state->bannerContent!=cell.contentView || (state->item && state->item.superview!=cell.contentView)) {
            state->bannerContent=cell.contentView;
            Class banner=NSClassFromString(@"MFBannerBtn"),web=NSClassFromString(@"MFWebMMBtn");
            for (UIView *view in cell.contentView.subviews) if ((banner && [view isKindOfClass:banner]) || (web && [view isKindOfClass:web])) return view;
        }
        return state->item.superview==cell.contentView ? state->item : nil;
    }
    if (state->page==CSListCornerPageContacts && [cell respondsToSelector:@selector(contactsItemView)]) return [(id<CSNativeListContactCell>)cell contactsItemView];
    return nil;
}
static void CSNativeListRestoreItem(CSNativeListRow *state) {
    UIView *item=state->item;
    if (item && item.superview==state->itemParent && CGRectEqualToRect(item.frame,state->itemApplied)) item.frame=state->itemOriginal;
    state->item=nil; state->itemParent=nil;
}
static void CSNativeListAlignItem(CSNativeListCell *cell,CSNativeListRow *state,CGRect rect,CGFloat left) {
    BOOL contacts = state->page == CSListCornerPageContacts;
    // Preserve the last layout while UIKit moves the row's content for editing.
    if (contacts && (cell.isEditing || cell.showingDeleteConfirmation)) return;
    UIView *item=CSNativeListItem(cell,state);
    if (item!=state->item || item.superview!=state->itemParent) CSNativeListRestoreItem(state);
    UIView *content = cell.contentView;
    if (!item.superview || ![item isDescendantOfView:content]) return;
    CGRect frame=item.frame;
    if (item!=state->item || !CGRectEqualToRect(frame,state->itemApplied)) state->itemOriginal=frame;
    state->item=item; state->itemParent=item.superview;
    CGRect bounds = content.bounds;
    CGRect local = CGRectMake(CGRectGetMinX(bounds), CGRectGetMinY(bounds), rect.size.width, rect.size.height);
    if (contacts) {
        // ContactsItemView lays out the avatar and name relative to its own leading edge.
        // Use the card's actual leading edge even when native content widths differ.
        local.origin.x = CGRectGetMinX([cell convertRect:rect toView:content]);
    } else if (bounds.size.width > rect.size.width + 0.5) {
        // Anchor session items inside the content view so they move with a swipe.
        local.origin.x += left;
    }
    CGRect target=[content convertRect:local toView:item.superview];
    if (CSListCornerValidRect(target) && !CGRectEqualToRect(frame,target)) item.frame=target;
    state->itemApplied=item.frame;
    CSNativeListClearPaint(state,item);
}
static void CSNativeListRestoreSeparatorView(CSNativeListRow *state) {
    UIView *separator = state->hiddenSeparator;
    if (separator.hidden) separator.hidden = state->nativeSeparatorHidden;
}
static void CSNativeListApply(CSNativeListCell *cell,CSNativeListRow *state,CSListCornerSnapshot *configuration, BOOL rememberHostInsets) {
    CGRect rect=CSNativeListRect(cell,configuration);
    if (!CSListCornerValidRect(rect)) return;
    UIColor *color=CSNativeListColor(state,cell,configuration);
    CACornerMask corners=CSNativeListCorners(state);
    CGFloat radius=corners ? MIN(configuration.radius,MIN(rect.size.width,rect.size.height)/2) : 0;
    UIView *card = cell.redesignCardView;
    if (![card isDescendantOfView:cell] || card == cell || card == cell.contentView) {
        CSListCornerNativeResetCell(cell);
        return;
    }
    CSNativeListSetInsets(cell,state,configuration,YES,rememberHostInsets);
    state->writtenCard = card;
    if ([cell respondsToSelector:@selector(redesignSeparatorView)]) {
        UIView *separator = state->writtenSeparator = cell.redesignSeparatorView;
        if (separator != state->hiddenSeparator) {
            CSNativeListRestoreSeparatorView(state);
            state->hiddenSeparator = separator;
            state->nativeSeparatorHidden = separator.hidden;
        }
        if (separator && !separator.hidden) separator.hidden = YES;
    }

    CSNativeListSeparatorRequest *separator = objc_getAssociatedObject(cell, &CSNativeListSeparatorKey);
    if (!state->suppressedHostSeparator && separator && separator->edges &&
        CSNativeListMethodMatches(object_getClass(cell), @protocol(CSNativeListCardCell), @selector(setCustomSeparatorLineEdges:topInset:bottomInset:separatorColor:))) {
        state->suppressedHostSeparator = YES;
        [cell setCustomSeparatorLineEdges:0 topInset:separator->top bottomInset:separator->bottom separatorColor:separator->color];
    }
    CSNativeListHideTableSeparator(cell, state);
    CSNativeListPaintBacking(cell,state,card);
    CSNativeListPlace(state,0,card,cell,rect,radius,corners,color);
    CSNativeListSelection(cell,state,rect,radius,corners);
    CSNativeListAlignItem(cell,state,rect,CSNativeListMargins(cell, configuration).left);
    if (state->page==CSListCornerPageSession && card && (card!=state->publishedCard || !CGRectEqualToRect(rect,state->publishedFrame))) {
        state->publishedCard=card; state->publishedFrame=rect;
        CSSessionTableRegisterCardSurface(cell,card);
    }
}

BOOL CSListCornerNativeBeginNative(UITableViewCell *raw,CSListCornerNativeArguments *arguments,UIColor *__autoreleasing *color) {
    CSNativeListRow *state=CSNativeListState(raw);
    if (!state || state->busy) return NO;
    if (CSNativeListRowSuspended(state)) {
        state->host = *arguments;
        state->hostColor = *color;
        state->hasHostRequest = YES;
        state->configuredWhileSuspended = YES;
        return NO;
    }
    CSListCornerSnapshot *configuration=CSListCornerConfiguration.sharedConfiguration.snapshot;
    if (!configuration.enabled) { CSListCornerNativeResetCell(raw); return NO; }
    state->host=*arguments; state->hostColor=*color; state->hasHostRequest=YES;
    if (!CSListCornerValidRect(raw.bounds)) return NO;
    state->busy=YES; state->configuringNative=YES;
    state->configuredWhileSuspended = NO;
    state->applied=*arguments=CSNativeListDesired((CSNativeListCell *)raw,state,configuration);
    *color=state->appliedColor=CSNativeListColor(state,(CSNativeListCell *)raw,configuration);
    return YES;
}
void CSListCornerNativeEndNative(UITableViewCell *raw) {
    CSNativeListRow *state=CSNativeListState(raw);
    if (!state) return;
    state->configuringNative=NO;
    state->configured=YES;
    @try { CSNativeListApply((CSNativeListCell *)raw,state,CSListCornerConfiguration.sharedConfiguration.snapshot,NO); }
    @finally { state->busy=NO; }
}
void CSListCornerNativeFinishCell(UITableViewCell *raw) {
    CSNativeListRow *state=CSNativeListState(raw);
    if (!state || state->busy || CSNativeListRowSuspended(state)) return;
    CSNativeListCell *cell=(CSNativeListCell *)raw;
    CSListCornerSnapshot *configuration=CSListCornerConfiguration.sharedConfiguration.snapshot;
    if (!configuration.enabled || !state->table) { CSListCornerNativeResetCell(raw); return; }
    if (!CSListCornerValidRect(cell.bounds)) return;
    CSListCornerNativeArguments desired=CSNativeListDesired(cell,state,configuration);
    UIColor *color=CSNativeListColor(state,cell,configuration);
    state->busy=YES;
    @try {
        BOOL configure = !state->configured || state->configuredWhileSuspended || state->applied.first!=desired.first || state->applied.last!=desired.last ||
                         state->applied.inset!=desired.inset || ![state->appliedColor isEqual:color] || !cell.redesignCardView;
        if (configure) {
            UIView *before=cell.backgroundView, *selectionBefore=cell.selectedBackgroundView;
            state->configuringNative=YES;
            @try { CSNativeListConfigure(cell,desired,color); }
            @finally { state->configuringNative=NO; }
            state->configuredWhileSuspended = NO;
            if (cell.backgroundView!=before) { state->oldBackground=before; state->writtenBackground=cell.backgroundView; }
            if (cell.selectedBackgroundView!=selectionBefore) { state->oldSelection=selectionBefore; state->writtenSelection=cell.selectedBackgroundView; }
        }
        state->configured=YES; state->applied=desired; state->appliedColor=color;
        CSNativeListApply(cell,state,configuration,!configure);
    } @finally { state->busy=NO; }
}
void CSListCornerNativeRepairCell(UITableViewCell *raw) {
    CSNativeListRow *state=CSNativeListState(raw);
    if (!state || !state->configured || state->busy) return;
    CSListCornerNativeFinishCell(raw);
}
void CSListCornerNativeRepairCardLayout(UITableViewCell *raw) {
    CSNativeListRow *state = CSNativeListState(raw);
    if (!state || !state->configured || state->busy || CSNativeListRowSuspended(state)) return;
    CSListCornerSnapshot *config = CSListCornerConfiguration.sharedConfiguration.snapshot;
    if (!config.enabled) return;
    CSNativeListCell *cell = (CSNativeListCell *)raw;
    UIView *card = cell.redesignCardView;
    if (card != state->writtenCard) return;
    CGRect rect = CSNativeListRect(cell, config);
    if (!CSListCornerValidRect(rect)) return;
    CACornerMask corners = CSNativeListCorners(state);
    CGFloat radius = corners ? MIN(config.radius, MIN(rect.size.width, rect.size.height) / 2) : 0;
    state->busy = YES;
    @try {
        CSNativeListPlace(state, 0, card, cell, rect, radius, corners, state->appliedColor);
        if (state->hiddenSeparator && !state->hiddenSeparator.hidden) state->hiddenSeparator.hidden = YES;
    } @finally { state->busy = NO; }
}
void CSListCornerNativeRepairSelection(UITableViewCell *raw) {
    CSNativeListRow *state=CSNativeListState(raw);
    if (!state || !state->configured || state->busy || CSNativeListRowSuspended(state)) return;
    CSListCornerSnapshot *config=CSListCornerConfiguration.sharedConfiguration.snapshot;
    if (!config.enabled || !state->table) { CSListCornerNativeResetCell(raw); return; }
    CSNativeListCell *cell=(CSNativeListCell *)raw; CGRect rect=CSNativeListRect(cell,config);
    if (!CSListCornerValidRect(rect)) return;
    CACornerMask corners=CSNativeListCorners(state); state->busy=YES;
    @try { CSNativeListSelection(cell,state,rect,corners ? MIN(config.radius,MIN(rect.size.width,rect.size.height)/2) : 0,corners); }
    @finally { state->busy=NO; }
}
void CSListCornerNativeRepairItem(UITableViewCell *raw) {
    CSNativeListRow *state=CSNativeListState(raw);
    if (!state || !state->configured || state->busy || CSNativeListRowSuspended(state)) return;
    CSListCornerSnapshot *config=CSListCornerConfiguration.sharedConfiguration.snapshot;
    if (!config.enabled || !state->table) { CSListCornerNativeResetCell(raw); return; }
    CSNativeListCell *cell=(CSNativeListCell *)raw; CGRect rect=CSNativeListRect(cell,config);
    if (!CSListCornerValidRect(rect)) return;
    state->busy=YES;
    @try { CSNativeListAlignItem(cell,state,rect,CSNativeListMargins(cell, config).left); }
    @finally { state->busy=NO; }
}
void CSListCornerNativeResetCell(UITableViewCell *raw) {
    CSNativeListRow *state=CSNativeListState(raw);
    if (!state) return;
    CSNativeListCell *cell=(CSNativeListCell *)raw;
    objc_setAssociatedObject(cell,&CSNativeListRowKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (state->publishedCard) CSSessionTableUnregisterCardSurface(cell,state->publishedCard);
    if (state->wroteInsets) {
        if (UIEdgeInsetsEqualToEdgeInsets(cell.contentViewInsets,state->writtenContentInsets)) cell.contentViewInsets=state->oldContentInsets;
        if (UIEdgeInsetsEqualToEdgeInsets(cell.selectedBackgroundViewInsets,state->writtenSelectionInsets)) cell.selectedBackgroundViewInsets=state->oldSelectionInsets;
    }
    if (!state->configured) return;
    CSNativeListRestoreItem(state);
    for (NSUInteger i=0;i<3;i++) CSNativeListRestoreStyle(state->surfaces[i]);
    CSNativeListRestoreSeparatorView(state);
    if (state->wroteSeparator && UIEdgeInsetsEqualToEdgeInsets(cell.separatorInset,state->appliedSeparator)) cell.separatorInset=state->previousSeparator;
    if (state->wroteCellColor && [cell.backgroundColor isEqual:state->appliedCellColor]) cell.backgroundColor=state->previousCellColor;
    for (UIView *view in state->nativeColors) {
        if (!view.backgroundColor || [view.backgroundColor isEqual:UIColor.clearColor]) {
            id stored=[state->nativeColors objectForKey:view]; view.backgroundColor=stored==NSNull.null ? nil : stored;
        }
    }
    CSNativeListSeparatorRequest *separator = state->suppressedHostSeparator ? objc_getAssociatedObject(cell, &CSNativeListSeparatorKey) : nil;
    NSUInteger nativeEdges = separator ? separator->edges : 0;
    UIEdgeInsets nativeTop = separator ? separator->top : UIEdgeInsetsZero;
    UIEdgeInsets nativeBottom = separator ? separator->bottom : UIEdgeInsetsZero;
    UIColor *nativeColor = separator ? separator->color : nil;
    if (state->hasHostRequest) {
        CSNativeListConfigure(cell,state->host,state->hostColor);
    } else {
        cell.hasRedesignCardConfiguration=NO;
        if (cell.redesignCardView==state->writtenCard && cell.redesignCardView!=state->oldCard) {
            [cell.redesignCardView removeFromSuperview]; cell.redesignCardView=state->oldCard;
        }
        if ([cell respondsToSelector:@selector(redesignSeparatorView)] && [cell respondsToSelector:@selector(setRedesignSeparatorView:)] &&
            cell.redesignSeparatorView==state->writtenSeparator && cell.redesignSeparatorView!=state->oldSeparator) {
            [cell.redesignSeparatorView removeFromSuperview]; cell.redesignSeparatorView=state->oldSeparator;
        }
        if ([cell respondsToSelector:@selector(setUsesContentViewAccessoryLayout:)]) cell.usesContentViewAccessoryLayout=state->oldAccessoryLayout;
        if (state->writtenBackground && cell.backgroundView==state->writtenBackground && cell.backgroundView!=state->oldBackground) cell.backgroundView=state->oldBackground;
        if (state->writtenSelection && cell.selectedBackgroundView==state->writtenSelection && cell.selectedBackgroundView!=state->oldSelection) cell.selectedBackgroundView=state->oldSelection;
        [cell layoutContentViewPreservingSystemInsets];
    }
    if (separator && CSNativeListMethodMatches(object_getClass(cell), @protocol(CSNativeListCardCell), @selector(setCustomSeparatorLineEdges:topInset:bottomInset:separatorColor:))) {
        [cell setCustomSeparatorLineEdges:nativeEdges topInset:nativeTop bottomInset:nativeBottom separatorColor:nativeColor];
    }
}

void CSListCornerNativePrepareForReuse(UITableViewCell *cell) {
    CSListCornerNativeResetCell(cell);
    objc_setAssociatedObject(cell, &CSNativeListSeparatorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
