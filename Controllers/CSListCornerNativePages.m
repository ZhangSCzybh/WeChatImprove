#import "CSListCornerNativePages.h"
#import "CSListCornerNativeCells.h"
#import "CSListCornerContactsAdapter.h"
#import "CSGroupIndexScope.h"
#import "CSGroupListAdapter.h"
#import "CSServiceCenter.h"
#import <math.h>
#import <objc/runtime.h>

@protocol CSNativeListTableChrome <NSObject>
- (BOOL)isHideExtraFooterLine;
- (void)drawFooterLine:(BOOL)draw;
@end
@protocol CSNativeListProfileInfo <NSObject>
- (id)userInfo;
@end
@protocol CSNativeListProfileAction <NSObject>
- (NSArray<NSString *> *)actionsForTarget:(id)target forControlEvent:(NSUInteger)event;
@end

@protocol CSNativeListProfileContact <NSObject>
- (NSString *)m_nsNickName;
- (NSString *)getContactDisplayUsrName;
@end
@protocol CSNativeListProfileContactManager <NSObject>
- (id<CSNativeListProfileContact>)getSelfContact;
@end
@protocol CSNativeListProfileHost <NSObject>
- (UIView *)profileHeaderInteractionButton;
- (UIView *)nickNameLabel;
@end

@class CSNativeListPage;
static char TableKey, SourceKey, RowKey;

@interface CSNativeListPageRow : NSObject
@property(nonatomic, weak) CSNativeListPage *page;
@property(nonatomic, copy) NSIndexPath *path;
@property(nonatomic) BOOL bound, displayed, pending;
@property(nonatomic) BOOL first, last;
@property(nonatomic) NSUInteger delivery, roleRevision;
@property(nonatomic, weak) UIView *profile;
@end
@implementation CSNativeListPageRow @end

@interface CSNativeListPageGap : UIView
@property(nonatomic) NSInteger section;
@property(nonatomic) BOOL footer;
@end
@implementation CSNativeListPageGap @end

@interface CSNativeListProfileContent : NSObject
@property(nonatomic, weak) UIView *avatar, *nickname, *account, *qrCode, *arrow;
@end
@implementation CSNativeListProfileContent @end

// Keep native profile geometry and paint through layout changes and row reuse.
@interface CSNativeListProfile : NSObject
@property(nonatomic) CGRect nativeFrame, appliedFrame;
@property(nonatomic) CGFloat nativeRadius, appliedRadius;
@property(nonatomic, strong) UIColor *appliedColor, *lastNativeColor;
@property(nonatomic, strong) NSMutableDictionary<NSNumber *, id> *nativeColors;
@property(nonatomic, strong) NSMapTable<UIView *, NSMutableDictionary<NSNumber *, id> *> *backingColors;
@property(nonatomic, strong) NSMapTable<UIView *, NSNumber *> *hiddenStates;
@property(nonatomic, strong) UILabel *nameLabel, *identifierLabel;
@property(nonatomic, weak) UIView *nativeName, *nativeIdentifier;
@property(nonatomic, copy) NSString *nativeNameText, *nativeIdentifierText;
@property(nonatomic) CGRect profileTextBounds;
@property(nonatomic) UIUserInterfaceStyle style;
@end
@implementation CSNativeListProfile @end
static char ProfileKey, ProfileContentKey;

@interface CSNativeListPage : NSObject
@property(nonatomic, weak) UITableView *table;
@property(nonatomic, weak) id owner, manager;
@property(nonatomic) CSListCornerPage kind;
@property(nonatomic, strong) NSHashTable<UITableViewCell *> *cells;
@property(nonatomic, strong) NSHashTable<CSNativeListPageGap *> *gaps;
@property(nonatomic, strong) NSMutableDictionary<NSNumber *, NSNumber *> *rowCounts;
@property(nonatomic) NSUInteger revision, appliedRevision;
@property(nonatomic, strong) NSMapTable<UITableViewCell *, UIView *> *profileRows;
@property(nonatomic, strong) CSListCornerSnapshot *snapshot;
@property(nonatomic) UIUserInterfaceStyle style;
@property(nonatomic) BOOL busy, inactive, refreshPending, defaultsPending;
@property(nonatomic) BOOL sessionRowsPending;
@property(nonatomic) BOOL spacingEnabled, spacingPending, updateQueued, remeasuring;
@property(nonatomic) CGFloat pinnedGap, normalGap;
@property(nonatomic, weak) UIView *profileHeader, *profileContainer;
@property(nonatomic) BOOL savedChrome, indicator, hideLine;
@property(nonatomic) CGFloat headerHeight, footerHeight;
@property(nonatomic, strong) UIColor *indexColor, *trackingColor, *tableColor, *backColor, *canvas;
@property(nonatomic, weak) UIView *backing;
- (void)observeEvents;
@end

static id CSNativeListObjectIvar(id object, const char *name) {
    Ivar ivar = object ? class_getInstanceVariable([object class], name) : NULL;
    const char *type = ivar ? ivar_getTypeEncoding(ivar) : NULL;
    return type && type[0] == '@' ? object_getIvar(object, ivar) : nil;
}

static BOOL CSNativeListOwns(CSNativeListPage *page) {
    if (!page.owner || !page.table) return NO;
    if (page.kind != CSListCornerPageMore) return CSListCornerOwnsTable(page.owner, page.table, page.kind);
    // reloadMoreView publishes _frontTableView AFTER reloading the manager's table.
    UITableView *front = CSListCornerOwnedTable(page.owner, CSListCornerPageMore);
    return (!front || front == page.table) && page.manager && CSNativeListObjectIvar(page.owner, "m_tableViewMgr") == page.manager &&
           CSNativeListObjectIvar(page.manager, "_tableView") == page.table;
}

static CSNativeListPage *CSNativeListRegister(id owner, CSListCornerPage kind);
static void CSNativeListQueueUpdate(CSNativeListPage *page);
static BOOL CSNativeListTableIsUpdating(CSNativeListPage *page);
static CSNativeListPage *CSNativeListLookup(id source, UITableView *table) {
    CSNativeListPage *page = objc_getAssociatedObject(source, &SourceKey);
    if (!NSThread.isMainThread || !table) return nil;
    if (!page) {
        // A synchronous delegate callback can precede the return from initTableView.
        // Never discover a More owner through a manager or through the responder chain.
        if ([source isKindOfClass:NSClassFromString(@"WCTableViewManager")]) return nil;
        for (CSListCornerPage kind = CSListCornerPageSession; kind <= CSListCornerPageDiscover; kind++) {
            if (CSListCornerOwnsTable(source, table, kind)) return CSNativeListRegister(source, kind);
        }
        return nil;
    }
    if (page.table != table || !CSNativeListOwns(page)) return nil;
    return source == page.owner || source == page.manager ? page : nil;
}

static void CSNativeListRestoreProfile(UIView *view) {
    CSNativeListProfile *saved = objc_getAssociatedObject(view, &ProfileKey);
    if (!saved) return;
    objc_setAssociatedObject(view, &ProfileKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [saved.nameLabel removeFromSuperview];
    [saved.identifierLabel removeFromSuperview];
    for (UIView *child in saved.hiddenStates) {
        if (child.hidden && [child isDescendantOfView:view]) child.hidden = [[saved.hiddenStates objectForKey:child] boolValue];
    }
    if (CGRectEqualToRect(view.frame, saved.appliedFrame) && !CGRectEqualToRect(view.frame, saved.nativeFrame)) view.frame = saved.nativeFrame;
    if (view.layer.cornerRadius == saved.appliedRadius && view.layer.cornerRadius != saved.nativeRadius) view.layer.cornerRadius = saved.nativeRadius;
    id paint = saved.nativeColors[@(saved.style)] ?: saved.lastNativeColor;
    if ([view.backgroundColor isEqual:saved.appliedColor]) view.backgroundColor = paint == NSNull.null ? nil : paint;
    for (UIView *back in saved.backingColors) {
        if (back.superview != view || ![back.backgroundColor isEqual:UIColor.clearColor]) continue;
        NSDictionary *colors = [saved.backingColors objectForKey:back];
        id native = colors[@(saved.style)] ?: colors[@(-1)];
        if (native) back.backgroundColor = native == NSNull.null ? nil : native;
    }
}

// makeHeaderView can put BG_2 on an empty, noninteractive backing above its
// button. Only that local paint may move onto the button's own rounded layer.
static BOOL CSNativeListProfileBacking(UIView *back, UIView *view, CGFloat nativeWidth) {
    if (back.userInteractionEnabled || back.subviews.count) return NO;
    if (back.class != UIView.class && back.class != NSClassFromString(@"MMUIView")) return NO;
    CGRect frame = back.frame;
    return CSListCornerValidRect(frame) && frame.size.height > 1 && CGRectGetMinX(frame) <= 1 &&
        CGRectGetMaxX(frame) >= MIN(nativeWidth, view.bounds.size.width) - 1 && CGRectGetMaxY(frame) >= CGRectGetMaxY(view.bounds) - 1;
}

static BOOL CSNativeListVisiblePaint(id color) { return color && color != NSNull.null && ![color isEqual:UIColor.clearColor]; }

static BOOL CSNativeListProfileOwnsField(UIView *profile, UIView *field) {
    return field && field != profile && [field isDescendantOfView:profile];
}

void CSListCornerNativeObservedProfileContent(id owner, UIView *avatar, UIView *nickname, UIView *account, UIView *qrCode, UIView *arrow) {
    if (!NSThread.isMainThread) return;
    (void)owner;
    UIView *payload = nickname.superview;
    if (!payload || (avatar && avatar.superview != payload) || (account && account.superview != payload) ||
        (qrCode && qrCode.superview != payload) || (arrow && arrow.superview != payload)) return;
    CSNativeListProfileContent *content = [CSNativeListProfileContent new];
    content.avatar = avatar;
    content.nickname = nickname;
    content.account = account;
    content.qrCode = qrCode;
    content.arrow = arrow;
    objc_setAssociatedObject(payload, &ProfileContentKey, content, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static CSNativeListProfileContent *CSNativeListProfileFields(UIView *view, id owner) {
    CSNativeListProfileContent *content = objc_getAssociatedObject(view, &ProfileContentKey);
    if (CSNativeListProfileOwnsField(view, content.nickname)) return content;

    // makeHeaderView constructs the nickname, ID, QR control and avatar as
    // siblings. Bind them at installation, while validating the owner and payload.
    UIView *nickname = nil;
    if ([owner respondsToSelector:@selector(nickNameLabel)]) nickname = [(id<CSNativeListProfileHost>)owner nickNameLabel];
    if (!nickname) nickname = CSNativeListObjectIvar(owner, "_nickNameLabel");
    if (![nickname isKindOfClass:UIView.class] || !CSNativeListProfileOwnsField(view, nickname)) {
        Class nicknameClass = NSClassFromString(@"MMCPLabel");
        for (UIView *child in view.subviews) {
            if (child.class == nicknameClass) { nickname = child; break; }
        }
    }
    if (!CSNativeListProfileOwnsField(view, nickname)) return nil;

    content = objc_getAssociatedObject(nickname.superview, &ProfileContentKey);
    if (content.nickname == nickname) {
        objc_setAssociatedObject(view, &ProfileContentKey, content, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return content;
    }

    content = [CSNativeListProfileContent new];
    content.nickname = nickname;
    Class avatarClass = NSClassFromString(@"MMHeadImageView");
    Class accountClass = NSClassFromString(@"MMUILabel");
    CGRect name = nickname.frame;
    NSArray<UIView *> *siblings = nickname.superview.subviews;
    for (UIView *child in siblings) {
        if ([child isKindOfClass:avatarClass]) content.avatar = child;
        if ([child respondsToSelector:@selector(actionsForTarget:forControlEvent:)] &&
            [[(id<CSNativeListProfileAction>)child actionsForTarget:owner forControlEvent:UIControlEventTouchUpInside] containsObject:@"onShowMyQrCode"]) {
            content.qrCode = child;
        }
        if (child != nickname && child.class == accountClass) content.account = child;
    }
    if (content.qrCode) {
        CGRect qr = content.qrCode.frame;
        for (UIView *child in siblings) {
            CGRect frame = child.frame;
            if ([child isKindOfClass:UIImageView.class] && frame.size.width <= 20 && frame.size.height <= 30 &&
                CGRectGetMinX(frame) > CGRectGetMinX(name) && fabs(CGRectGetMidY(frame) - CGRectGetMidY(qr)) <= 30) {
                content.arrow = child;
                break;
            }
        }
    }
    objc_setAssociatedObject(view, &ProfileContentKey, content, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return content;
}

void CSListCornerNativePrepareProfileHeader(id owner, UIView *header) {
    if (NSThread.isMainThread && [header isKindOfClass:UIView.class]) (void)CSNativeListProfileFields(header, owner);
}

static NSString *CSNativeListProfileLabelText(UIView *view) {
    return [view isKindOfClass:UILabel.class] ? ((UILabel *)view).text : nil;
}

static NSArray<NSString *> *CSNativeListFullProfileText(CSNativeListProfileContent *content) {
    Class managerClass = NSClassFromString(@"CContactMgr");
    id<CSNativeListProfileContactManager> manager = managerClass ? CSGetService(managerClass) : nil;
    id<CSNativeListProfileContact> contact = [manager respondsToSelector:@selector(getSelfContact)] ? manager.getSelfContact : nil;
    NSString *name = [contact respondsToSelector:@selector(m_nsNickName)] ? contact.m_nsNickName : nil;
    if (!name.length) name = CSNativeListProfileLabelText(content.nickname);
    NSString *nativeIdentifier = CSNativeListProfileLabelText(content.account);
    NSString *identifier = [contact respondsToSelector:@selector(getContactDisplayUsrName)] ? contact.getContactDisplayUsrName : nil;
    if (identifier.length) {
        NSRange separator = [nativeIdentifier rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"：:"]];
        NSString *prefix = nativeIdentifier.length && separator.location != NSNotFound
            ? [nativeIdentifier substringToIndex:NSMaxRange(separator)]
            : @"微信号：";
        identifier = [NSString stringWithFormat:@"%@ %@", prefix, identifier];
    } else {
        identifier = nativeIdentifier;
    }
    return @[name ?: @"", identifier ?: @""];
}

static void CSNativeListHideProfileField(UIView *profile, UIView *field, CSNativeListProfile *saved) {
    if (!CSNativeListProfileOwnsField(profile, field) || field.hidden) return;
    if (![saved.hiddenStates objectForKey:field]) [saved.hiddenStates setObject:@NO forKey:field];
    field.hidden = YES;
}

static UILabel *CSNativeListProfileTextLabel(UIView *profile) {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.userInteractionEnabled = NO;
    label.numberOfLines = 0;
    label.lineBreakMode = NSLineBreakByCharWrapping;
    [profile addSubview:label];
    return label;
}

static void CSNativeListResizeProfile(UIView *view, CGRect frame, CSNativeListProfile *saved, id owner) {
    if (!CGRectEqualToRect(view.frame, frame)) view.frame = frame;
    CSNativeListProfileContent *content = CSNativeListProfileFields(view, owner);
    if (!content || !CSNativeListProfileOwnsField(view, content.nickname)) return;
    NSString *nameText = CSNativeListProfileLabelText(content.nickname) ?: @"";
    NSString *identifierText = CSNativeListProfileLabelText(content.account) ?: @"";
    BOOL fieldsChanged = saved.nativeName != content.nickname || saved.nativeIdentifier != content.account ||
        ![saved.nativeNameText isEqualToString:nameText] || ![saved.nativeIdentifierText isEqualToString:identifierText];
    if (fieldsChanged || !saved.nameLabel) {
        NSArray<NSString *> *text = CSNativeListFullProfileText(content);
        if (!text[0].length) return;
        if (!saved.nameLabel) saved.nameLabel = CSNativeListProfileTextLabel(view);
        if (!saved.identifierLabel) saved.identifierLabel = CSNativeListProfileTextLabel(view);
        saved.nameLabel.text = text[0];
        saved.identifierLabel.text = text[1];
        saved.nativeName = content.nickname;
        saved.nativeIdentifier = content.account;
        saved.nativeNameText = nameText;
        saved.nativeIdentifierText = identifierText;
    }
    UILabel *name = [content.nickname isKindOfClass:UILabel.class] ? (UILabel *)content.nickname : nil;
    UILabel *account = [content.account isKindOfClass:UILabel.class] ? (UILabel *)content.account : nil;
    saved.nameLabel.textColor = name.textColor ?: UIColor.labelColor;
    saved.identifierLabel.textColor = account.textColor ?: UIColor.secondaryLabelColor;
    UIFont *nameFont = name.font ?: [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    UIFont *accountFont = account.font ?: [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    CGRect original = [content.nickname convertRect:content.nickname.bounds toView:view];
    CGRect avatar = CSNativeListProfileOwnsField(view, content.avatar) ?
        [content.avatar convertRect:content.avatar.bounds toView:view] : CGRectZero;
    CGFloat left = CGRectGetMinX(original);
    if (CSListCornerValidRect(avatar)) left = MAX(left, CGRectGetMaxX(avatar) + 12);
    CGRect arrow = CSNativeListProfileOwnsField(view, content.arrow)
        ? [content.arrow convertRect:content.arrow.bounds toView:view] : CGRectZero;
    BOOL keepArrow = CSListCornerValidRect(arrow) && CGRectContainsRect(view.bounds, arrow);
    CGFloat right = CGRectGetMaxX(view.bounds) - 12;
    if (keepArrow) right = MIN(right, CGRectGetMinX(arrow) - 8);
    CGFloat width = right - left;
    if (width <= 0) return;
    CSNativeListHideProfileField(view, content.nickname, saved);
    if (saved.identifierLabel.text.length) CSNativeListHideProfileField(view, content.account, saved);
    CSNativeListHideProfileField(view, content.qrCode, saved);
    if (!keepArrow) CSNativeListHideProfileField(view, content.arrow, saved);
    else if ([saved.hiddenStates objectForKey:content.arrow]) {
        content.arrow.hidden = NO;
        [saved.hiddenStates removeObjectForKey:content.arrow];
    }
    if (!fieldsChanged && CGRectEqualToRect(view.bounds, saved.profileTextBounds)) return;
    CGFloat top = CGRectGetMinY(original);
    CGFloat bottom = CGRectGetMaxY(view.bounds) - 4;
    UIView *nameContainer = content.nickname.superview;
    NSArray<UIView *> *neighbors = nameContainer == view ? view.subviews : [view.subviews arrayByAddingObjectsFromArray:nameContainer.subviews];
    for (UIView *child in neighbors) {
        if (child == saved.nameLabel || child == saved.identifierLabel || child.hidden) continue;
        NSString *type = NSStringFromClass(child.class);
        if ([type hasPrefix:@"TextState"]) {
            CGFloat statusTop = CGRectGetMinY([child convertRect:child.bounds toView:view]);
            if (statusTop > top) bottom = MIN(bottom, statusTop - 3);
        }
    }
    CGFloat spacing = saved.identifierLabel.text.length ? 3 : 0;
    CGFloat nameHeight = 0, identifierHeight = 0;
    CGSize limit = CGSizeMake(width, CGFLOAT_MAX);
    for (CGFloat scale = 1; scale >= .55; scale -= .05) {
        saved.nameLabel.font = [nameFont fontWithSize:nameFont.pointSize * scale];
        saved.identifierLabel.font = [accountFont fontWithSize:accountFont.pointSize * scale];
        nameHeight = ceil([saved.nameLabel sizeThatFits:limit].height);
        identifierHeight = saved.identifierLabel.text.length ? ceil([saved.identifierLabel sizeThatFits:limit].height) : 0;
        if (nameHeight + spacing + identifierHeight <= bottom - top) break;
    }
    top = MAX(CGRectGetMinY(view.bounds), MIN(top, bottom - nameHeight - spacing - identifierHeight));
    saved.nameLabel.frame = CGRectMake(left, top, width, nameHeight);
    saved.identifierLabel.frame = CGRectMake(left, top + nameHeight + spacing, width, identifierHeight);
    saved.profileTextBounds = view.bounds;
}

static void CSNativeListApplyProfile(UIView *view, CGRect frame, CSNativeListPage *page) {
    if (!view) return;
    CSListCornerSnapshot *config = CSListCornerConfiguration.sharedConfiguration.snapshot;
    if (!config.enabled) { CSNativeListRestoreProfile(view); return; }
    if (!CSListCornerValidRect(frame)) return;
    CSNativeListProfile *saved = objc_getAssociatedObject(view, &ProfileKey);
    BOOL fresh = !saved;
    if (fresh) {
        saved = [CSNativeListProfile new];
        saved.nativeColors = [NSMutableDictionary dictionary];
        saved.backingColors = [NSMapTable weakToStrongObjectsMapTable];
        saved.hiddenStates = [NSMapTable weakToStrongObjectsMapTable];
        objc_setAssociatedObject(view, &ProfileKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    BOOL frameChanged = !CGRectEqualToRect(view.frame, saved.appliedFrame);
    if (fresh || frameChanged) saved.nativeFrame = view.frame;
    if (fresh || view.layer.cornerRadius != saved.appliedRadius) saved.nativeRadius = view.layer.cornerRadius;
    NSNumber *style = @(page.table.traitCollection.userInterfaceStyle);
    UIColor *current = view.backgroundColor;
    if (fresh || ![current isEqual:saved.appliedColor]) {
        saved.lastNativeColor = current;
        saved.nativeColors[style] = current ?: NSNull.null;
    }
    id native = saved.nativeColors[style];
    UIColor *paint = CSNativeListVisiblePaint(native) ? native : [config backgroundForStyle:style.integerValue];
    for (UIView *back in view.subviews) {
        if (!CSNativeListProfileBacking(back, view, frame.size.width)) continue;
        NSMutableDictionary *colors = [saved.backingColors objectForKey:back];
        if (!colors) { colors = [NSMutableDictionary dictionary]; [saved.backingColors setObject:colors forKey:back]; }
        if (CSNativeListVisiblePaint(back.backgroundColor)) {
            colors[style] = back.backgroundColor;
            colors[@(-1)] = back.backgroundColor; // Last native paint for removal before a new theme arrives.
            back.backgroundColor = UIColor.clearColor;
        }
        if (CSNativeListVisiblePaint(colors[style])) paint = colors[style];
    }
    saved.style = style.integerValue;
    saved.appliedFrame = frame;
    saved.appliedRadius = config.radius;
    saved.appliedColor = paint;
    CSNativeListResizeProfile(view, frame, saved, page.owner);
    if (view.layer.cornerRadius != config.radius) view.layer.cornerRadius = config.radius;
    if (![view.backgroundColor isEqual:saved.appliedColor]) view.backgroundColor = saved.appliedColor;
}

static void CSNativeListProfileHeader(CSNativeListPage *page) {
    UIView *container = page.table.tableHeaderView, *header = page.profileHeader;
    if (header && (page.profileContainer != container || (header != container && !CSNativeListProfileOwnsField(container, header)))) {
        CSNativeListRestoreProfile(header);
        page.profileContainer = nil; page.profileHeader = nil;
        header = nil;
    }
    if (!header && container && [page.owner respondsToSelector:@selector(profileHeaderInteractionButton)]) {
        UIView *candidate = [(id<CSNativeListProfileHost>)page.owner profileHeaderInteractionButton];
        if ([candidate isKindOfClass:UIView.class] && (candidate == container || CSNativeListProfileOwnsField(container, candidate))) {
            page.profileHeader = header = candidate;
            page.profileContainer = container;
        }
    }
    if (!header) return;
    CGRect frame = header.frame;
    CSListCornerSnapshot *config = CSListCornerConfiguration.sharedConfiguration.snapshot;
    frame.origin.x = header == container ? config.leftMargin :
        [container convertRect:CGRectMake(CGRectGetMinX(container.bounds) + config.leftMargin, 0, 0, 0) toView:header.superview].origin.x;
    CGFloat width = header == container ? page.table.bounds.size.width : container.bounds.size.width;
    frame.size.width = width - config.leftMargin - config.rightMargin;
    CSNativeListApplyProfile(header, frame, page);
}

static void CSNativeListProfileRow(CSNativeListPage *page, UITableViewCell *cell, CSNativeListPageRow *row) {
    UIView *profile = row.profile;
    if (!profile || profile.superview != cell.contentView) return;
    UIView *card = CSListCornerNativeCardSurface(cell);
    if (!card || ![card isDescendantOfView:cell]) return;
    CSNativeListApplyProfile(profile, [card convertRect:card.bounds toView:cell.contentView], page);
}

static void CSNativeListUnbind(UITableViewCell *cell, CSNativeListPageRow *row) {
    if (!row || objc_getAssociatedObject(cell, &RowKey) != row) return;
    [row.page.cells removeObject:cell];
    objc_setAssociatedObject(cell, &RowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (row.profile.superview == cell.contentView) CSNativeListRestoreProfile(row.profile);
    if (row.bound) CSListCornerNativeResetCell(cell);
}

static CSNativeListPageRow *CSNativeListRow(CSNativeListPage *page, UITableViewCell *cell) {
    CSNativeListPageRow *row = objc_getAssociatedObject(cell, &RowKey);
    if (row && row.page != page) { CSNativeListUnbind(cell, row); row = nil; }
    if (!row) {
        row = [CSNativeListPageRow new]; row.page = page;
        UIView *profile = [page.profileRows objectForKey:cell];
        if (profile && profile.superview == cell.contentView) row.profile = profile;
        objc_setAssociatedObject(cell, &RowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [page.cells addObject:cell];
    }
    return row;
}

// UIKit re-reads these native data-source counts on filter/reload/batch changes.
// A provision-time role may be consumed once, only while its counts still hold.
static void CSNativeListNoteCount(CSNativeListPage *page, NSInteger section, NSInteger count) {
    if (!page.rowCounts) return;
    NSNumber *key = @(section), *previous = page.rowCounts[key];
    if (!previous || previous.integerValue != count) {
        page.rowCounts[key] = @(count);
        if (previous) {
            page.revision++;
            CSNativeListQueueUpdate(page);
        }
    }
}
void CSListCornerNativeObservedCount(id source, UITableView *table, NSInteger section, NSInteger count) {
    CSNativeListPage *page = CSNativeListLookup(source, table);
    if (page) CSNativeListNoteCount(page, section, count);
}

static BOOL CSNativeListRole(CSNativeListPage *page, NSIndexPath *path, BOOL *first, BOOL *last) {
    if (path.length != 2 || path.section < 0 || path.row < 0) return NO;
    UITableView *table = page.table;
    if (page.kind == CSListCornerPageSession) {
        if (CSGroupCardPosition(table, path, first, last)) return YES;
        if ([CSGroupListAdapter adapterForTable:table].active) return NO;
    }
    NSInteger sections = table.numberOfSections, section = path.section;
    CSNativeListNoteCount(page, -1, sections);
    if (section >= sections) return NO;
    NSInteger count = [table numberOfRowsInSection:section];
    CSNativeListNoteCount(page, section, count);
    if (path.row >= count) return NO;
    *first = path.row == 0;
    *last = path.row == count - 1;
    if (page.kind == CSListCornerPageContacts && section < 4) {
        for (NSInteger i = 0; *first && i < section; i++) if ([table numberOfRowsInSection:i] > 0) *first = NO;
        for (NSInteger i = section + 1; *last && i < MIN(4, sections); i++) if ([table numberOfRowsInSection:i] > 0) *last = NO;
    }
    return YES;
}

static CSNativeListPageRow *CSNativeListBind(CSNativeListPage *page, UITableViewCell *cell, NSIndexPath *path) {
    if (![cell isKindOfClass:UITableViewCell.class]) return nil;
    CSNativeListPageRow *old = objc_getAssociatedObject(cell, &RowKey);
    UITableView *attached = CSListCornerTableForView(cell);
    if (attached && attached != page.table) {
        if (old.page == page) CSNativeListUnbind(cell, old);
        return nil;
    }
    BOOL first = NO, last = NO;
    if (!CSListCornerNativeCanBindCell(cell) || !CSListCornerConfiguration.sharedConfiguration.snapshot.enabled ||
        !CSNativeListRole(page, path, &first, &last)) {
        CSNativeListUnbind(cell, old);
        return nil;
    }
    CSNativeListPageRow *row = CSNativeListRow(page, cell);
    // A new native delivery may follow a prepareForReuse that reset the core.
    CSListCornerNativeBindCell(cell, page.table, page.kind, first, last);
    row.first = first; row.last = last;
    row.path = path; row.roleRevision = page.revision; row.bound = YES;
    return row;
}

// Both native controllers send configure from cellFor AND from willDisplay.
// The synchronous scope also carries the actual callback table (configure has none).
// Nesting, foreign tables, and exceptions must restore the enclosing delivery.
typedef struct {
    __unsafe_unretained id source;
    __unsafe_unretained CSNativeListPage *page;
    __unsafe_unretained UITableViewCell *cell;
    __unsafe_unretained NSIndexPath *path;
    BOOL displaying, handled;
    __unsafe_unretained UITableViewCell *profileCell;
} CSNativeListDelivery;
static CSNativeListDelivery *delivery; // UIKit main thread only, valid strictly inside native().

static CSNativeListPageRow *CSNativeListEnsure(CSNativeListPage *page, UITableViewCell *cell, NSIndexPath *path, CSNativeListDelivery *scope) {
    CSNativeListPageRow *row = objc_getAssociatedObject(cell, &RowKey);
    if (scope && scope->handled && scope->cell == cell && (!row || row.roleRevision == page.revision)) return row;
    BOOL consume = scope && scope->displaying && row.pending && row.page == page && row.roleRevision == page.revision && [row.path isEqual:path]
        && CSListCornerConfiguration.sharedConfiguration.snapshot.enabled;
    if (!consume) row = CSNativeListBind(page, cell, path);
    if (scope) { scope->cell = cell; scope->handled = YES; }
    return row;
}

UITableViewCell *CSListCornerNativeProvide(id source, UITableView *table, NSIndexPath *path, UITableViewCell *(^native)(void)) {
    if (!NSThread.isMainThread) return native();
    CSNativeListPage *page = CSNativeListLookup(source, table);
    if (!page && !objc_getAssociatedObject(source, &SourceKey)) return native();
    CSNativeListDelivery scope = {source, page, nil, path, NO, NO, nil}, *outer = delivery;
    delivery = &scope;
    @try {
        UITableViewCell *cell = native();
        if (page && cell) {
            CSNativeListPageRow *row = objc_getAssociatedObject(cell, &RowKey);
            if (row.page == page) {
                row.pending = scope.handled && scope.cell == cell;
                row.delivery++;
            }
            if (page.profileRows && scope.profileCell != cell) {
                UIView *oldProfile = [page.profileRows objectForKey:cell];
                if (oldProfile.superview == cell.contentView) CSNativeListRestoreProfile(oldProfile);
                [page.profileRows removeObjectForKey:cell];
                row.profile = nil;
            }
        }
        return cell;
    } @finally { delivery = outer; }
}

void CSListCornerNativeBeforeRedesign(id source, UITableViewCell *cell, NSIndexPath *path, id info) {
    CSNativeListPage *page = objc_getAssociatedObject(source, &SourceKey);
    if (!page || !NSThread.isMainThread || !CSNativeListOwns(page)) return;
    CSNativeListDelivery *scope = delivery;
    if (scope && (scope->source != source || scope->page != page || ![scope->path isEqual:path] ||
                  (scope->displaying && scope->cell != cell))) return;
    UITableView *attached = CSListCornerTableForView(cell);
    if (attached && attached != page.table) return;
    if (page.profileRows) {
        UIView *view = [page.profileRows objectForKey:cell];
        if (view && view.superview == cell.contentView && [info respondsToSelector:@selector(userInfo)] && [(id<CSNativeListProfileInfo>)info userInfo] == view) {
            if (scope) scope->profileCell = cell;
        } else if (view) {
            if (view.superview == cell.contentView) CSNativeListRestoreProfile(view);
            [page.profileRows removeObjectForKey:cell];
            CSNativeListPageRow *row = objc_getAssociatedObject(cell, &RowKey);
            row.profile = nil;
        }
    }
    CSNativeListEnsure(page, cell, path, scope);
}

void CSListCornerNativeDisplay(id source, UITableView *table, UITableViewCell *cell, NSIndexPath *path, void (^native)(void)) {
    if (!NSThread.isMainThread) { native(); return; }
    CSNativeListPage *page = CSNativeListLookup(source, table);
    if (!page && !objc_getAssociatedObject(source, &SourceKey)) { native(); return; }
    if (page && page.kind == CSListCornerPageSession && page.inactive) {
        page.sessionRowsPending = YES;
        page.refreshPending = YES;
        native();
        return;
    }
    CSNativeListDelivery scope = {source, page, cell, path, YES, NO, nil}, *outer = delivery;
    delivery = &scope;
    @try {
        if (page && (page.kind == CSListCornerPageSession || page.kind == CSListCornerPageContacts)) CSNativeListEnsure(page, cell, path, &scope);
        native();
        if (!page || !CSNativeListOwns(page)) {
            CSNativeListPageRow *old = objc_getAssociatedObject(cell, &RowKey);
            if (old && (source == old.page.owner || source == old.page.manager)) {
                UITableView *attached = CSListCornerTableForView(cell);
                if (!CSNativeListOwns(old.page) || !attached || attached == table) CSNativeListUnbind(cell, old);
            }
            return;
        }
        CSNativeListPageRow *row = CSNativeListEnsure(page, cell, path, &scope);
        if (row.page != page || !row.bound) return;
        if (!CSListCornerConfiguration.sharedConfiguration.snapshot.enabled) { CSNativeListUnbind(cell, row); return; }
        row.pending = NO; row.displayed = YES; row.delivery++;
        CSListCornerNativeFinishCell(cell);
        if (page.kind == CSListCornerPageMore) CSNativeListProfileRow(page, cell, row);
    } @finally { delivery = outer; }
}

void CSListCornerNativeEndDisplay(id source, UITableView *table, UITableViewCell *cell, NSIndexPath *path, void (^native)(void)) {
    CSNativeListPage *page = objc_getAssociatedObject(source, &SourceKey);
    CSNativeListPageRow *row = (page && page.table == table && NSThread.isMainThread) ? objc_getAssociatedObject(cell, &RowKey) : nil;
    NSUInteger generation = row.delivery;
    @try { native(); }
    @finally {
        if (row && row.page == page && row.delivery == generation && [row.path isEqual:path]) CSNativeListUnbind(cell, row);
    }
}

static void CSNativeListPaint(UIView *view, UIColor *color) {
    if (view && ![view.backgroundColor isEqual:color]) view.backgroundColor = color;
}

static void CSNativeListPaintGap(CSNativeListPageGap *gap, CSNativeListPage *page, CSListCornerSnapshot *config) {
    UIColor *color = UIColor.clearColor;
    if (config.enabled) {
        UIUserInterfaceStyle style = page.table.traitCollection.userInterfaceStyle;
        if (gap.footer) color = CSListCornerCanvasColorForStyle(style);
        else if (page.kind == CSListCornerPageSession) {
            if (CSListCornerSessionUsesPinnedGap(gap.section)) color = [config pinnedColorForStyle:style];
            else if (gap.section == 2) color = [config normalColorForStyle:style];
        }
    }
    CSNativeListPaint(gap, color);
}

CGFloat CSListCornerNativeSectionHeight(id source, UITableView *table, NSInteger section, BOOL footer, CGFloat original) {
    CSNativeListPage *page = CSNativeListLookup(source, table);
    if (!page) return original;
    CSListCornerSnapshot *config = CSListCornerConfiguration.sharedConfiguration.snapshot;
    if (page.kind == CSListCornerPageSession && page.inactive) {
        return footer ? CSListCornerFooterHeight(page.kind, page.spacingEnabled, original) :
            CSListCornerHeaderHeight(page.kind, page.spacingEnabled, original, section, page.pinnedGap, page.normalGap);
    }
    return footer ? CSListCornerFooterHeight(page.kind, config.enabled, original) :
        CSListCornerHeaderHeight(page.kind, config.enabled, original, section, config.pinnedGap, config.normalGap);
}

UIView *CSListCornerNativeSectionView(id source, UITableView *table, NSInteger section, BOOL footer, UIView *original) {
    CSNativeListPage *page = CSNativeListLookup(source, table);
    if (!page) return original;
    if (page.kind == CSListCornerPageSession && page.inactive) return original;
    CSListCornerSnapshot *config = CSListCornerConfiguration.sharedConfiguration.snapshot;
    if (!config.enabled) return original;
    if (CSListCornerHidesSection(page.kind, section)) return nil;
    if (page.kind == CSListCornerPageContacts) {
        CSListCornerContactsDecorateSection(original, table, page.owner);
        return original;
    }
    CGFloat height = footer ? 0 : CSListCornerSectionGap(page.kind, section, config.pinnedGap, config.normalGap);
    CSNativeListPageGap *gap = [[CSNativeListPageGap alloc] initWithFrame:CGRectMake(0, 0, table.bounds.size.width, height)];
    gap.section = section; gap.footer = footer; gap.userInteractionEnabled = NO;
    [page.gaps addObject:gap];
    CSNativeListPaintGap(gap, page, config);
    return gap;
}

static void CSNativeListRestoreChrome(CSNativeListPage *page) {
    if (!page.savedChrome) return;
    page.savedChrome = NO;
    UITableView *table = page.table;
    if ([table.backgroundColor isEqual:page.canvas]) table.backgroundColor = page.tableColor;
    if ([page.backing.backgroundColor isEqual:page.canvas]) page.backing.backgroundColor = page.backColor;
    if (!table.showsVerticalScrollIndicator) table.showsVerticalScrollIndicator = page.indicator;
    if (page.kind != CSListCornerPageSession) {
        id<CSNativeListTableChrome> native = (id)table;
        if ([native respondsToSelector:@selector(isHideExtraFooterLine)] &&
            [native respondsToSelector:@selector(drawFooterLine:)] && native.isHideExtraFooterLine && !page.hideLine)
            [native drawFooterLine:YES];
    }
    if (page.kind == CSListCornerPageContacts) {
        if ([table.sectionIndexBackgroundColor isEqual:UIColor.clearColor]) table.sectionIndexBackgroundColor = page.indexColor;
        if ([table.sectionIndexTrackingBackgroundColor isEqual:UIColor.clearColor]) table.sectionIndexTrackingBackgroundColor = page.trackingColor;
        if (table.sectionHeaderHeight == 0) table.sectionHeaderHeight = page.headerHeight;
        if (table.sectionFooterHeight == 0) table.sectionFooterHeight = page.footerHeight;
    }
    page.canvas = nil; page.backing = nil;
}

static void CSNativeListChrome(CSNativeListPage *page, CSListCornerSnapshot *config) {
    UITableView *table = page.table;
    UIUserInterfaceStyle style = table.traitCollection.userInterfaceStyle;
    UIColor *canvas = CSListCornerCanvasColorForStyle(style);
    if (!config.enabled) {
        CSNativeListRestoreChrome(page);
        return;
    }
    id<CSNativeListTableChrome> native = (id)table;
    BOOL fresh = !page.savedChrome;
    if (fresh || ![table.backgroundColor isEqual:page.canvas]) page.tableColor = table.backgroundColor;
    UIView *back = table.backgroundView;
    if (page.backing && back != page.backing && [page.backing.backgroundColor isEqual:page.canvas])
        page.backing.backgroundColor = page.backColor;
    if (fresh || back != page.backing || ![back.backgroundColor isEqual:page.canvas]) page.backColor = back.backgroundColor;
    page.backing = back; page.canvas = canvas;
    if (fresh || table.showsVerticalScrollIndicator) page.indicator = table.showsVerticalScrollIndicator;
    page.savedChrome = YES;
    CSNativeListPaint(table, canvas); CSNativeListPaint(back, canvas);
    if (table.showsVerticalScrollIndicator) table.showsVerticalScrollIndicator = NO;
    if (page.kind == CSListCornerPageSession) return;
    if ([native respondsToSelector:@selector(isHideExtraFooterLine)] && [native respondsToSelector:@selector(drawFooterLine:)]) {
        BOOL hidden = native.isHideExtraFooterLine;
        if (fresh || !hidden) page.hideLine = hidden;
        if (!hidden) [native drawFooterLine:NO];
    }
    if (page.kind == CSListCornerPageContacts) {
        UIColor *clear = UIColor.clearColor;
        if (fresh || ![table.sectionIndexBackgroundColor isEqual:clear]) page.indexColor = table.sectionIndexBackgroundColor;
        if (fresh || ![table.sectionIndexTrackingBackgroundColor isEqual:clear]) page.trackingColor = table.sectionIndexTrackingBackgroundColor;
        if (fresh || table.sectionHeaderHeight != 0) page.headerHeight = table.sectionHeaderHeight;
        if (fresh || table.sectionFooterHeight != 0) page.footerHeight = table.sectionFooterHeight;
        if (![table.sectionIndexBackgroundColor isEqual:clear]) table.sectionIndexBackgroundColor = clear;
        if (![table.sectionIndexTrackingBackgroundColor isEqual:clear]) table.sectionIndexTrackingBackgroundColor = clear;
        if (table.sectionHeaderHeight != 0) table.sectionHeaderHeight = 0;
        if (table.sectionFooterHeight != 0) table.sectionFooterHeight = 0;
    }
}

static void CSNativeListRefresh(CSNativeListPage *page, BOOL force) {
    if (!page || page.busy || page.inactive || !CSNativeListOwns(page)) return;
    page.busy = YES;
    @try {
        CSListCornerSnapshot *config = CSListCornerConfiguration.sharedConfiguration.snapshot;
        CSNativeListChrome(page, config);
        if (page.kind == CSListCornerPageMore) CSNativeListProfileHeader(page);
        if (page.kind == CSListCornerPageContacts && config.enabled) CSListCornerContactsDecorateCountFooter(page.owner);
        UIUserInterfaceStyle style = page.table.traitCollection.userInterfaceStyle;
        BOOL changed = page.snapshot != config || page.style != style;
        if (!config.enabled) page.sessionRowsPending = NO;
        BOOL resumeSessionRows = page.sessionRowsPending && page.table.window && !CSNativeListTableIsUpdating(page);
        if (!changed && !force && !page.refreshPending && !resumeSessionRows) return;
        BOOL enabling = page.snapshot && !page.snapshot.enabled && config.enabled;
        if (page.kind == CSListCornerPageContacts && page.snapshot.enabled && !config.enabled) {
            CSListCornerContactsRestoreSurfaces(page.table);
        }
        page.snapshot = config; page.style = style; page.refreshPending = NO;
        for (CSNativeListPageGap *gap in page.gaps.allObjects) {
            UITableView *attached = CSListCornerTableForView(gap);
            if (!attached || attached == page.table) CSNativeListPaintGap(gap, page, config);
        }
        for (UITableViewCell *cell in page.cells.allObjects) {
            CSNativeListPageRow *row = objc_getAssociatedObject(cell, &RowKey);
            if (row.page != page) continue;
            if (!config.enabled) { CSNativeListUnbind(cell, row); continue; }
            if (!row.displayed || CSListCornerTableForView(cell) != page.table) continue;
            CSListCornerNativeRepairCell(cell);
            if (page.kind == CSListCornerPageMore) CSNativeListProfileRow(page, cell, row);
            if (force) [CSListCornerNativeCardSurface(cell) setNeedsDisplay];
        }
        // The session table may deliver rows before its window is attached.
        // Keep the appearance repair pending until those mounted rows can be read.
        if (config.enabled && page.table.window && (enabling || resumeSessionRows)) {
            BOOL resumingSession = page.kind == CSListCornerPageSession;
            page.sessionRowsPending = NO;
            NSArray *cells = resumingSession ? CSSessionTableAttachedCells(page.table) : page.table.visibleCells;
            CSGroupWithDisplayIndices(page.table, ^{
                for (UITableViewCell *cell in cells) {
                    CSNativeListPageRow *existing = objc_getAssociatedObject(cell, &RowKey);
                    if (existing.page == page && existing.displayed) continue;
                    NSIndexPath *path = [page.table indexPathForCell:cell];
                    CSNativeListPageRow *row = CSNativeListBind(page, cell, path);
                    if (row) {
                        row.displayed = YES; CSListCornerNativeFinishCell(cell);
                        if (page.kind == CSListCornerPageMore) CSNativeListProfileRow(page, cell, row);
                    }
                }
            });
        }
        if (page.kind == CSListCornerPageContacts && config.enabled) {
            CSListCornerContactsRefreshSections(page.table);
        }
    } @finally { page.busy = NO; }
}

static BOOL CSNativeListTableIsUpdating(CSNativeListPage *page) {
    if (page.table.hasUncommittedUpdates) return YES;
    CSGroupListAdapter *adapter = page.kind == CSListCornerPageSession ? [CSGroupListAdapter adapterForTable:page.table] : nil;
    return adapter.changeDepth != 0 || adapter.sessionLayoutHeld;
}

static void CSNativeListRecheckRows(CSNativeListPage *page) {
    if (page.appliedRevision == page.revision || CSNativeListTableIsUpdating(page)) return;
    UITableView *table = page.table;
    CSGroupWithDisplayIndices(table, ^{
        for (UITableViewCell *cell in page.cells.allObjects) {
            CSNativeListPageRow *row = objc_getAssociatedObject(cell, &RowKey);
            if (row.page != page || !row.displayed || CSListCornerTableForView(cell) != table) continue;
            NSIndexPath *path = [table indexPathForCell:cell];
            BOOL first = NO, last = NO;
            if (!path || !CSNativeListRole(page, path, &first, &last)) {
                CSNativeListUnbind(cell, row);
                continue;
            }
            row.path = path;
            if (row.first == first && row.last == last) continue;
            row.first = first; row.last = last;
            CSListCornerNativeBindCell(cell, table, page.kind, first, last);
            CSListCornerNativeFinishCell(cell);
            if (page.kind == CSListCornerPageMore) CSNativeListProfileRow(page, cell, row);
        }
    });
    page.appliedRevision = page.revision;
}

// A layout can schedule reconsideration after UIKit returns to the main loop.
// Never start an update transaction from inside a layout or height query.
static void CSNativeListRemeasure(CSNativeListPage *page) {
    if (!page || page.inactive || page.busy || !page.table.window || !CSNativeListOwns(page)) return;
    CSListCornerSnapshot *config = CSListCornerConfiguration.sharedConfiguration.snapshot;
    page.spacingPending = page.spacingEnabled != config.enabled || (page.kind == CSListCornerPageSession && config.enabled &&
        (page.pinnedGap != config.pinnedGap || page.normalGap != config.normalGap));
    if (!page.spacingPending || CSNativeListTableIsUpdating(page)) return;
    if (page.kind == CSListCornerPageSession) {
        CSGroupListAdapter *adapter = [CSGroupListAdapter adapterForTable:page.table];
        if (adapter.active && !adapter.usesNativeSessionModel) return;
    }
    UITableView *table = page.table;
    page.remeasuring = YES;
    @try {
        [UIView performWithoutAnimation:^{ [table beginUpdates]; [table endUpdates]; }];
        page.spacingEnabled = config.enabled; page.pinnedGap = config.pinnedGap; page.normalGap = config.normalGap;
        page.spacingPending = NO;
    } @finally { page.remeasuring = NO; }
}

static void CSNativeListQueueUpdate(CSNativeListPage *page) {
    if (!page || page.updateQueued || page.remeasuring || page.inactive || !page.table.window) return;
    page.updateQueued = YES;
    __weak CSNativeListPage *weakPage = page;
    dispatch_async(dispatch_get_main_queue(), ^{
        CSNativeListPage *page = weakPage;
        page.updateQueued = NO;
        if (!page || page.inactive || !CSNativeListOwns(page) || !page.table.window) return;
        if (page.refreshPending) CSNativeListRefresh(page, NO);
        CSNativeListRemeasure(page);
        if (CSListCornerConfiguration.sharedConfiguration.snapshot.enabled) CSNativeListRecheckRows(page);
        else page.appliedRevision = page.revision;
    });
}

@implementation CSNativeListPage
- (void)observeEvents {
    for (NSString *name in @[UIApplicationWillResignActiveNotification, UIApplicationDidEnterBackgroundNotification,
                             UIApplicationWillEnterForegroundNotification, UIApplicationDidBecomeActiveNotification,
                             UISceneWillDeactivateNotification, UISceneDidEnterBackgroundNotification,
                             UISceneWillEnterForegroundNotification, UISceneDidActivateNotification]) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(activity:) name:name object:nil];
    }
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(settings:) name:NSUserDefaultsDidChangeNotification object:NSUserDefaults.standardUserDefaults];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)activity:(NSNotification *)note {
    if (!NSThread.isMainThread || !CSNativeListOwns(self)) return;
    NSString *name = note.name;
    BOOL scene = [name isEqual:UISceneWillDeactivateNotification] || [name isEqual:UISceneDidEnterBackgroundNotification] ||
                 [name isEqual:UISceneWillEnterForegroundNotification] || [name isEqual:UISceneDidActivateNotification];
    if (scene && (!note.object || note.object != self.table.window.windowScene)) return;
    BOOL leaving = [name isEqual:UIApplicationWillResignActiveNotification] || [name isEqual:UIApplicationDidEnterBackgroundNotification] ||
                   [name isEqual:UISceneWillDeactivateNotification] || [name isEqual:UISceneDidEnterBackgroundNotification];
    if (leaving) {
        self.inactive = YES;
        if (self.kind == CSListCornerPageSession) CSListCornerNativeSuspendTable(self.table, YES);
        return;
    }
    if (self.kind == CSListCornerPageSession) {
        if ([name isEqual:UIApplicationWillEnterForegroundNotification] || [name isEqual:UISceneWillEnterForegroundNotification]) return;
        self.inactive = NO;
        self.refreshPending = YES;
        CSListCornerNativeSuspendTable(self.table, NO);
        CSNativeListQueueUpdate(self);
        return;
    }
    BOOL returning = self.inactive;
    self.inactive = NO; self.refreshPending = YES;
    if (!self.table.window) return;
    if (returning) CSNativeListRefresh(self, YES);
    if (self.spacingPending || self.appliedRevision != self.revision) CSNativeListQueueUpdate(self);
    self.refreshPending = YES; // Native observers may repaint after this notification.
    [self.table setNeedsDisplay]; [self.table.backgroundView setNeedsDisplay]; [self.table setNeedsLayout];
}
- (void)settings:(NSNotification *)note {
    // Let configuration's defaults observer invalidate its snapshot first.
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self settings:note]; }); return; }
    if (self.defaultsPending) return;
    self.defaultsPending = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        self.defaultsPending = NO;
        if (!CSNativeListOwns(self)) return;
        CSListCornerSnapshot *config = CSListCornerConfiguration.sharedConfiguration.snapshot;
        if (self.inactive && !config.enabled) {
            // A suspended page still owns its rows, but cannot run its normal refresh yet.
            for (UITableViewCell *cell in self.cells.allObjects) {
                CSNativeListPageRow *row = objc_getAssociatedObject(cell, &RowKey);
                if (row.page == self) CSNativeListUnbind(cell, row);
            }
            return;
        }
        if (!self.table.window && config.enabled) return;
        if (self.snapshot != config || self.refreshPending || self.style != self.table.traitCollection.userInterfaceStyle)
            CSNativeListRefresh(self, NO);
        CSNativeListRemeasure(self);
    });
}
@end

static void CSNativeListDetach(CSNativeListPage *page) {
    if (!page) return;
    page.busy = YES;
    for (UITableViewCell *cell in page.cells.allObjects) {
        CSNativeListPageRow *row = objc_getAssociatedObject(cell, &RowKey);
        if (row.page == page) CSNativeListUnbind(cell, row);
    }
    CSNativeListRestoreProfile(page.profileHeader);
    if (page.kind == CSListCornerPageContacts && page.table) CSListCornerContactsRestoreSurfaces(page.table);
    CSNativeListRestoreChrome(page);
    if (page.kind == CSListCornerPageSession && page.table) CSListCornerNativeSuspendTable(page.table, NO);
    [NSNotificationCenter.defaultCenter removeObserver:page];
    if (objc_getAssociatedObject(page.table, &TableKey) == page) objc_setAssociatedObject(page.table, &TableKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (objc_getAssociatedObject(page.manager, &SourceKey) == page) objc_setAssociatedObject(page.manager, &SourceKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (objc_getAssociatedObject(page.owner, &SourceKey) == page) objc_setAssociatedObject(page.owner, &SourceKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static CSNativeListPage *CSNativeListRegister(id owner, CSListCornerPage kind) {
    if (!NSThread.isMainThread) return nil;
    UITableView *table = CSListCornerOwnedTable(owner, kind);
    id manager = nil;
    if (kind == CSListCornerPageMore) {
        manager = CSNativeListObjectIvar(owner, "m_tableViewMgr");
        UITableView *managed = CSNativeListObjectIvar(manager, "_tableView");
        BOOL verified = [owner isKindOfClass:NSClassFromString(@"MoreViewController")] &&
                        [manager isKindOfClass:NSClassFromString(@"WCTableViewManager")] && [managed isKindOfClass:UITableView.class];
        table = verified && (!table || table == managed) ? managed : nil;
    }
    CSNativeListPage *page = objc_getAssociatedObject(owner, &SourceKey);
    if (page && page.table == table && page.manager == manager && table) return page;
    CSNativeListDetach(page);
    if (!table) return nil;
    CSNativeListDetach(objc_getAssociatedObject(table, &TableKey));
    page = [CSNativeListPage new]; page.owner = owner; page.table = table; page.manager = manager; page.kind = kind;
    page.cells = NSHashTable.weakObjectsHashTable; page.gaps = NSHashTable.weakObjectsHashTable;
    page.rowCounts = [NSMutableDictionary dictionary];
    if (kind == CSListCornerPageMore) page.profileRows = NSMapTable.weakToWeakObjectsMapTable;
    CSListCornerSnapshot *config = CSListCornerConfiguration.sharedConfiguration.snapshot;
    page.snapshot = config; page.style = table.traitCollection.userInterfaceStyle; page.refreshPending = YES;
    if (kind == CSListCornerPageSession && UIApplication.sharedApplication.applicationState != UIApplicationStateActive) {
        page.inactive = YES;
        page.sessionRowsPending = YES;
        CSListCornerNativeSuspendTable(table, YES);
    }
    page.spacingEnabled = config.enabled && !page.inactive; page.pinnedGap = config.pinnedGap; page.normalGap = config.normalGap;
    objc_setAssociatedObject(table, &TableKey, page, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(owner, &SourceKey, page, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (manager) objc_setAssociatedObject(manager, &SourceKey, page, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (kind == CSListCornerPageContacts) CSListCornerContactsTrackSurfaces(table);
    [page observeEvents];
    return page;
}

void CSListCornerNativeVisitPage(id owner, CSListCornerPage kind) { CSNativeListRefresh(CSNativeListRegister(owner, kind), NO); }
void CSListCornerNativePageAppeared(id owner, CSListCornerPage kind) {
    CSNativeListPage *page = CSNativeListRegister(owner, kind);
    if (page && kind == CSListCornerPageSession) {
        page.sessionRowsPending = YES;
        [UIView performWithoutAnimation:^{ CSNativeListRefresh(page, NO); }];
    } else {
        CSNativeListRefresh(page, NO);
    }
    CSNativeListQueueUpdate(page);
}
void CSListCornerNativeTableAttached(UITableView *table) {
    if (!NSThread.isMainThread || !table.window) return;
    CSNativeListPage *page = objc_getAssociatedObject(table, &TableKey);
    if (!page || page.kind != CSListCornerPageSession || !page.sessionRowsPending) return;
    if (CSNativeListTableIsUpdating(page)) return;
    [UIView performWithoutAnimation:^{ CSNativeListRefresh(page, NO); }];
}
void CSListCornerNativeTableLayout(UITableView *table) {
    CSNativeListPage *page = objc_getAssociatedObject(table, &TableKey);
    if (!page || !NSThread.isMainThread) return;
    CSNativeListRefresh(page, NO);
    if (page.spacingPending || page.appliedRevision != page.revision) CSNativeListQueueUpdate(page);
}
BOOL CSListCornerNativeObservesUpdates(UITableView *table) {
    return NSThread.isMainThread && objc_getAssociatedObject(table, &TableKey) != nil;
}
void CSListCornerNativeTableDidCommitUpdates(UITableView *table) {
    CSNativeListPage *page = objc_getAssociatedObject(table, &TableKey);
    if (!page || !NSThread.isMainThread || page.remeasuring || !CSNativeListOwns(page)) return;
    page.revision++;
    CSNativeListQueueUpdate(page);
}
void CSListCornerNativeTablePaint(UITableView *table) {
    CSNativeListPage *page = objc_getAssociatedObject(table, &TableKey);
    if (!page || !NSThread.isMainThread || page.busy || page.inactive || !CSNativeListOwns(page)) return;
    page.busy = YES;
    @try {
        CSListCornerSnapshot *config = CSListCornerConfiguration.sharedConfiguration.snapshot;
        CSNativeListChrome(page, config);
    } @finally { page.busy = NO; }
}
void CSListCornerNativeContactsCount(id owner, UITableView *table) {
    CSNativeListPage *page = CSNativeListRegister(owner, CSListCornerPageContacts);
    if (table && page.table == table) CSListCornerContactsDecorateCountFooter(owner);
}
void CSListCornerNativeInstalledProfileHeader(id owner, UIView *header) {
    CSNativeListPage *page = CSNativeListRegister(owner, CSListCornerPageMore);
    if (!page) return;
    UIView *container = page.table.tableHeaderView;
    if (page.profileHeader != header || page.profileContainer != container) CSNativeListRestoreProfile(page.profileHeader);
    page.profileHeader = nil; page.profileContainer = nil;
    if (container && [header isKindOfClass:UIView.class] && (header == container || CSNativeListProfileOwnsField(container, header))) {
        page.profileHeader = header; page.profileContainer = container;
        CSNativeListProfileHeader(page);
    }
}
void CSListCornerNativeMadeProfileRow(id owner, UITableViewCell *cell, id info) {
    CSNativeListPage *page = CSNativeListRegister(owner, CSListCornerPageMore);
    if (!page || ![cell isKindOfClass:UITableViewCell.class] || ![info respondsToSelector:@selector(userInfo)]) return;
    if (delivery && delivery->page != page) return;
    UITableView *attached = CSListCornerTableForView(cell);
    if (attached && attached != page.table) return;
    UIView *view = [(id<CSNativeListProfileInfo>)info userInfo];
    if (![view isKindOfClass:UIView.class] || view.superview != cell.contentView) return;
    (void)CSNativeListProfileFields(view, owner);
    CSNativeListPageRow *row = CSNativeListRow(page, cell);
    if (row.profile != view && row.profile.superview == cell.contentView) CSNativeListRestoreProfile(row.profile);
    row.profile = view;
    [page.profileRows setObject:view forKey:cell];
    if (delivery && delivery->page == page) delivery->profileCell = cell;
}

void CSListCornerNativeReapplyProfile(id owner) {
    if (!NSThread.isMainThread) return;
    CSNativeListPage *page = objc_getAssociatedObject(owner, &SourceKey);
    if (page.kind != CSListCornerPageMore || page.owner != owner || !CSNativeListOwns(page)) return;
    CSNativeListProfileHeader(page);
    for (UITableViewCell *cell in page.profileRows) {
        CSNativeListPageRow *row = objc_getAssociatedObject(cell, &RowKey);
        if (row.page == page && row.displayed && CSListCornerTableForView(cell) == page.table) {
            CSNativeListProfileRow(page, cell, row);
        }
    }
}
