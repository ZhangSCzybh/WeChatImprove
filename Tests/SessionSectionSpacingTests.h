// WeChat's modern main table uses section 0 for banners, 1 for pinned sessions,
// and 2 for normal sessions. Keep the legacy section-0 gap while asserting the
// actual session sections with unequal settings so a role swap cannot hide.
static void SessionSectionSpacingTests(void) {
    NSDictionary *saved=FixtureDefaults.values.copy;
    Configure();
    UIColor *pinnedLight=[UIColor colorWithRed:.1 green:.3 blue:.8 alpha:.6];
    UIColor *pinnedDark=[UIColor colorWithRed:.2 green:.4 blue:.9 alpha:.7];
    UIColor *normalLight=[UIColor colorWithRed:.8 green:.2 blue:.1 alpha:.4];
    UIColor *normalDark=[UIColor colorWithRed:.9 green:.3 blue:.2 alpha:.5];
    [FixtureConfiguration saveColor:pinnedLight redKey:kTopSessionTopMarginLightBgColorRedKey greenKey:kTopSessionTopMarginLightBgColorGreenKey blueKey:kTopSessionTopMarginLightBgColorBlueKey alphaKey:kTopSessionTopMarginLightBgColorAlphaKey];
    [FixtureConfiguration saveColor:pinnedDark redKey:kTopSessionTopMarginDarkBgColorRedKey greenKey:kTopSessionTopMarginDarkBgColorGreenKey blueKey:kTopSessionTopMarginDarkBgColorBlueKey alphaKey:kTopSessionTopMarginDarkBgColorAlphaKey];
    [FixtureConfiguration saveColor:normalLight redKey:kNormalSessionTopMarginLightBgColorRedKey greenKey:kNormalSessionTopMarginLightBgColorGreenKey blueKey:kNormalSessionTopMarginLightBgColorBlueKey alphaKey:kNormalSessionTopMarginLightBgColorAlphaKey];
    [FixtureConfiguration saveColor:normalDark redKey:kNormalSessionTopMarginDarkBgColorRedKey greenKey:kNormalSessionTopMarginDarkBgColorGreenKey blueKey:kNormalSessionTopMarginDarkBgColorBlueKey alphaKey:kNormalSessionTopMarginDarkBgColorAlphaKey];

    NSArray *values=@[@0,@10,@50];
    NSArray *rowFixtures=@[@[@1,@2,@3],@[@1,@0,@3],@[@1,@2,@0],@[@0,@0,@0]];
    for(NSNumber *pinned in values) for(NSNumber *normal in values) {
        [FixtureConfiguration saveNumber:pinned.doubleValue forKey:kListTopSessionTopMarginKey];
        [FixtureConfiguration saveNumber:normal.doubleValue forKey:kListNormalSessionTopMarginKey];
        for(NSInteger domain=0;domain<2;domain++) for(NSArray *rows in rowFixtures) {
            UITableView *table=Table();id owner=Owner(CSListCornerPageSession,table);
            table.rows=rows;table.throwsOnQuery=YES;
            UIUserInterfaceStyle style=domain==0 ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
            table.traitCollection.userInterfaceStyle=style;
            void (^run)(void)=^{
                for(NSInteger section=0;section<3;section++) {
                    CGFloat gap=section==2 ? normal.doubleValue : pinned.doubleValue;
                    UIColor *color=section==2 ? (domain==0 ? normalLight : normalDark) : (domain==0 ? pinnedLight : pinnedDark);
                    CGFloat firstHeight=0;CGRect firstFrame=CGRectZero;UIColor *firstColor=nil;
                    BOOL headersMatch=YES,viewsMatch=YES,colorsMatch=YES,repeatedStable=YES;
                    for(NSUInteger request=0;request<3;request++) {
                        CGFloat height=HookSessionHeader(owner,table,section);
                        UIView *view=CSListCornerSectionView(owner,table,nil,section,CSListCornerPageSession,NO);
                        headersMatch=headersMatch && Near(height,7+gap);
                        viewsMatch=viewsMatch && view && CGRectEqualToRect(view.frame,CGRectMake(0,0,390,gap));
                        colorsMatch=colorsMatch && Near(view.backgroundColor.red,color.red) && Near(view.backgroundColor.green,color.green) && Near(view.backgroundColor.blue,color.blue) && Near(view.backgroundColor.alpha,color.alpha);
                        if(request==0) { firstHeight=height;firstFrame=view.frame;firstColor=view.backgroundColor; }
                        else repeatedStable=repeatedStable && Near(height,firstHeight) && CGRectEqualToRect(view.frame,firstFrame) && [view.backgroundColor isEqual:firstColor];
                    }
                    NSString *context=[NSString stringWithFormat:@"session section %ld, pinned %@ / normal %@, %@ indices, rows [%@]",(long)section,pinned,normal,domain==0 ? @"native" : @"display",[rows componentsJoinedByString:@","]];
                    Check(headersMatch,[context stringByAppendingString:@": header adds only this section's gap to native height"]);
                    Check(viewsMatch,[context stringByAppendingString:@": owned gap has the configured role's exact geometry"]);
                    Check(colorsMatch,[context stringByAppendingString:@": owned gap has the configured role's theme color"]);
                    Check(repeatedStable,[context stringByAppendingString:@": repeated header/view requests do not accumulate spacing or alter color"]);
                }
                Check(CSGroupUsesNativeIndices(table)==(domain==0),@"session gap requests preserve native/display index scope");
            };
            if(domain==0)CSGroupWithNativeIndices(table,run);else CSGroupWithDisplayIndices(table,run);
            Check(table.queries==0 && table.reloads==0 && table.originalCalls==9,@"session gap callbacks, including empty sections, call original once per request without table queries or reloads");
        }
    }
    FixtureDefaults.values=saved.mutableCopy;
    [FixtureConfiguration invalidate];
}
