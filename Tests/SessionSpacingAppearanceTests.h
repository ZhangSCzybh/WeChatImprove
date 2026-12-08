// Exercise the real appearance hook and production invalidation against a table
// that caches delegate heights until an update transaction completes.
@interface SessionSpacingCachingTable : UITableView
@property(nonatomic,strong) id owner;
@property(nonatomic) CGFloat cachedPinned,cachedNormal;
@end
@implementation SessionSpacingCachingTable
- (CGFloat)originalHeight { self.originalCalls++;return 0; }
- (void)endUpdates {
    [super endUpdates];
    self.cachedPinned=HookSessionHeader(self.owner,self,1);
    self.cachedNormal=HookSessionHeader(self.owner,self,2);
}
@end
static void SessionSpacingAppearanceTests(void) {
    NSDictionary *saved=FixtureDefaults.values.copy;
    Configure();
    [FixtureConfiguration saveNumber:0 forKey:kListTopSessionTopMarginKey];
    [FixtureConfiguration saveNumber:0 forKey:kListNormalSessionTopMarginKey];
    SessionSpacingCachingTable *table=[[SessionSpacingCachingTable alloc] initWithFrame:CGRectMake(0,0,390,700)];
    id owner=Owner(CSListCornerPageSession,table);table.owner=owner;
    table.window=[UIWindow new];table.throwsOnQuery=YES;
    __block NSUInteger nativeAppearances=0;
    void (^appear)(void)=^{HookSessionDidAppear(owner,^{nativeAppearances++;});};
    appear();
    Check(table.begins==0 && table.ends==0,@"cold appearance records initial spacing without opening another layout transaction");
    [FixtureConfiguration saveNumber:50 forKey:kListTopSessionTopMarginKey];
    [FixtureConfiguration saveNumber:10 forKey:kListNormalSessionTopMarginKey];
    HookSessionViewportLayout(owner,^{});
    Check(table.begins==0 && table.ends==0 && table.cachedPinned==0 && table.cachedNormal==0,@"settings/layout alone do not reenter table updates; cached heights await page appearance");
    __block BOOL reentered=NO;
    table.onBeginUpdates=^{reentered=YES;appear();};
    appear();table.onBeginUpdates=nil;
    Check(reentered && table.begins==1 && table.ends==1 && table.cachedPinned==50 && table.cachedNormal==10,@"returning from settings remeasures both cached heights exactly once, even with nested appearance");
    for(NSUInteger n=0;n<20;n++) { [FixtureConfiguration invalidate];appear();HookSessionViewportLayout(owner,^{}); }
    Check(table.begins==1 && table.ends==1,@"stable chat returns, layout and unrelated defaults invalidation never repeat the spacing update");

    table.hasUncommittedUpdates=YES;
    [FixtureConfiguration saveNumber:10 forKey:kListTopSessionTopMarginKey];appear();
    Check(table.begins==1 && table.cachedPinned==50,@"uncommitted reorder/drop updates defer spacing without consuming the pending values");
    table.hasUncommittedUpdates=NO;appear();
    Check(table.begins==2 && table.ends==2 && table.cachedPinned==10,@"next safe appearance applies deferred spacing");
    [FixtureConfiguration saveNumber:50 forKey:kListNormalSessionTopMarginKey];
    table.window=nil;appear();
    Check(table.begins==2,@"detached table never opens an update transaction");
    table.window=[UIWindow new];
    HookSessionTableLayout(table,^{appear();});
    Check(table.begins==2,@"appearance nested inside native table layout cannot open a second transaction");
    appear();Check(table.begins==3 && table.cachedNormal==50,@"detached/layout deferral preserves pending normal spacing");

    CSGroupListAdapter *adapter=[CSGroupListAdapter new];adapter.active=YES;table.groupAdapter=adapter;
    [FixtureConfiguration saveNumber:0 forKey:kListTopSessionTopMarginKey];appear();
    Check(table.begins==3,@"compatibility projection is not mistaken for a native table geometry update");
    adapter.usesNativeSessionModel=YES;adapter.changeDepth=1;appear();
    Check(table.begins==3,@"active group data transaction preserves its ownership of table updates");
    adapter.changeDepth=0;appear();
    Check(table.begins==4 && table.ends==4 && table.cachedPinned==0,@"native grouping applies pending explicit-zero spacing after its data transaction ends");

    [FixtureConfiguration saveEnabled:NO];appear();
    Check(table.begins==5 && table.cachedPinned==0 && table.cachedNormal==0,@"disabling list corners invalidates cached section heights once");
    [FixtureConfiguration saveNumber:50 forKey:kListTopSessionTopMarginKey];appear();
    Check(table.begins==5,@"editing inactive spacing does not trigger table updates");
    [FixtureConfiguration saveEnabled:YES];appear();
    Check(table.begins==6 && table.ends==6 && table.cachedPinned==50 && table.cachedNormal==50,@"reenabling corners measures current persisted spacing once");
    Check(table.queries==0 && table.reloads==0 && table.visibleCellReads==0 && nativeAppearances>20,@"appearance refresh preserves native callbacks and never queries rows, reloads data or reads visibleCells");
    table.owner=nil;table.window=nil;
    FixtureDefaults.values=saved.mutableCopy;[FixtureConfiguration invalidate];
}
