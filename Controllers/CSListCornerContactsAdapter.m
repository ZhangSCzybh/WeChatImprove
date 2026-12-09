#import "CSListCornerContactsAdapter.h"
#import <objc/runtime.h>
@class UIImage;
static char ContactsSectionViewsKey, ContactsSavedPaintKey;
@interface CSContactsSurfacePaint : NSObject
@property(nonatomic,strong) UIColor *originalColor, *appliedColor;
@property(nonatomic,strong) UIImage *image;
@property(nonatomic) BOOL painted, line, hidden;
@property(nonatomic) CGFloat alpha;
@end
@implementation CSContactsSurfacePaint @end

typedef NSMapTable<UIView *, CSContactsSurfacePaint *> CSContactsPaintMap;
void CSListCornerContactsTrackSurfaces(UITableView *table) {
    if (table && !objc_getAssociatedObject(table,&ContactsSavedPaintKey))
        objc_setAssociatedObject(table,&ContactsSavedPaintKey,[NSMapTable weakToStrongObjectsMapTable],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static CSContactsSurfacePaint *CSSavedContactPaint(CSContactsPaintMap *map,UIView *view) {
    if (!map || !view) return nil;
    CSContactsSurfacePaint *saved=[map objectForKey:view];
    if (!saved) { saved=[CSContactsSurfacePaint new]; [map setObject:saved forKey:view]; }
    return saved;
}
static void CSContactPaint(CSContactsPaintMap *map,UIView *view,UIColor *color) {
    if (!view || [view.backgroundColor isEqual:color]) return;
    CSContactsSurfacePaint *saved=CSSavedContactPaint(map,view);
    if (!saved.painted || ![view.backgroundColor isEqual:saved.appliedColor]) saved.originalColor=view.backgroundColor;
    saved.painted=YES; saved.appliedColor=color; view.backgroundColor=color;
}
static void CSContactClearImage(CSContactsPaintMap *map,UIImageView *view) {
    if (!view.image) return;
    CSSavedContactPaint(map,view).image=view.image; view.image=nil;
}
static void CSContactHideLine(CSContactsPaintMap *map,UIView *view) {
    if (!view || (view.hidden && view.alpha==0)) return;
    CSContactsSurfacePaint *saved=CSSavedContactPaint(map,view);
    if (!saved.line || !view.hidden) saved.hidden=view.hidden;
    if (!saved.line || view.alpha!=0) saved.alpha=view.alpha;
    saved.line=YES;
    view.hidden=YES; view.alpha=0;
}
void CSListCornerContactsRestoreSurfaces(UITableView *table) {
    CSContactsPaintMap *map=objc_getAssociatedObject(table,&ContactsSavedPaintKey);
    for (UIView *view in map) {
        UITableView *current=CSListCornerTableForView(view);
        if (current && current!=table) continue;
        CSContactsSurfacePaint *saved=[map objectForKey:view];
        if (saved.painted && [view.backgroundColor isEqual:saved.appliedColor]) view.backgroundColor=saved.originalColor;
        if (saved.image && [view isKindOfClass:UIImageView.class] && !((UIImageView *)view).image) ((UIImageView *)view).image=saved.image;
        if (saved.line && view.hidden && view.alpha==0) { view.hidden=saved.hidden; view.alpha=saved.alpha; }
    }
    [map removeAllObjects];
}
void CSListCornerContactsDecorateCountFooter(id owner) {
    if (![[CSListCornerConfiguration sharedConfiguration] snapshot].enabled) return;
    UITableView *table=CSListCornerOwnedTable(owner,CSListCornerPageContacts);
    UIView *footer=table.tableFooterView;
    if (!footer) return;
    UIView *label=CSListCornerViewIvar(owner,"m_countLabel",footer);
    // Native initCountLabel: installs this label inside a dedicated table footer.
    // A different footer or a stale label must not become a guessed paint target.
    if (![label isKindOfClass:UILabel.class] || !CSListCornerBeginOperation(footer)) return;
    @try {
        UIColor *canvas=CSListCornerCanvasColorForStyle(table.traitCollection.userInterfaceStyle);
        CSContactsPaintMap *map=objc_getAssociatedObject(table,&ContactsSavedPaintKey);
        CSContactPaint(map,footer,canvas); CSContactPaint(map,label,UIColor.clearColor);
    } @finally { CSListCornerEndOperation(footer); }
}
static void CSListCornerContactsSectionSurface(UIView *surface, UIView *selection, NSUInteger depth, UIColor *canvas, CSContactsPaintMap *map) {
    for (UIView *child in surface.subviews) {
        if (child==selection) continue;
        if ([child isKindOfClass:UILabel.class]) {
            CSContactPaint(map,child,UIColor.clearColor);
            continue;
        }
        NSString *name=NSStringFromClass(child.class);
        BOOL plain=[name isEqualToString:@"UIView"] || [name isEqualToString:@"MMUIView"];
        CGRect frame=child.frame;
        if (!plain || !CSListCornerValidRect(frame) || frame.size.width<surface.bounds.size.width/2) continue;
        BOOL edge=CGRectGetMinY(frame)<=CGRectGetMinY(surface.bounds)+1 || CGRectGetMaxY(frame)>=CGRectGetMaxY(surface.bounds)-1;
        if (frame.size.height<=1 && child.subviews.count==0 && edge) CSContactHideLine(map,child);
        else {
            CSContactPaint(map,child,canvas);
            if (depth<1) CSListCornerContactsSectionSurface(child,selection,depth+1,canvas,map);
        }
    }
}
void CSListCornerContactsDecorateSection(UIView *view, UITableView *table, id owner) {
    if (!view || ![[CSListCornerConfiguration sharedConfiguration] snapshot].enabled) return;
    if (!(owner ? CSListCornerOwnsTable(owner,table,CSListCornerPageContacts) : CSListCornerOwnerForTable(table,CSListCornerPageContacts)!=nil)) return;
    if (!CSListCornerBeginOperation(view)) return;
    @try {
        NSHashTable *sections=objc_getAssociatedObject(table,&ContactsSectionViewsKey);
        if (!sections) {
            sections=[NSHashTable weakObjectsHashTable];
            objc_setAssociatedObject(table,&ContactsSectionViewsKey,sections,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [sections addObject:view];
        UIColor *canvas=CSListCornerCanvasColorForStyle(table.traitCollection.userInterfaceStyle);
        CSContactsPaintMap *map=objc_getAssociatedObject(table,&ContactsSavedPaintKey);
        CSContactPaint(map,view,canvas);
        UIView *selection=CSListCornerViewIvar(view,"_selectedBackgroundView",view);
        UIView *content=view;
        if ([view isKindOfClass:UITableViewHeaderFooterView.class]) {
            UITableViewHeaderFooterView *header=(UITableViewHeaderFooterView *)view;
            content=header.contentView;
            CSContactPaint(map,header.contentView,canvas); CSContactPaint(map,header.backgroundView,canvas);
            if ([header.backgroundView isKindOfClass:UIImageView.class]) CSContactClearImage(map,(UIImageView *)header.backgroundView);
        }
        CSListCornerContactsSectionSurface(content,selection,0,canvas,map);
        // MMTableSectionHeaderView paints behind its title/star with an image view.
        // Keep title, star, selection state and hit targets; replace only the backing paint.
        UIView *paint=CSListCornerViewIvar(view,"_backgroundImageView",view);
        if ([paint isKindOfClass:UIImageView.class]) {
            CSContactClearImage(map,(UIImageView *)paint);
            CSContactPaint(map,paint,canvas);
        }
        for (NSString *name in @[@"_topLineView",@"_bottomLineView"]) {
            UIView *line=CSListCornerViewIvar(view,name.UTF8String,view);
            CSContactHideLine(map,line);
        }
    } @finally { CSListCornerEndOperation(view); }
}
void CSListCornerContactsRefreshSections(UITableView *table) {
    if (!CSListCornerOwnerForTable(table,CSListCornerPageContacts)) return;
    NSHashTable *sections=objc_getAssociatedObject(table,&ContactsSectionViewsKey);
    for (UIView *view in sections.allObjects) {
        if ([view isDescendantOfView:table]) CSListCornerContactsDecorateSection(view,table,nil);
    }
}
