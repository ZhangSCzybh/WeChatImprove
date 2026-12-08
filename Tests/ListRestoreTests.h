// UIKit host event simulations; these are not measurements of an attached iPhone.
static void RestorePost(NSString *name,id object) {
    [NSNotificationCenter.defaultCenter postNotificationName:name object:object];
}
static void SessionLifecycleRestoreTests(void) {
    NSArray *paths=@[@[@"cold_then_background",@YES],@[@"lock_unlock",@YES],@[@"switcher_return",@NO],@[@"notification_control_center",@NO],@[@"other_app_over_minute",@YES]];
    for(NSArray *path in paths) for(NSNumber *dark in @[@NO,@YES]) for(NSNumber *changed in @[@NO,@YES]) {
        Configure();UITableView *table=Table();id owner=Owner(CSListCornerPageSession,table);
        table.window=[UIWindow new];table.window.windowScene=[NSObject new];
        UIUserInterfaceStyle style=dark.boolValue ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
        table.traitCollection.userInterfaceStyle=style;table.contentOffset=CGPointMake(0,137);table.backgroundView=View(UIView.class,table.bounds);
        CSGroupRow *firstRow=CardRow(0,@"normal"),*folded=[[CSGroupRow alloc] initWithNativePath:Path(1,0) userName:@"chatroom_session_box" kind:CSGroupRowKindAggregate category:CSGroupRowCategoryUnknown top:NO unreadCount:0 redDot:NO];
        CSGroupListAdapter *adapter=[CSGroupListAdapter new];adapter.active=YES;adapter.projection=[ProjectionFixture new];
        adapter.projection.sections=@[@[firstRow,folded]];table.groupAdapter=adapter;table.rows=@[@2];
        UITableViewCell *first=Cell(table,0,0),*last=Cell(table,1,0);
        first.contentView.traitCollection.userInterfaceStyle=style;last.contentView.traitCollection.userInterfaceStyle=style;
        CSListCornerSessionDecorate(first,table,first.path,owner);CSListCornerSessionDecorate(last,table,last.path,owner);
        UIView *gap=CSListCornerSectionView(owner,table,nil,1,CSListCornerPageSession,NO);[table addSubview:gap];CGRect gapFrame=gap.frame;
        HookSessionViewportLayout(owner,^{});
        UIColor *canvas=dark.boolValue ? UIColor.blackColor : CSListCornerCanvasColor(),*wrong=dark.boolValue ? UIColor.whiteColor : UIColor.blackColor;
        for(NSUInteger cycle=0;cycle<2;cycle++) {
            RestorePost(UIApplicationWillResignActiveNotification,nil);
            if([path[1] boolValue]) RestorePost(UIApplicationDidEnterBackgroundNotification,nil);
            table.backgroundColor=wrong;table.backgroundView.backgroundColor=wrong;gap.backgroundColor=wrong;
            Background(first).hidden=YES;Background(last).layer.mask=nil;
            if(changed.boolValue) {
                // Actual projection rows change, then native display callbacks establish current roles.
                firstRow=[[CSGroupRow alloc] initWithNativePath:Path(0,0) userName:@"normal" kind:CSGroupRowKindSession category:CSGroupRowCategoryPrivate top:YES unreadCount:cycle ? 0 : 3 redDot:NO];adapter.projection.sections=cycle ? @[@[firstRow,folded]] : @[@[firstRow],@[folded]];
                table.rows=cycle ? @[@2] : @[@1,@1];last.path=cycle ? Path(1,0) : Path(0,1);
                CSListCornerSessionDecorate(first,table,first.path,owner);CSListCornerSessionDecorate(last,table,last.path,owner);
            }
            NSUInteger queries=table.queries;table.throwsOnQuery=YES;
            if([path[1] boolValue]) RestorePost(UIApplicationWillEnterForegroundNotification,nil);
            RestorePost(UIApplicationDidBecomeActiveNotification,nil);
            Check([table.backgroundColor isEqual:canvas] && [table.backgroundView.backgroundColor isEqual:canvas],[NSString stringWithFormat:@"%@ cycle %lu: first paint restores canvas without scrolling",path[0],(unsigned long)cycle]);
            Check([gap.backgroundColor isEqual:[FixtureConfiguration.snapshot pinnedColorForStyle:style]],@"foreground repairs live gap color, including transparent sentinel");
            Check(!Background(first).hidden && Background(last).layer.mask!=nil,@"foreground repairs existing cards without cell or scroll callback");
            BOOL split=changed.boolValue && cycle==0;
            Check(!Rounded(Background(first),CGPointMake(1,1)) && Rounded(Background(first),CGPointMake(1,59))==!split && Rounded(Background(last),CGPointMake(1,1))==!split && !Rounded(Background(last),CGPointMake(1,59)),@"native-delivered roles persist: folded entry shares section card, singleton has four corners");
            Check([Background(last).backgroundColor isEqual:[FixtureConfiguration.snapshot backgroundForStyle:style]] && CGRectEqualToRect(gap.frame,gapFrame),@"restore preserves card colors and gap geometry in both themes");
            Check(CGPointEqualToPoint(table.contentOffset,CGPointMake(0,137)) && table.reloads==0 && table.queries==queries,@"foreground never queries/reloads rows or moves scroll position");
            __block NSUInteger originals=0;
            HookSessionTableLayout(table,^{originals++;table.backgroundView=View(UIView.class,table.bounds);table.backgroundView.backgroundColor=wrong;gap.backgroundColor=wrong;});
            Check(originals==1 && [table.backgroundView.backgroundColor isEqual:canvas] && [gap.backgroundColor isEqual:[FixtureConfiguration.snapshot pinnedColorForStyle:style]],@"post-native table layout repairs later replacement before returning");
            Check(CGPointEqualToPoint(table.contentOffset,CGPointMake(0,137)) && table.reloads==0 && table.queries==queries,@"post-layout repair remains independent of data and scroll state");
            table.throwsOnQuery=NO;
        }
        table.window=nil;
    }
    Configure();
}
static void SessionRestoreBoundaryTests(void) {
    Configure();UITableView *table=Table();id owner=Owner(CSListCornerPageSession,table);
    table.window=[UIWindow new];table.window.windowScene=[NSObject new];table.traitCollection.userInterfaceStyle=UIUserInterfaceStyleLight;
    table.contentOffset=CGPointMake(0,53);table.backgroundView=View(UIView.class,table.bounds);
    UITableViewCell *cell=Cell(table,0,0);CSListCornerSessionDecorate(cell,table,cell.path,owner);
    HookSessionViewportLayout(owner,^{});table.throwsOnQuery=YES;NSUInteger queries=table.queries;
    HookSessionTableColor(table,^{table.backgroundColor=UIColor.blackColor;});
    Check([table.backgroundColor isEqual:CSListCornerCanvasColor()],@"native paint after restoration cannot undo owned canvas");
    HookSessionTableBackground(table,^{table.backgroundView=View(UIView.class,table.bounds);table.backgroundView.backgroundColor=UIColor.blackColor;});
    Check([table.backgroundView.backgroundColor isEqual:CSListCornerCanvasColor()],@"native backgroundView replacement is repaired after original setter");
    CGRect oldFrame=Background(cell).frame;table.bounds=CGRectZero;cell.contentView.frame=CGRectZero;
    RestorePost(UIApplicationWillResignActiveNotification,nil);RestorePost(UIApplicationDidBecomeActiveNotification,nil);
    Check(CGRectEqualToRect(Background(cell).frame,oldFrame),@"zero geometry preserves existing card until native layout supplies dimensions");
    HookSessionTableLayout(table,^{table.bounds=CGRectMake(0,0,430,800);cell.contentView.frame=CGRectMake(0,0,430,76);table.backgroundColor=UIColor.blackColor;});
    Check([table.backgroundColor isEqual:CSListCornerCanvasColor()] && Background(cell).frame.size.width==392 && Background(cell).frame.size.height==76,@"first valid native layout completes pending geometry without timer");
    __block NSUInteger nestedLayouts=0;
    HookSessionTableLayout(table,^{
        for (NSUInteger n=0;n<3;n++) HookNewMainFrameCellLayout(cell,^{
            nestedLayouts++;cell.contentView.frame=CGRectMake(0,0,430,80+n);
        });
        Check(Background(cell).frame.size.height==76,@"child geometry repairs are deferred throughout one enclosing native table layout");
        // Native code can overwrite properties after the last child callback.
        Background(cell).layer.mask=nil;Background(cell).hidden=YES;cell.contentView.backgroundColor=UIColor.blackColor;
    });
    Check(nestedLayouts==3 && Background(cell).frame.size.height==82 && Background(cell).layer.mask && !Background(cell).hidden && [cell.contentView.backgroundColor isEqual:CSListCornerCanvasColor()],@"one final table repair uses final geometry and repairs late mask, visibility and paint resets");
    HookNewMainFrameCellLayout(cell,^{cell.contentView.frame=CGRectMake(0,0,430,84);});
    Check(Background(cell).frame.size.height==84,@"independent cell layout still repairs immediately after the table boundary closes");
    RestorePost(UISceneWillDeactivateNotification,table.window.windowScene);table.backgroundColor=UIColor.blackColor;
    RestorePost(UISceneDidActivateNotification,[NSObject new]);Check([table.backgroundColor isEqual:UIColor.blackColor],@"another scene cannot restore this table");
    RestorePost(UISceneWillEnterForegroundNotification,table.window.windowScene);RestorePost(UISceneDidActivateNotification,table.window.windowScene);
    Check([table.backgroundColor isEqual:CSListCornerCanvasColor()],@"matching scene activation covers scene-based return");
    [FixtureConfiguration saveEnabled:NO];RestorePost(UIApplicationDidBecomeActiveNotification,nil);
    Check(!CSListCornerExistingSessionBackground(cell) && [table.backgroundColor isEqual:UIColor.whiteColor],@"disabled return removes cards and preserves existing flat appearance");
    [FixtureConfiguration saveEnabled:YES];table.throwsOnQuery=NO;CSListCornerSessionDecorate(cell,table,cell.path,owner);table.throwsOnQuery=YES;queries=table.queries;
    RestorePost(UIApplicationDidBecomeActiveNotification,nil);
    Check(CSListCornerExistingSessionBackground(cell)!=nil && [table.backgroundColor isEqual:CSListCornerCanvasColor()],@"reenabled native delivery restores cards without stale flat paint");
    Check(table.queries==queries && table.reloads==0 && CGPointEqualToPoint(table.contentOffset,CGPointMake(0,53)),@"boundary repair preserves data source and offset");
    UITableView *search=Table();search.responder=owner;search.window=table.window;search.throwsOnQuery=YES;
    HookSessionTableColor(search,^{search.backgroundColor=UIColor.blackColor;});HookSessionTableLayout(search,^{});
    Check([search.backgroundColor isEqual:UIColor.blackColor] && search.queries==0 && search.layoutInvalidations==0,@"search and unowned tables are untouched");
    table.window=nil;table.backgroundColor=UIColor.blackColor;RestorePost(UIApplicationDidBecomeActiveNotification,nil);
    Check([table.backgroundColor isEqual:UIColor.blackColor],@"offscreen table waits for own appearance or layout");
    table.window=[UIWindow new];HookSessionTableLayout(table,^{});
    Check([table.backgroundColor isEqual:CSListCornerCanvasColor()],@"offscreen pending restore completes on reattachment layout");
    Check(table.visibleCellReads==0 && search.visibleCellReads==0,@"layout and foreground restore never ask UIKit to materialize visible cells");
    Configure();
}

@interface SessionPaintProbeView : UIView
@property(nonatomic) NSUInteger paintWrites;
@end
@implementation SessionPaintProbeView
- (void)setBackgroundColor:(UIColor *)color {
    self.paintWrites++;
    [super setBackgroundColor:color];
}
@end

static void SessionDecorationLifecycleTests(void) {
    Configure();
    UITableView *table=Table();
    id owner=Owner(CSListCornerPageSession,table);
    UIWindow *window=[UIWindow new];
    table.window=window;
    UITableViewCell *cell=Cell(table,0,0);
    cell.window=window;
    UIView *item=View(MainFrameItemView.class,cell.bounds);
    [cell.contentView addSubview:item];
    HookSessionViewportLayout(owner,^{});
    CSListCornerSessionDecorate(cell,table,cell.path,owner);
    UIView *gap=CSListCornerSectionView(owner,table,nil,1,CSListCornerPageSession,NO);
    [table addSubview:gap];
    UIView *card=CSListCornerExistingSessionBackground(cell);
    CGRect attachedCardFrame=card.frame;
    NSUInteger queries=table.queries;
    table.throwsOnQuery=YES;

    RestorePost(UIApplicationWillResignActiveNotification,nil);
    RestorePost(UIApplicationDidEnterBackgroundNotification,nil);
    __block NSUInteger nativeLayouts=0;
    CGRect nextFrame=CGRectMake(0,0,390,81);
    HookNewMainFrameCellLayout(cell,^{
        nativeLayouts++;
        cell.contentView.frame=nextFrame;
        cell.contentView.backgroundColor=UIColor.whiteColor;
    });
    Check(nativeLayouts==1 && CGRectEqualToRect(card.frame,attachedCardFrame) &&
          [cell.contentView.backgroundColor isEqual:UIColor.whiteColor],
          @"background cell layout preserves native paint and skips card geometry repair");
    Check(CGRectEqualToRect(CSListCornerSessionItemFrame(item,nextFrame),nextFrame),
          @"background item layout forwards the native frame");
    UIColor *nativeColor=[UIColor colorWithRed:.1 green:.3 blue:.5 alpha:1];
    HookSessionViewportLayout(owner,^{table.backgroundColor=nativeColor;});
    gap.backgroundColor=nativeColor;
    [gap layoutSubviews];
    Check([table.backgroundColor isEqual:nativeColor] && [gap.backgroundColor isEqual:nativeColor],
          @"background viewport and gap layouts preserve native paint");

    RestorePost(UIApplicationWillEnterForegroundNotification,nil);
    RestorePost(UIApplicationDidBecomeActiveNotification,nil);
    Check(card.frame.size.height==81 && [cell.contentView.backgroundColor isEqual:CSListCornerCanvasColor()],
          @"return to foreground repairs the existing card with final native geometry and paint");
    UIColor *gapColor=[FixtureConfiguration.snapshot pinnedColorForStyle:table.traitCollection.userInterfaceStyle];
    Check([table.backgroundColor isEqual:CSListCornerCanvasColor()] && [gap.backgroundColor isEqual:gapColor],
          @"return to foreground restores viewport and gap paint");

    table.window=nil;
    cell.window=nil;
    nextFrame=CGRectMake(0,0,390,97);
    HookFakeMainFrameCellLayout(cell,^{
        nativeLayouts++;
        cell.contentView.frame=nextFrame;
        cell.contentView.backgroundColor=UIColor.whiteColor;
    });
    Check(nativeLayouts==2 && card.frame.size.height==81 &&
          [cell.contentView.backgroundColor isEqual:UIColor.whiteColor],
          @"detached cell layout preserves native paint and skips card geometry repair");
    Check(CGRectEqualToRect(CSListCornerSessionItemFrame(item,nextFrame),nextFrame),
          @"detached item layout forwards the native frame");

    table.window=window;
    cell.window=window;
    HookSessionTableLayout(table,^{});
    Check(card.frame.size.height==97 && [cell.contentView.backgroundColor isEqual:CSListCornerCanvasColor()],
          @"native layout after window reattachment resumes card repair");
    Check(table.queries==queries && table.reloads==0,@"lifecycle and reattachment repairs preserve the native data source");
}

static void SessionAliasedContentPaintTests(void) {
    Configure();
    UITableView *table=Table();
    id owner=Owner(CSListCornerPageSession,table);
    table.window=[UIWindow new];
    UITableViewCell *cell=Cell(table,0,0);
    cell.window=table.window;
    SessionPaintProbeView *content=(id)View(SessionPaintProbeView.class,cell.bounds);
    [cell.contentView removeFromSuperview];
    cell.contentView=content;
    [cell addSubview:content];
    cell->m_subContentView=content;
    content.backgroundColor=UIColor.whiteColor;
    HookSessionViewportLayout(owner,^{});
    CSListCornerSessionDecorate(cell,table,cell.path,owner);
    Check([content.backgroundColor isEqual:CSListCornerCanvasColor()],
          @"aliased native and cell content retain the canvas paint");

    NSUInteger writes=content.paintWrites;
    for (NSUInteger index=0; index<10; index++) HookNewMainFrameCellLayout(cell,^{});
    Check(content.paintWrites==writes,@"stable aliased content layout writes no background colors");

    HookNewMainFrameCellLayout(cell,^{content.backgroundColor=UIColor.blackColor;});
    Check(content.paintWrites==writes+2 && [content.backgroundColor isEqual:CSListCornerCanvasColor()],
          @"native repaint of aliased content is followed by one canvas repair");
    [FixtureConfiguration saveEnabled:NO];
    HookNewMainFrameCellLayout(cell,^{});
    Check(!CSListCornerExistingSessionBackground(cell) && [content.backgroundColor isEqual:UIColor.blackColor],
          @"disabling the card restores the latest native paint on aliased content");
    Configure();
}

static void SessionAttachedCellTests(void) {
    Configure();
    UITableView *table=Table();
    id owner=Owner(CSListCornerPageSession,table);
    table.window=[UIWindow new];
    UITableViewCell *cell=Cell(table,0,0);
    CSListCornerSessionDecorate(cell,table,cell.path,owner);
    UIView *wrapper=View(UIView.class,table.bounds);
    [table addSubview:wrapper];
    [wrapper addSubview:cell];

    UITableView *nested=Table();
    id nestedOwner=Owner(CSListCornerPageSession,nested);
    nested.window=table.window;
    [wrapper addSubview:nested];
    UITableViewCell *nestedCell=Cell(nested,0,0);
    CSListCornerSessionDecorate(nestedCell,nested,nestedCell.path,nestedOwner);

    HookSessionViewportLayout(owner,^{});
    HookSessionTableLayout(table,^{
        cell.contentView.frame=CGRectMake(0,0,390,84);
        nestedCell.contentView.frame=CGRectMake(0,0,390,92);
    });
    Check(Background(cell).frame.size.height==84,@"post-layout repair reaches an attached cell inside the native wrapper");
    Check(Background(nestedCell).frame.size.height==60,@"post-layout repair stops at a separately owned nested table");
    Check(table.visibleCellReads==0 && nested.visibleCellReads==0,@"wrapped cells are repaired without a visible-cell query");
}

@interface ListOwnerProbeTable : UITableView
@property(nonatomic) NSUInteger responderReads;
@end
@implementation ListOwnerProbeTable
- (id)nextResponder {
    self.responderReads++;
    return [super nextResponder];
}
@end

@interface ListSelectionProbeCell : UITableViewCell
@property(nonatomic,strong) UIView *selectedBackgroundView;
@end
@implementation ListSelectionProbeCell @end

static void SharedCellLayoutScopeTests(void) {
    Configure();
    ListOwnerProbeTable *session=[[ListOwnerProbeTable alloc] initWithFrame:CGRectMake(0,0,390,700)];
    Owner(CSListCornerPageSession,session);
    UITableViewCell *cell=Cell(session,0,0);
    UIView *line=View(UIView.class,CGRectMake(0,59.5,390,.5));
    [cell.contentView addSubview:line];
    HookMMTableViewCellLayout(cell);
    Check(session.responderReads<=1 && !line.hidden && session.queries==0,@"shared cell layout excludes the session page after one ownership check");

    UITableView *discover=Table();
    Owner(CSListCornerPageDiscover,discover);
    ListSelectionProbeCell *selection=[[ListSelectionProbeCell alloc] initWithFrame:cell.frame];
    selection.path=Path(0,0);
    selection.contentView.frame=selection.bounds;
    selection.selectedBackgroundView=View(UIView.class,selection.bounds);
    [selection addSubview:selection.selectedBackgroundView];
    [discover addSubview:selection];
    HookMMTableViewCellLayout(selection);
    Check(selection.selectedBackgroundView.layer.mask!=nil,@"Discover cell fills only its rounded selection surface");
    [session addSubview:selection];
    HookMMTableViewCellLayout(selection);
    Check(selection.selectedBackgroundView.layer.mask==nil,@"reuse on the session page releases the plugin selection mask");
}

@interface RestoreHookedTable : UITableView
@property(nonatomic) NSUInteger paintCalls;
@end
@implementation RestoreHookedTable
- (void)setBackgroundColor:(UIColor *)color {
    self.paintCalls++;
    HookSessionTableColor(self,^{[super setBackgroundColor:color];});
}
- (void)setBackgroundView:(UIView *)view {
    self.paintCalls++;
    HookSessionTableBackground(self,^{[super setBackgroundView:view];});
}
@end
static void SessionRestorePaintTests(void) {
    Configure();RestoreHookedTable *table=[[RestoreHookedTable alloc] initWithFrame:CGRectMake(0,0,390,700)];
    id owner=Owner(CSListCornerPageSession,table);table.window=[UIWindow new];table.throwsOnQuery=YES;
    table.traitCollection.userInterfaceStyle=UIUserInterfaceStyleLight;HookSessionViewportLayout(owner,^{});
    NSUInteger count=table.paintCalls;
    table.backgroundColor=UIColor.blackColor;
    UIView *replacement=View(UIView.class,table.bounds);replacement.backgroundColor=UIColor.blackColor;table.backgroundView=replacement;
    Check(table.paintCalls-count<8 && [table.backgroundColor isEqual:CSListCornerCanvasColor()] && [replacement.backgroundColor isEqual:CSListCornerCanvasColor()],@"real hooked setter recursion is bounded and original background identity is retained");
    UIView *normal=CSListCornerSectionView(owner,table,nil,2,CSListCornerPageSession,NO);[table addSubview:normal];
    UIColor *custom=[UIColor colorWithRed:.2 green:.3 blue:.4 alpha:.5];
    [FixtureConfiguration saveColor:custom redKey:kNormalSessionTopMarginLightBgColorRedKey greenKey:kNormalSessionTopMarginLightBgColorGreenKey blueKey:kNormalSessionTopMarginLightBgColorBlueKey alphaKey:kNormalSessionTopMarginLightBgColorAlphaKey];
    RestorePost(UIApplicationWillResignActiveNotification,nil);RestorePost(UIApplicationDidBecomeActiveNotification,nil);
    Check(Near(normal.backgroundColor.red,.2) && Near(normal.backgroundColor.alpha,.5),@"custom normal gap color survives foreground with original alpha");
    normal.backgroundColor=UIColor.blackColor;[normal layoutSubviews];
    Check(Near(normal.backgroundColor.red,.2),@"owned gap repairs paint after its own later native layout");
    for(NSUInteger index=0;index<30;index++) {HookSessionTableLayout(table,^{});table.backgroundColor=UIColor.blackColor;}
    Check(table.queries==0 && table.reloads==0,@"repeated native overwrites on empty group perform no model read or reload");
    Check([table.backgroundColor isEqual:CSListCornerCanvasColor()] && [replacement.backgroundColor isEqual:CSListCornerCanvasColor()],@"empty foreground viewport retains the entire canvas");
    NSUInteger tableDraws=table.displayInvalidations,backingDraws=replacement.displayInvalidations,gapDraws=normal.displayInvalidations;
    RestorePost(UIApplicationWillResignActiveNotification,nil);RestorePost(UIApplicationDidBecomeActiveNotification,nil);
    Check(table.displayInvalidations>tableDraws,@"foreground invalidates stale canvas rendering even when color properties already match");
    Check(replacement.displayInvalidations>backingDraws,@"foreground invalidates existing backing without replacing its identity");
    Check(normal.displayInvalidations>gapDraws,@"foreground invalidates owned gap rendering without changing its height");
    Configure();
}
