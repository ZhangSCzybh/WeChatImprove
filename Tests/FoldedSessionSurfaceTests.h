// Model a native card below contentView. The test executable links neither corner engine.
@interface FoldedBackgroundCell : UITableViewCell
@property(nonatomic, strong) UIView *backgroundView;
@end
@implementation FoldedBackgroundCell
@synthesize backgroundView = _fixtureBackground;
@end

static UILabel *FoldedSecret(UIView *parent) {
    UILabel *label = [[UILabel alloc] initWithFrame:parent.bounds];
    label.text = @"private global digest";
    [parent addSubview:label];
    return label;
}

@interface NewMainFrameViewController : NSObject { @public UITableView *m_tableView; }
@end
@implementation NewMainFrameViewController @end
@interface FoldedMainOwner : NewMainFrameViewController @end
@implementation FoldedMainOwner @end

static void FoldedMountedRowsTests(void) {
    UITableView *table = [UITableView new];
    table.throwsOnQuery = YES;
    FoldedMainOwner *owner = [FoldedMainOwner new];
    owner->m_tableView = table;
    UITableView *nestedTable = [UITableView new];
    [table addSubview:nestedTable];
    [nestedTable addSubview:[UITableViewCell new]];
    Check(CSSessionTableForMainOwner(owner) == table && CSSessionTableForMainOwner(owner) != nestedTable &&
          !CSSessionTableForMainOwner(table), @"only the verified main owner's table ivar confers ownership");
    table.tableHeaderView = [UIView new];
    table.tableFooterView = [UIView new];
    table.backgroundView = [UIView new];
    for (UIView *decoration in @[table.tableHeaderView, table.tableFooterView, table.backgroundView]) {
        [table addSubview:decoration];
        [decoration addSubview:[UITableViewCell new]];
    }
    UIView *wrapper = [UIView new];
    [table addSubview:wrapper];
    UITableViewCell *row = [UITableViewCell new];
    [table addSubview:row];
    [row.contentView addSubview:[UITableViewCell new]];
    UITableViewCell *offscreen = [[UITableViewCell alloc] initWithFrame:CGRectMake(0, 2000, 320, 76)];
    offscreen.hidden = YES;
    [wrapper addSubview:offscreen];
    NSArray *mounted = CSSessionTableAttachedCells(table);
    [offscreen removeFromSuperview];
    Check([mounted isEqual:@[row, offscreen]] && [CSSessionTableAttachedCells(table) isEqual:@[row]] &&
          !table.visibleCellReads && !table.queries, @"mounted snapshot includes wrapped offscreen rows and stops at nested tables, cell contents and table decorations");
}

static void FoldedSessionSurfaceTests(void) {
    FoldedMountedRowsTests();
    policy = Policy(NO);
    FoldedBackgroundCell *cell = [[FoldedBackgroundCell alloc] initWithFrame:CGRectMake(0, 0, 390, 76)];
    cell.contentView.frame = cell.bounds;
    cell.backgroundView = [[UIView alloc] initWithFrame:CGRectMake(3, 0, 384, 76)];
    [cell insertSubview:cell.backgroundView atIndex:0];
    UILabel *message = FoldedSecret(cell.contentView);
    UILabel *accessory = FoldedSecret(cell);
    UILabel *alreadyHidden = FoldedSecret(cell);
    alreadyHidden.hidden = YES;
    cell.isAccessibilityElement = YES;
    cell.accessibilityLabel = message.text;
    NSArray *originalElements = @[message, accessory];
    cell.accessibilityElements = originalElements;

    CSGroupRow *row = ScopedRow(2, YES, 1);
    CSCloseFriendUpdateSessionCover(cell, row);
    CSCloseFriendSessionCover *cover = objc_getAssociatedObject(cell, &CoverKey);
    Check(cover.superview == cell && !Visible(message), @"unknown row is protected before any engine applies a card");

    UIView *native = [[UIView alloc] initWithFrame:CGRectMake(12, 1, 344, 74)];
    [cell.backgroundView addSubview:native];
    UILabel *backgroundDetail = FoldedSecret(native);
    CSSessionTableRegisterCardSurface(cell, native);
    Check(CSSessionTableCardSurface(cell) == native && Visible(native), @"late native card registration restores the paint branch immediately");
    Check(cover.superview == cell && cell.subviews.lastObject == cover && [cover.backgroundColor isEqual:UIColor.clearColor] &&
          CGRectEqualToRect(cover.frame, CGRectMake(15, 1, 344, 74)), @"foreground cover follows translated backgroundView card geometry before the next native layout");
    Check(!Visible(message) && !Visible(accessory) && !Visible(backgroundDetail) && !VisibleLabel(cell, message.text),
          @"opaque content, accessory and unknown descendants of the card remain concealed");
    Check(Visible(cover.titleLabel) && Visible(cover.summaryLabel) && !cover.userInteractionEnabled &&
          [cell.accessibilityElements isEqual:@[cover]] && !cell.accessibilityLabel, @"only neutral foreground text is exposed to sight and accessibility");

    HookSessionCellLayout(cell, ^{
        cell.contentView.hidden = NO;
        [cell bringSubviewToFront:cell.contentView];
        accessory.hidden = NO;
    });
    Check(cover.superview == cell && cell.subviews.lastObject == cover && !Visible(message) && !Visible(accessory),
          @"native cell layout may reorder siblings or re-show content before privacy repair");
    native.frame = CGRectMake(20, 0, 320, 76);
    CSSessionTableRegisterCardSurface(cell, native);
    Check(CGRectEqualToRect(cover.frame, CGRectMake(23, 0, 320, 76)), @"geometry applied after the privacy callback reaches the same foreground cover");

    UIView *fallback = [[UIView alloc] initWithFrame:CGRectMake(24, 0, 330, 76)];
    [cell.contentView insertSubview:fallback atIndex:0];
    CSSessionTableRegisterCardSurface(cell, fallback);
    [native removeFromSuperview];
    CSSessionTableUnregisterCardSurface(cell, native);
    Check(CSSessionTableCardSurface(cell) == fallback && cover.superview == cell && CGRectEqualToRect(cover.frame, fallback.frame) &&
          Visible(fallback) && !Visible(message), @"a late removal of the background card cannot clear its replacement in contentView");
    [fallback removeFromSuperview];
    Check(!CSSessionTableCardSurface(cell), @"a detached surface is excluded before its producer sends removal");
    CSSessionTableUnregisterCardSurface(cell, fallback);
    Check(cell.subviews.lastObject == cover && CGRectEqualToRect(cover.frame, cell.bounds) && [cover.backgroundColor isEqual:UIColor.systemBackgroundColor] &&
          !Visible(message) && !Visible(accessory), @"card removal immediately returns a protected row to the flat foreground");

    CSSessionTableRegisterCardSurface(cell, cell);
    UITableViewCell *other = [UITableViewCell new];
    [other.contentView addSubview:fallback];
    CSSessionTableRegisterCardSurface(cell, fallback);
    Check(!CSSessionTableCardSurface(cell), @"a cell or a surface from another row cannot be claimed");
    [cell.contentView addSubview:other];
    CSSessionTableRegisterCardSurface(cell, fallback);
    Check(!CSSessionTableCardSurface(cell), @"nesting a foreign row inside this row does not transfer card ownership");
    [other removeFromSuperview];
    __weak UIView *released = nil;
    @autoreleasepool {
        UIView *temporary = [UIView new];
        released = temporary;
        [cell addSubview:temporary];
        CSSessionTableRegisterCardSurface(cell, temporary);
        [temporary removeFromSuperview];
    }
    Check(!released && !CSSessionTableCardSurface(cell), @"the registry cannot keep a removed card alive");

    __block NSUInteger reuses = 0;
    HookSessionCellReuse(cell, ^{
        reuses++;
        Check(!cover.superview && !cell.contentView.hidden && !accessory.hidden && alreadyHidden.hidden &&
              cell.isAccessibilityElement && cell.accessibilityElements == originalElements, @"reuse restores native visual and accessibility ownership before the original method");
        message.text = @"ordinary row";
        cell.accessibilityLabel = message.text;
        [cell.backgroundView addSubview:native];
        CSSessionTableRegisterCardSurface(cell, native);
    });
    HookSessionCellLayout(cell, ^{});
    CSSessionTableUnregisterCardSurface(cell, native);
    Check(reuses == 1 && !objc_getAssociatedObject(cell, &CoverKey) && !cover.superview && Visible(message) &&
          [cell.accessibilityLabel isEqual:message.text], @"late layout and card removal on a reused row preserve its new data");

    CSSessionTableRegisterCardSurface(cell, native);
    CSCloseFriendUpdateSessionCover(cell, row);
    CSCloseFriendSessionCover *next = objc_getAssociatedObject(cell, &CoverKey);
    Check(next != cover && cell.subviews.lastObject == next && ![next isDescendantOfView:native] && !Visible(message),
          @"registering the card before folding also keeps a fresh cover above the cell content");
    CSCloseFriendUpdateSessionCover(cell, nil);
    Check(!backgroundDetail.hidden && alreadyHidden.hidden && Visible(message), @"releasing an active native-card cover restores hidden states individually");
}
