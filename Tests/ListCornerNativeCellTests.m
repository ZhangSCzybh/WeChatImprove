#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <math.h>
#import <stdio.h>
#import <string.h>
#import "CSListCornerConfiguration.h"
#import "CSListCornerSectionPolicy.h"
#import "CSListCornerNativeCells.h"
#import "CSSessionTableSurface.h"

static NSUInteger checks, failures;
static const char *scenario;
static void Check(BOOL condition, const char *description) {
    checks++;
    if (!condition) {
        fprintf(stderr, "FAIL [%s] %s\n", scenario, description);
        failures++;
    }
}
static BOOL Near(CGFloat actual, CGFloat expected) { return fabs(actual - expected) < .001; }

@interface MemoryDefaults : NSObject <CSListCornerDefaults>
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *values;
@end
@implementation MemoryDefaults
- (instancetype)init {
    if ((self = [super init])) _values = [NSMutableDictionary dictionary];
    return self;
}
- (id)objectForKey:(NSString *)key { return self.values[key]; }
- (BOOL)boolForKey:(NSString *)key { return self.values[key].boolValue; }
- (void)setFloat:(float)value forKey:(NSString *)key { self.values[key] = @(value); }
- (void)setBool:(BOOL)value forKey:(NSString *)key { self.values[key] = @(value); }
- (BOOL)synchronize { return YES; }
@end

@interface CountingConfiguration : CSListCornerConfiguration
@property(nonatomic) NSUInteger snapshotReads;
@end
@implementation CountingConfiguration
- (CSListCornerSnapshot *)snapshot {
    self.snapshotReads++;
    return [super snapshot];
}
@end
static CountingConfiguration *config;
static id FixtureConfiguration(id self, SEL cmd) { return config; }

static UIColor *SetAppearance(CGFloat left, CGFloat right, CGFloat radius, CGFloat red) {
    UIColor *paint = [UIColor colorWithRed:red green:.375 blue:.625 alpha:1];
    [config saveEnabled:YES];
    [config saveNumber:left forKey:kListLeftMarginKey];
    [config saveNumber:right forKey:kListRightMarginKey];
    [config saveNumber:radius forKey:kListCornerRadiusKey];
    [config saveColor:paint forRole:CSListCornerColorCard style:UIUserInterfaceStyleLight];
    return paint;
}

@interface FindFriendEntryViewController : UIViewController { @public __weak UITableView *m_tableView; }
@end
@implementation FindFriendEntryViewController @end
@interface MoreViewController : UIViewController { @public __weak UITableView *_frontTableView; }
@end
@implementation MoreViewController @end
@interface NewMainFrameViewController : UIViewController { @public __weak UITableView *m_tableView; }
@end
@implementation NewMainFrameViewController @end
@interface ContactsViewController : UIViewController { @public __weak UITableView *m_tableView; }
@end
@implementation ContactsViewController @end

static UITableView *Table(CSListCornerPage page) {
    UITableView *table = [[UITableView alloc] initWithFrame:CGRectMake(0, 0, 390, 620)];
    table.traitCollection.userInterfaceStyle = UIUserInterfaceStyleLight;
    table.throwsOnQuery = YES;
    if (page == CSListCornerPageDiscover) {
        FindFriendEntryViewController *owner = [FindFriendEntryViewController new];
        owner->m_tableView = table;
        table.responder = owner;
    } else if (page == CSListCornerPageMore) {
        MoreViewController *owner = [MoreViewController new];
        owner->_frontTableView = table;
        table.responder = owner;
    } else if (page == CSListCornerPageSession) {
        NewMainFrameViewController *owner = [NewMainFrameViewController new];
        owner->m_tableView = table;
        table.responder = owner;
    } else if (page == CSListCornerPageContacts) {
        ContactsViewController *owner = [ContactsViewController new];
        owner->m_tableView = table;
        table.responder = owner;
    } else {
        table.responder = [UIViewController new];
    }
    return table;
}

static CGRect InsetRect(CGRect bounds, UIEdgeInsets insets) {
    return CGRectMake(bounds.origin.x + insets.left, bounds.origin.y + insets.top,
                      bounds.size.width - insets.left - insets.right,
                      bounds.size.height - insets.top - insets.bottom);
}

@interface NativeSurface : UIView
- (void)applySmoothRadius:(CGFloat)radius corners:(NSUInteger)corners;
@end
@implementation NativeSurface
- (void)applySmoothRadius:(CGFloat)radius corners:(NSUInteger)corners {
    if (radius == 0) { self.layer.mask = nil; return; }
    CAShapeLayer *mask = [CAShapeLayer layer];
    mask.frame = self.bounds;
    mask.path = [UIBezierPath bezierPathWithRoundedRect:self.bounds byRoundingCorners:corners
                                            cornerRadii:CGSizeMake(radius, radius)].CGPath;
    self.layer.mask = mask;
}
@end

// This host fixture implements the native MMTableViewCell card capability.
@interface MMTableViewCell : UITableViewCell
@property(nonatomic) UIEdgeInsets contentViewInsets, selectedBackgroundViewInsets;
@property(nonatomic, strong) UIView *redesignCardView, *redesignSeparatorView, *redesignSelectedBackgroundView;
@property(nonatomic) BOOL hasRedesignCardConfiguration, redesignShowsSeparator, usesContentViewAccessoryLayout;
@property(nonatomic) CGFloat redesignCardHorizontalInset, redesignSeparatorLeadingInset;
@property(nonatomic) NSUInteger redesignCardCorners;
@property(nonatomic) NSUInteger configureCalls, layoutCalls, separatorEdges;
@property(nonatomic) UIEdgeInsets separatorTop, separatorBottom;
@property(nonatomic, strong) UIColor *separatorColor;
@property(nonatomic) CSListCornerNativeArguments lastRequest;
@property(nonatomic, strong) UIColor *configuredColor;
@property(nonatomic) UIEdgeInsets contentInsetsAtLayout, selectionInsetsAtLayout;
- (void)configureRedesignCardWithHorizontalInset:(CGFloat)horizontalInset
                                      isFirstRow:(BOOL)first isLastRow:(BOOL)last
                                  showsSeparator:(BOOL)showsSeparator
                           separatorLeadingInset:(CGFloat)separatorLeadingInset
                                 backgroundColor:(UIColor *)backgroundColor;
- (void)setCustomSeparatorLineEdges:(NSUInteger)edges topInset:(UIEdgeInsets)top bottomInset:(UIEdgeInsets)bottom separatorColor:(UIColor *)color;
- (void)replaceNativeTree;
- (void)replaceSelection;
- (void)layoutContentViewPreservingSystemInsets;
- (void)layoutRedesignCardSubviews;
- (void)layoutRedesignSelectionBackground;
@end

@implementation MMTableViewCell
- (void)configureRedesignCardWithHorizontalInset:(CGFloat)horizontalInset
                                      isFirstRow:(BOOL)first isLastRow:(BOOL)last
                                  showsSeparator:(BOOL)showsSeparator
                           separatorLeadingInset:(CGFloat)separatorLeadingInset
                                 backgroundColor:(UIColor *)backgroundColor {
    self.configureCalls++;
    self.lastRequest = (CSListCornerNativeArguments){.inset = horizontalInset, .leading = separatorLeadingInset,
                                                .first = first, .last = last, .separator = showsSeparator};
    self.configuredColor = backgroundColor;
    self.hasRedesignCardConfiguration = YES;
    self.redesignCardHorizontalInset = horizontalInset;
    self.redesignCardCorners = (first ? UIRectCornerTopLeft | UIRectCornerTopRight : 0) |
                              (last ? UIRectCornerBottomLeft | UIRectCornerBottomRight : 0);
    self.redesignShowsSeparator = showsSeparator;
    self.redesignSeparatorView.hidden = !showsSeparator;
    self.redesignSeparatorLeadingInset = separatorLeadingInset;
    self.redesignCardView.backgroundColor = backgroundColor;
    // The original assigns (0, inset, 0, inset), copies it to selection, and
    // lays out content. It knows only the scalar passed in the message.
    self.usesContentViewAccessoryLayout = YES;
    self.contentViewInsets = UIEdgeInsetsMake(0, horizontalInset, 0, horizontalInset);
    self.selectedBackgroundViewInsets = self.contentViewInsets;
    [self layoutContentViewPreservingSystemInsets];
    [self layoutRedesignCardSubviews];
    [self layoutRedesignSelectionBackground];
}
- (void)replaceSelection {
    if (self.redesignSelectedBackgroundView != self.selectedBackgroundView)
        [self.redesignSelectedBackgroundView removeFromSuperview];
    UIView *selection = [[NativeSurface alloc] initWithFrame:self.bounds];
    selection.backgroundColor = [UIColor colorWithRed:.25 green:.25 blue:.25 alpha:1];
    self.selectedBackgroundView = selection;
    self.redesignSelectedBackgroundView = selection;
}
- (void)setCustomSeparatorLineEdges:(NSUInteger)edges topInset:(UIEdgeInsets)top bottomInset:(UIEdgeInsets)bottom separatorColor:(UIColor *)color {
    self.separatorEdges = CSListCornerNativeSeparatorEdges(self, edges, top, bottom, color);
    self.separatorTop = top;
    self.separatorBottom = bottom;
    self.separatorColor = color;
}
- (void)replaceNativeTree {
    [self.redesignCardView removeFromSuperview];
    [self.redesignSeparatorView removeFromSuperview];
    [m_subContentView removeFromSuperview];
    UIView *content = [[UIView alloc] initWithFrame:self.contentView.bounds];
    [self.contentView addSubview:content];
    m_subContentView = content;
    self.backgroundView = [UIView new];
    self.redesignCardView = [[NativeSurface alloc] initWithFrame:self.bounds];
    self.redesignCardView.backgroundColor = UIColor.blackColor;
    [self.backgroundView addSubview:self.redesignCardView];
    self.redesignSeparatorView = [[UIView alloc] initWithFrame:CGRectMake(0, 63, 390, 1)];
    [self.backgroundView addSubview:self.redesignSeparatorView];
    [self replaceSelection];
}
- (void)layoutContentViewPreservingSystemInsets {
    self.contentView.frame = InsetRect(self.bounds, self.contentViewInsets);
    m_subContentView.frame = self.contentView.bounds;
}
- (void)layoutRedesignCardSubviews {
    self.redesignCardView.frame = CGRectInset(self.bounds, self.redesignCardHorizontalInset, 0);
    self.redesignSeparatorView.hidden = !self.redesignShowsSeparator;
    [(NativeSurface *)self.redesignCardView applySmoothRadius:12 corners:self.redesignCardCorners];
}
- (void)layoutRedesignSelectionBackground {
    self.redesignSelectedBackgroundView.frame = InsetRect(self.bounds, self.selectedBackgroundViewInsets);
    [(NativeSurface *)self.redesignSelectedBackgroundView applySmoothRadius:12 corners:self.redesignCardCorners];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.layoutCalls++;
    // Sample at entry. A correction by Finish cannot satisfy these observations.
    self.contentInsetsAtLayout = self.contentViewInsets;
    self.selectionInsetsAtLayout = self.selectedBackgroundViewInsets;
    [self layoutContentViewPreservingSystemInsets];
    [self layoutRedesignCardSubviews];
    [self layoutRedesignSelectionBackground];
}
@end

@interface NewMainFrameCell : MMTableViewCell { @public UIView *m_itemView; }
@end
@implementation NewMainFrameCell @end
@interface NewContactsItemCell : MMTableViewCell
@property(nonatomic, strong) UIView *contactsItemView;
@end
@implementation NewContactsItemCell @end

static UITableViewCell *Attach(Class cls, UITableView *table) {
    UITableViewCell *cell = [[cls alloc] initWithFrame:CGRectMake(0, 90, table.bounds.size.width, 64)];
    cell.contentView.frame = cell.bounds;
    cell.traitCollection.userInterfaceStyle = UIUserInterfaceStyleLight;
    cell.contentView.traitCollection.userInterfaceStyle = UIUserInterfaceStyleLight;
    [table addSubview:cell];
    if ([cell isKindOfClass:MMTableViewCell.class]) {
        MMTableViewCell *native = (MMTableViewCell *)cell;
        native.contentViewInsets = UIEdgeInsetsMake(0, 3, 0, 5);
        native.selectedBackgroundViewInsets = UIEdgeInsetsMake(0, 2, 0, 4);
        [native replaceNativeTree];
    }
    return cell;
}

static NSUInteger ViewCount(UIView *view) {
    NSUInteger count = 1;
    for (UIView *child in view.subviews) count += ViewCount(child);
    return count;
}

static void CheckNoTableWork(UITableView *table) {
    Check(table.queries == 0 && table.visibleCellReads == 0 && table.reloads == 0 &&
          table.begins == 0 && table.ends == 0, "row callbacks leave table data and update state alone");
}

// Express the visible mask in cell coordinates. Selection may have an inset
// frame or a full-width frame with an inset CAShapeLayer mask.
static CAShapeLayer *Shape(UIView *view) {
    return [view.layer.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)view.layer.mask : nil;
}
static CGRect PaintRect(UIView *view, UITableViewCell *cell) {
    CGRect bounds = view.bounds;
    CAShapeLayer *mask = Shape(view);
    if (mask.path) {
        CGRect path = CGPathGetPathBoundingBox(mask.path);
        path = CGRectOffset(path, mask.frame.origin.x - mask.bounds.origin.x,
                            mask.frame.origin.y - mask.bounds.origin.y);
        bounds = CGRectIntersection(path, bounds);
    }
    return [view convertRect:bounds toView:cell];
}
static void CheckSurface(UIView *view, UITableViewCell *cell, CGFloat left, CGFloat right,
                         CGFloat radius, BOOL first, BOOL last) {
    Check(view && [view isDescendantOfView:cell], "surface is attached to this cell");
    if (!view) return;
    CGRect rect = PaintRect(view, cell);
    CGRect expected = InsetRect(cell.bounds, UIEdgeInsetsMake(0, left, 0, right));
    Check(CGRectEqualToRect(rect, expected), "painted frame has the configured left and right edges");
    CACornerMask top = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    CACornerMask bottom = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    CAShapeLayer *mask = Shape(view);
    if (!mask.path) {
        CACornerMask rounded = view.layer.cornerRadius > 0 ? view.layer.maskedCorners & (top | bottom) : 0;
        Check(rounded == ((first ? top : 0) | (last ? bottom : 0)), "rounded layer corners match the bound row role");
        if (first || last) Check(Near(view.layer.cornerRadius, radius) && view.layer.masksToBounds,
                                 "layer clips to the configured corner radius");
        return;
    }
    CGRect bounds = CGPathGetPathBoundingBox(mask.path);
    for (NSUInteger corner = 0; corner < 4; corner++) {
        BOOL atLeft = !(corner & 1), atTop = corner < 2;
        CGFloat x = atLeft ? CGRectGetMinX(bounds) : CGRectGetMaxX(bounds);
        CGFloat y = atTop ? CGRectGetMinY(bounds) + .01 : CGRectGetMaxY(bounds) - .01;
        CGFloat direction = atLeft ? 1 : -1;
        BOOL rounded = atTop ? first : last;
        // Just below the top (or above the bottom), the straight edge starts at the radius.
        CGPoint before = CGPointMake(x + direction * (rounded ? radius - 2 : 1), y);
        CGPoint after = CGPointMake(x + direction * (radius + 2), y);
        Check(CGPathContainsPoint(mask.path, NULL, before, NO) == !rounded &&
              CGPathContainsPoint(mask.path, NULL, after, NO), "mask has the row's expected corner and radius");
    }
}

static void CheckNativeResult(MMTableViewCell *cell, CGFloat left, CGFloat right,
                              CGFloat radius, BOOL first, BOOL last, UIColor *paint) {
    UIView *card = CSListCornerNativeCardSurface(cell);
    Check(card == cell.redesignCardView, "core returns the native card instance");
    Check([card.backgroundColor isEqual:paint], "native card uses the current snapshot color");
    Check(cell.lastRequest.first == first && cell.lastRequest.last == last, "native configure received first/last in order");
    Check(!cell.lastRequest.separator && Near(cell.lastRequest.leading, 0), "native configure suppresses the separator with zero leading inset");
    Check(cell.redesignSeparatorView.hidden || cell.redesignSeparatorView.alpha == 0, "native separator stays invisible");
    CheckSurface(card, cell, left, right, radius, first, last);
    CheckSurface(cell.redesignSelectedBackgroundView, cell, left, right, radius, first, last);
}

static void RepeatCallbacks(UITableViewCell *cell) {
    for (NSUInteger i = 0; i < 20; i++) {
        CSListCornerNativeFinishCell(cell);
        CSListCornerNativeRepairCell(cell);
    }
}

static void StableNative(MMTableViewCell *cell) {
    NSUInteger calls = cell.configureCalls, views = ViewCount(cell);
    UIView *card = CSListCornerNativeCardSurface(cell), *selection = cell.redesignSelectedBackgroundView;
    RepeatCallbacks(cell);
    Check(cell.configureCalls == calls, "stable Finish/Repair performs no further native configure");
    Check(ViewCount(cell) == views && CSListCornerNativeCardSurface(cell) == card &&
          cell.redesignSelectedBackgroundView == selection, "stable callbacks retain card/selection without growing the tree");
}

static BOOL NativeRequest(MMTableViewCell *cell, CSListCornerNativeArguments native, UIColor *nativeColor) {
    CSListCornerNativeArguments effective = native;
    UIColor *color = nativeColor;
    BOOL owned = CSListCornerNativeBeginNative(cell, &effective, &color);
    if (!owned) { effective = native; color = nativeColor; }
    @try {
        [cell configureRedesignCardWithHorizontalInset:effective.inset isFirstRow:effective.first isLastRow:effective.last
                                       showsSeparator:effective.separator separatorLeadingInset:effective.leading
                                      backgroundColor:color];
    } @finally {
        if (owned) CSListCornerNativeEndNative(cell);
    }
    return owned;
}

static void NativeLayoutTests(void) {
    scenario = "native ABI and pre-layout";
    SEL selector = @selector(configureRedesignCardWithHorizontalInset:isFirstRow:isLastRow:showsSeparator:separatorLeadingInset:backgroundColor:);
    NSMethodSignature *signature = [MMTableViewCell instanceMethodSignatureForSelector:selector];
    const char *types[] = {@encode(CGFloat), @encode(BOOL), @encode(BOOL), @encode(BOOL), @encode(CGFloat), @encode(id)};
    Check(signature.numberOfArguments == 8 && strcmp(signature.methodReturnType, @encode(void)) == 0,
          "configure is a six-argument void method");
    if (signature.numberOfArguments == 8) {
        for (NSUInteger i = 0; i < sizeof(types)/sizeof(types[0]); i++)
            Check(strcmp([signature getArgumentTypeAtIndex:i + 2], types[i]) == 0, "native configure argument encoding");
    }
    const CGFloat left = 10.25, right = 24.75, radius = 14.5;
    UIColor *paint = SetAppearance(left, right, radius, .25);
    UITableView *table = Table(CSListCornerPageDiscover);
    MMTableViewCell *cell = (id)Attach(MMTableViewCell.class, table);
    UIEdgeInsets initialContent = cell.contentViewInsets, initialSelection = cell.selectedBackgroundViewInsets;
    UIColor *highlight = cell.redesignSelectedBackgroundView.backgroundColor;
    CSListCornerNativeBindCell(cell, table, CSListCornerPageDiscover, YES, NO);
    // Bind carries the role. Drive the actual callback order independently of the core.
    [cell layoutSubviews];
    Check(cell.layoutCalls == 1, "the fixture observed the native layout entry");
    Check(Near(cell.contentInsetsAtLayout.left, left) && Near(cell.contentInsetsAtLayout.right, right),
          "native layout observed asymmetric content insets before Finish");
    Check(Near(cell.selectionInsetsAtLayout.left, left) && Near(cell.selectionInsetsAtLayout.right, right),
          "native layout observed asymmetric selection insets before Finish");
    CSListCornerNativeFinishCell(cell);
    Check(cell.configureCalls == 1, "first bind/finish configured this native row exactly once");
    Check(Near(cell.lastRequest.inset, (left + right) / 2) && [cell.configuredColor isEqual:paint],
          "recorded native CGFloat preserves card width and final argument carries snapshot paint");
    CheckNativeResult(cell, left, right, radius, YES, NO, paint);
    Check([cell.redesignSelectedBackgroundView.backgroundColor isEqual:highlight], "selection retains its native highlight color");
    StableNative(cell);

    scenario = "role and snapshot changes";
    for (NSUInteger role = 0; role < 4; role++) {
        BOOL first = (role & 1) != 0, last = (role & 2) != 0;
        CSListCornerNativeBindCell(cell, table, CSListCornerPageDiscover, first, last);
        CSListCornerNativeFinishCell(cell);
        CheckNativeResult(cell, left, right, radius, first, last, paint);
        StableNative(cell);
    }
    paint = SetAppearance(18.25, 18.25, 8, .75);
    CSListCornerNativeFinishCell(cell);
    Check(Near(cell.lastRequest.inset, 18.25), "symmetric fractional margin crosses the native scalar ABI");
    CheckNativeResult(cell, 18.25, 18.25, 8, YES, YES, paint);
    StableNative(cell);
    paint = SetAppearance(18.25, 18.25, 19, .875);
    CSListCornerNativeRepairCell(cell);
    CheckNativeResult(cell, 18.25, 18.25, 19, YES, YES, paint);
    StableNative(cell);
    // Flipping which side is larger catches implementations that silently use min/max on both sides.
    paint = SetAppearance(right, left, 18, .125);
    CSListCornerNativeFinishCell(cell);
    [cell layoutSubviews];
    CSListCornerNativeRepairCell(cell);
    Check(Near(cell.contentInsetsAtLayout.left, right) && Near(cell.contentInsetsAtLayout.right, left),
          "updated snapshot reaches native layout inputs");
    CheckNativeResult(cell, right, left, 18, YES, YES, paint);
    StableNative(cell);
    CheckNoTableWork(table);
    CSListCornerNativeResetCell(cell);
    Check(UIEdgeInsetsEqualToEdgeInsets(cell.contentViewInsets, initialContent) &&
          UIEdgeInsetsEqualToEdgeInsets(cell.selectedBackgroundViewInsets, initialSelection) &&
          !cell.usesContentViewAccessoryLayout, "reset without a prior native request restores the host inputs");
}

static void ReplacementAndReuseTests(void) {
    scenario = "native surface replacement";
    const CGFloat left = 12.25, right = 27.5, radius = 13;
    UIColor *paint = SetAppearance(left, right, radius, .625);
    UITableView *table = Table(CSListCornerPageMore);
    MMTableViewCell *cell = (id)Attach(MMTableViewCell.class, table);
    CSListCornerNativeBindCell(cell, table, CSListCornerPageMore, NO, YES);
    CSListCornerNativeFinishCell(cell);
    UIView *oldCard = cell.redesignCardView, *oldSelection = cell.redesignSelectedBackgroundView;
    [cell replaceNativeTree];
    CSListCornerNativeRepairCell(cell);
    Check(!oldCard.superview && !oldSelection.superview, "old native tree was detached by the host");
    CheckNativeResult(cell, left, right, radius, NO, YES, paint);
    // Keep the redesign selection attached and replace just UIKit's selection.
    UIView *redesign = cell.redesignSelectedBackgroundView;
    UIView *systemSelection = [[NativeSurface alloc] initWithFrame:cell.bounds];
    cell.selectedBackgroundView = systemSelection;
    [cell.backgroundView addSubview:redesign];
    NSUInteger beforeSelectionRepair = cell.configureCalls;
    CSListCornerNativeRepairCell(cell);
    Check(cell.configureCalls == beforeSelectionRepair, "selection-only replacement repairs without reconfiguring the row");
    CheckSurface(systemSelection, cell, left, right, radius, NO, YES);
    CheckSurface(redesign, cell, left, right, radius, NO, YES);
    StableNative(cell);

    oldSelection = cell.redesignSelectedBackgroundView;
    UIView *sameCard = cell.redesignCardView;
    [cell replaceSelection];
    CSListCornerNativeRepairCell(cell);
    Check(cell.redesignCardView == sameCard && cell.redesignSelectedBackgroundView != oldSelection,
          "host replaced selection independently of the card");
    Check(!oldSelection.superview, "previous selection has left the cell hierarchy");
    CheckNativeResult(cell, left, right, radius, NO, YES, paint);
    oldCard.frame = oldSelection.frame = CGRectMake(9, 7, 6, 5);
    oldCard.layer.cornerRadius = oldSelection.layer.cornerRadius = 1;
    StableNative(cell);
    Check(CGRectEqualToRect(oldCard.frame, CGRectMake(9, 7, 6, 5)) && Near(oldCard.layer.cornerRadius, 1) &&
          CGRectEqualToRect(oldSelection.frame, CGRectMake(9, 7, 6, 5)) && Near(oldSelection.layer.cornerRadius, 1),
          "subsequent callbacks leave detached surfaces alone");

    scenario = "host reconfiguration and reuse";
    CSListCornerNativeArguments original = {.inset = 7.5, .leading = 41.25, .first = YES, .last = NO, .separator = YES};
    UIColor *originalColor = UIColor.blackColor;
    NSUInteger calls = cell.configureCalls;
    Check(NativeRequest(cell, original, originalColor), "bound native configure accepted by the real core");
    Check(cell.configureCalls == calls + 1, "host's own configure executes once");
    CSListCornerNativeFinishCell(cell);
    CheckNativeResult(cell, left, right, radius, NO, YES, paint);
    CSListCornerNativeResetCell(cell);
    Check(!CSListCornerNativeCardSurface(cell), "reset releases the bound card");
    Check(Near(cell.lastRequest.inset, original.inset) && Near(cell.lastRequest.leading, original.leading) &&
          cell.lastRequest.first == original.first && cell.lastRequest.last == original.last &&
          cell.redesignShowsSeparator == original.separator && [cell.configuredColor isEqual:originalColor],
          "reuse restores the host's own six configure arguments");
    UIEdgeInsets replayInsets = UIEdgeInsetsMake(0, original.inset, 0, original.inset);
    Check(UIEdgeInsetsEqualToEdgeInsets(cell.contentViewInsets, replayInsets) &&
          UIEdgeInsetsEqualToEdgeInsets(cell.selectedBackgroundViewInsets, replayInsets), "replayed host configure lays out with its own scalar inset");
    UITableView *foreignTable = Table((CSListCornerPage)-1);
    [foreignTable addSubview:cell];
    calls = cell.configureCalls;
    RepeatCallbacks(cell);
    CSListCornerNativeResetCell(cell);
    Check(cell.configureCalls == calls && !CSListCornerNativeCardSurface(cell), "reused row on another page stays unbound");
    [table addSubview:cell];
    CSListCornerNativeBindCell(cell, table, CSListCornerPageMore, YES, NO);
    CSListCornerNativeFinishCell(cell);
    CheckNativeResult(cell, left, right, radius, YES, NO, paint);
    CheckNoTableWork(table);
    CheckNoTableWork(foreignTable);
    CSListCornerNativeResetCell(cell);
}

@interface ProbeCell : MMTableViewCell
@property(nonatomic) NSUInteger contentReads, subtreeReads, contentInsetReads, selectionInsetReads;
@end
@implementation ProbeCell
- (UIEdgeInsets)contentViewInsets { self.contentInsetReads++; return [super contentViewInsets]; }
- (UIEdgeInsets)selectedBackgroundViewInsets { self.selectionInsetReads++; return [super selectedBackgroundViewInsets]; }
- (UIView *)contentView { self.contentReads++; return super.contentView; }
- (NSMutableArray<UIView *> *)subviews { self.subtreeReads++; return super.subviews; }
@end

static void ItemReplacementTests(void) {
    const CGFloat left = 13.5, right = 26.25;
    SetAppearance(left, right, 14, .5);
    for (NSNumber *value in @[@(CSListCornerPageSession), @(CSListCornerPageContacts)]) {
        CSListCornerPage page = value.integerValue;
        BOOL session = page == CSListCornerPageSession;
        scenario = session ? "session item and published card" : "contacts item subtree";
        UITableView *table = Table(page);
        MMTableViewCell *cell = (id)Attach(session ? NewMainFrameCell.class : NewContactsItemCell.class, table);
        UIView *wrapper = [[UIView alloc] initWithFrame:CGRectMake(7, 2, 350, 60)];
        [cell.contentView addSubview:wrapper];
        CGRect original = CGRectMake(6, 3, 165, 49);
        CGRect card = InsetRect(cell.bounds, UIEdgeInsetsMake(0, left, 0, right));
        UIView *previous = nil;
        for (NSUInteger generation = 0; generation < 2; generation++) {
            UIView *item = [[UIView alloc] initWithFrame:original];
            [wrapper addSubview:item];
            if (session) ((NewMainFrameCell *)cell)->m_itemView = item;
            else ((NewContactsItemCell *)cell).contactsItemView = item;
            if (generation == 0) {
                CSListCornerNativeBindCell(cell, table, page, YES, NO);
                CSListCornerNativeFinishCell(cell);
            } else {
                [cell replaceNativeTree];
                CSListCornerNativeRepairCell(cell);
                Check(CGRectEqualToRect(previous.frame, original), "superseded item regains its original frame");
            }
            RepeatCallbacks(cell);
            Check(CGRectEqualToRect([item convertRect:item.bounds toView:cell], card),
                  "nested item aligns to the card without a second content inset");
            if (session) Check(CSSessionTableCardSurface(cell) == cell.redesignCardView,
                               "neutral session service returns the currently mounted native card");
            previous = item;
        }
        CSListCornerNativeResetCell(cell);
        Check(CGRectEqualToRect(previous.frame, original), "reuse restores the last delivered item's own frame");
        if (session) Check(!CSSessionTableCardSurface(cell), "session registration is cleared on reuse");
        CheckNoTableWork(table);
    }
}

static void ContactsAvatarAlignmentTests(void) {
    scenario = "contacts avatars align across native content insets";
    const CGFloat left = 10, right = 24;
    SetAppearance(left, right, 14, .5);
    UITableView *table = Table(CSListCornerPageContacts);
    NewContactsItemCell *cell = (id)Attach(NewContactsItemCell.class, table);
    CGRect original = CGRectMake(0, 0, 390, 64);
    UIView *item = [[UIView alloc] initWithFrame:original];
    UIView *avatar = [[UIView alloc] initWithFrame:CGRectMake(16, 14, 36, 36)];
    UIView *nickname = [[UIView alloc] initWithFrame:CGRectMake(64, 14, 130, 36)];
    [item addSubview:avatar];
    [item addSubview:nickname];
    [cell.contentView addSubview:item];
    cell.contactsItemView = item;
    CSListCornerNativeBindCell(cell, table, CSListCornerPageContacts, YES, YES);
    CSListCornerNativeFinishCell(cell);

    // Native layout can apply the leading inset independently of the trailing
    // space reserved by the row. The avatar and label should follow the card.
    const CGRect hostFrames[] = {
        CGRectMake(0, 0, 390, 64),
        CGRectMake(10, 0, 380, 64),
        CGRectMake(0, 0, 350, 64),
        CGRectMake(17, 0, 340, 64),
    };
    for (NSUInteger i = 0; i < sizeof(hostFrames) / sizeof(hostFrames[0]); i++) {
        cell.contentView.frame = hostFrames[i];
        CSListCornerNativeRepairItem(cell);
        Check(Near(CGRectGetMinX([avatar convertRect:avatar.bounds toView:cell]), left + 16) &&
              Near(CGRectGetMinX([nickname convertRect:nickname.bounds toView:cell]), left + 64),
              "native avatar and nickname share the same card inset after late layout");
        Check(CGRectEqualToRect(cell.contentView.frame, hostFrames[i]), "item repair leaves native content layout intact");
    }
    CGRect itemFrame = item.frame;
    cell.editing = YES;
    cell.contentView.frame = CGRectOffset(hostFrames[3], -54, 0);
    CSListCornerNativeRepairItem(cell);
    Check(CGRectEqualToRect(item.frame, itemFrame) &&
          Near(CGRectGetMinX([avatar convertRect:avatar.bounds toView:cell]), left + 16 - 54),
          "row editing moves the avatar with the native content view");
    cell.editing = NO;
    cell.showingDeleteConfirmation = YES;
    CSListCornerNativeRepairItem(cell);
    Check(CGRectEqualToRect(item.frame, itemFrame), "a visible delete control keeps the row's shifted item layout");
    cell.showingDeleteConfirmation = NO;
    cell.contentView.frame = hostFrames[0];
    CSListCornerNativeRepairItem(cell);
    Check(Near(CGRectGetMinX([avatar convertRect:avatar.bounds toView:cell]), left + 16),
          "normal leading-edge alignment resumes when editing ends");
    CSListCornerNativeResetCell(cell);
    Check(CGRectEqualToRect(item.frame, original), "turning off rounded rows restores the native Contacts item frame");
    CheckNoTableWork(table);
}

static void NoWorkTests(void) {
    scenario = "foreign and unbound rows";
    SetAppearance(11, 25, 14, .25);
    UITableView *stableTable = Table(CSListCornerPageDiscover);
    ProbeCell *stable = (id)Attach(ProbeCell.class, stableTable);
    CSListCornerNativeBindCell(stable, stableTable, CSListCornerPageDiscover, YES, YES);
    CSListCornerNativeFinishCell(stable);
    stable.contentInsetReads = stable.selectionInsetReads = 0;
    NSUInteger configured = stable.configureCalls;
    for (NSUInteger i=0; i<20; i++) CSListCornerNativeRepairCell(stable);
    Check(stable.contentInsetReads==20 && stable.selectionInsetReads==20 && stable.configureCalls==configured,
          "20 stable native repairs read each inset exactly once per callback and never reconfigure");
    stable.contentInsetReads = stable.selectionInsetReads = 0;
    stable.redesignCardView.frame = stable.bounds;
    for (NSUInteger i = 0; i < 20; i++) CSListCornerNativeRepairCardLayout(stable);
    Check(stable.contentInsetReads == 0 && stable.selectionInsetReads == 0 && stable.configureCalls == configured,
          "native layout repair does not read content/selection insets or run native configure");
    Check(CGRectEqualToRect(stable.redesignCardView.frame, InsetRect(stable.bounds, UIEdgeInsetsMake(0, 11, 0, 25))),
          "native layout repair still fixes the actual card frame");
    CSListCornerNativeSuspendTable(stableTable, YES);
    CSListCornerNativeArguments host = {.inset = 9, .first = NO, .last = NO, .separator = YES};
    Check(!NativeRequest(stable, host, UIColor.blackColor) && stable.lastRequest.inset == 9,
          "suspended row lets native card configuration run unchanged");
    CGRect suspendedFrame = stable.redesignCardView.frame;
    CSListCornerNativeRepairCardLayout(stable);
    CSListCornerNativeRepairCell(stable);
    Check(CGRectEqualToRect(stable.redesignCardView.frame, suspendedFrame) && stable.configureCalls == configured + 1,
          "suspended callbacks skip plugin card geometry and reconfiguration");
    CSListCornerNativeSuspendTable(stableTable, NO);
    CSListCornerNativeRepairCell(stable);
    Check(stable.configureCalls == configured + 2 && stable.lastRequest.first && stable.lastRequest.last && !stable.lastRequest.separator,
          "resuming repairs the native request that ran during suspension exactly once");
    CSListCornerNativeResetCell(stable);
    // Real call sites bind only an owner-verified main table. Both an untouched
    // row on such a table and a native card on a foreign table see global callbacks.
    for (UITableView *table in @[Table(CSListCornerPageDiscover), Table((CSListCornerPage)-1)]) {
        ProbeCell *cell = (id)Attach(ProbeCell.class, table);
        CSListCornerNativeArguments original = {.inset = 6.5, .leading = 31.25, .first = NO, .last = YES, .separator = YES};
        Check(!NativeRequest(cell, original, UIColor.blackColor), "unbound native configure stays with the host");
        Check(Near(cell.lastRequest.inset, 6.5) && Near(cell.lastRequest.leading, 31.25) &&
              !cell.lastRequest.first && cell.lastRequest.last && cell.redesignShowsSeparator &&
              [cell.configuredColor isEqual:UIColor.blackColor], "unbound host call passes its six original arguments");
        NSUInteger nodes = ViewCount(cell), calls = cell.configureCalls, reads = config.snapshotReads;
        CALayer *hostMask = cell.redesignCardView.layer.mask;
        CGRect hostFrame = cell.redesignCardView.frame;
        cell.contentReads = cell.subtreeReads = 0;
        RepeatCallbacks(cell);
        CSListCornerNativeResetCell(cell);
        Check(!CSListCornerNativeCardSurface(cell), "unbound row exposes no managed surface");
        Check(config.snapshotReads == reads && cell.contentReads == 0 && cell.subtreeReads == 0,
              "unbound callbacks skip snapshots and view traversal");
        Check(cell.configureCalls == calls && ViewCount(cell) == nodes && cell.redesignCardView.layer.mask == hostMask &&
              CGRectEqualToRect(cell.redesignCardView.frame, hostFrame),
              "unbound callbacks preserve the host's tree and configure count");
        CheckNoTableWork(table);
    }

    scenario = "reuse before the first layout";
    UITableView *table = Table(CSListCornerPageDiscover);
    MMTableViewCell *cell = (id)Attach(MMTableViewCell.class, table);
    UIEdgeInsets nativeContent = cell.contentViewInsets, nativeSelection = cell.selectedBackgroundViewInsets;
    CSListCornerNativeBindCell(cell, table, CSListCornerPageDiscover, YES, NO);
    [cell setCustomSeparatorLineEdges:1 topInset:UIEdgeInsetsZero bottomInset:UIEdgeInsetsZero separatorColor:UIColor.blackColor];
    Check(cell.separatorEdges == 1, "binding alone leaves the native separator visible");
    CSListCornerNativeResetCell(cell);
    NSUInteger calls = cell.configureCalls;
    RepeatCallbacks(cell);
    Check(UIEdgeInsetsEqualToEdgeInsets(cell.contentViewInsets, nativeContent) &&
          UIEdgeInsetsEqualToEdgeInsets(cell.selectedBackgroundViewInsets, nativeSelection),
          "reuse before Finish undoes the pre-layout inset writes");
    Check(cell.configureCalls == calls && !CSListCornerNativeCardSurface(cell), "late callbacks from the cancelled delivery do no work");
    [config saveEnabled:NO];
    CSListCornerNativeBindCell(cell, table, CSListCornerPageDiscover, NO, YES);
    RepeatCallbacks(cell);
    Check(cell.configureCalls == calls && !CSListCornerNativeCardSurface(cell) &&
          UIEdgeInsetsEqualToEdgeInsets(cell.contentViewInsets, nativeContent), "disabled binding leaves a native row untouched");
    CheckNoTableWork(table);
}

static void UnsupportedCellTests(void) {
    scenario = "native capability";
    Check(CSListCornerNativeSupportsHost(), "native capability works independently of the fixture bundle version");
    SetAppearance(10, 27, 15, .75);
    UITableView *table = Table(CSListCornerPageMore);
    UITableViewCell *cell = Attach(UITableViewCell.class, table);
    UIView *business = [[UIView alloc] initWithFrame:CGRectMake(32, 10, 82, 28)];
    [cell.contentView addSubview:business];
    UIView *selection = [[UIView alloc] initWithFrame:cell.bounds];
    selection.backgroundColor = UIColor.blackColor;
    cell.selectedBackgroundView = selection;
    NSUInteger initialCount = ViewCount(cell), reads = config.snapshotReads;
    CGRect baselineContent = cell.contentView.frame, baselineSelection = selection.frame;
    Check(!CSListCornerNativeCanBindCell(cell), "plain UIKit cell is ineligible");
    CSListCornerNativeBindCell(cell, table, CSListCornerPageMore, YES, YES);
    RepeatCallbacks(cell);
    CSListCornerNativeRepairSelection(cell);
    CSListCornerNativePrepareForReuse(cell);
    Check(config.snapshotReads == reads && !CSListCornerNativeCardSurface(cell), "unsupported row bypasses configuration and publishes no card");
    Check(!cell.backgroundView && ViewCount(cell) == initialCount && business.superview == cell.contentView,
          "unsupported row preserves the host view hierarchy");
    Check(CGRectEqualToRect(cell.contentView.frame, baselineContent) &&
          CGRectEqualToRect(selection.frame, baselineSelection) && [selection.backgroundColor isEqual:UIColor.blackColor],
          "unsupported row preserves host content and selection");
    CheckNoTableWork(table);
}

static void NativeRollbackTests(void) {
    scenario = "native state rollback";
    SetAppearance(12, 28, 16, .75);
    UITableView *table = Table(CSListCornerPageSession);
    MMTableViewCell *cell = (id)Attach(MMTableViewCell.class, table);
    Check(CSListCornerNativeCanBindCell(cell), "native subtype satisfies the same ABI capability");
    UIView *card = cell.redesignCardView;
    UIColor *cardColor = card.backgroundColor;
    CGRect cardFrame = card.frame;
    [(NativeSurface *)card applySmoothRadius:8 corners:UIRectCornerAllCorners];
    CALayer *nativeMask = card.layer.mask;
    UIEdgeInsets nativeTop = UIEdgeInsetsMake(1, 2, 3, 4), nativeBottom = UIEdgeInsetsMake(5, 6, 7, 8);
    [cell setCustomSeparatorLineEdges:3 topInset:nativeTop bottomInset:nativeBottom separatorColor:UIColor.blackColor];
    CSListCornerNativeBindCell(cell, table, CSListCornerPageSession, YES, YES);
    CSListCornerNativeFinishCell(cell);
    Check(cell.separatorEdges == 0 && cell.redesignSeparatorView.hidden, "active row suppresses existing custom edges and the native separator view");
    [cell setCustomSeparatorLineEdges:2 topInset:nativeBottom bottomInset:nativeTop separatorColor:UIColor.whiteColor];
    Check(cell.separatorEdges == 0, "active row suppresses newly requested native edges");
    UIEdgeInsets laterContent = UIEdgeInsetsMake(3, 4, 5, 6), laterSelection = UIEdgeInsetsMake(7, 8, 9, 10);
    cell.contentViewInsets = laterContent;
    cell.selectedBackgroundViewInsets = laterSelection;
    CSListCornerNativeRepairCell(cell);
    CSListCornerNativeResetCell(cell);
    Check(cell.separatorEdges == 2 && UIEdgeInsetsEqualToEdgeInsets(cell.separatorTop, nativeBottom) &&
          UIEdgeInsetsEqualToEdgeInsets(cell.separatorBottom, nativeTop) && [cell.separatorColor isEqual:UIColor.whiteColor],
          "reset replays the host's latest complete separator request");
    Check(!cell.redesignSeparatorView.hidden, "reset restores the original native separator visibility");
    Check(UIEdgeInsetsEqualToEdgeInsets(cell.contentViewInsets, laterContent) &&
          UIEdgeInsetsEqualToEdgeInsets(cell.selectedBackgroundViewInsets, laterSelection),
          "reset retains newer native content and selection inputs");
    Check(card.layer.mask == nativeMask && [card.backgroundColor isEqual:cardColor] && CGRectEqualToRect(card.frame, cardFrame),
          "reset restores the pre-delivery native card mask, color, and frame");
    Check(!CSSessionTableCardSurface(cell), "reset removes the published session card");
    CheckNoTableWork(table);
}

static void BannerBackingTests(void) {
    scenario = "banner backing repainted after native layout";
    SetAppearance(15, 15, 10, 1);
    UITableView *table = Table(CSListCornerPageSession);
    table.traitCollection.userInterfaceStyle = UIUserInterfaceStyleDark;
    MMTableViewCell *cell = (id)Attach(MMTableViewCell.class, table);
    CSListCornerNativeBindCell(cell, table, CSListCornerPageSession, YES, YES);
    CSListCornerNativeFinishCell(cell);
    UIView *card = CSListCornerNativeCardSurface(cell);
    UIColor *cardColor = card.backgroundColor;
    CGRect cardFrame = card.frame;
    NSUInteger calls = cell.configureCalls;
    UIColor *nativeBacking = [UIColor colorWithRed:.95 green:.95 blue:.97 alpha:1];
    cell.backgroundView.backgroundColor = nativeBacking;
    card.backgroundColor = UIColor.clearColor;
    CSListCornerNativeRepairCellPaint(cell);
    Check([cell.backgroundView.backgroundColor isEqual:UIColor.clearColor] &&
          [cell.backgroundColor isEqual:UIColor.blackColor],
          "dark banner reveals the table canvas after the native backing is repainted light");
    Check([card.backgroundColor isEqual:cardColor] && CGRectEqualToRect(card.frame, cardFrame) &&
          cell.configureCalls == calls, "late native paint restores both card and backing without changing geometry or configuring again");
    CSListCornerNativeResetCell(cell);
    CSListCornerNativeRepairCellPaint(cell);
    Check([cell.backgroundView.backgroundColor isEqual:nativeBacking], "release restores the most recent native banner backing");
    CheckNoTableWork(table);
}

int main(void) {
    @autoreleasepool {
        config = [[CountingConfiguration alloc] initWithDefaults:[MemoryDefaults new]];
        Method shared = class_getClassMethod(CSListCornerConfiguration.class, @selector(sharedConfiguration));
        IMP original = method_setImplementation(shared, (IMP)FixtureConfiguration);
        @try {
            NativeLayoutTests();
            ReplacementAndReuseTests();
            ItemReplacementTests();
            ContactsAvatarAlignmentTests();
            NoWorkTests();
            UnsupportedCellTests();
            NativeRollbackTests();
            BannerBackingTests();
        } @finally {
            method_setImplementation(shared, original);
        }
        printf("Native list corner cells: %lu checks, %lu failures (production core, macOS host, memory defaults)\n",
               (unsigned long)checks, (unsigned long)failures);
        return failures ? 1 : 0;
    }
}
