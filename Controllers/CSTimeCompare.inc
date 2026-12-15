// One row per pair of excerpts. Equal-height columns keep their times aligned
// even when one of the messages spans several lines.
- (void)moveComparison:(NSInteger)delta {
    if (!self.valid || self.comparisonRows.count<3) return;
    NSInteger next=MAX(0,MIN((NSInteger)self.comparisonRows.count-2,self.comparePosition+delta));
    if (next==self.comparePosition) return;
    self.comparePosition=next;
    [self showComparison:self.comparisonRows];
}
- (void)slideComparison:(UISwipeGestureRecognizer *)gesture {
    [self moveComparison:gesture.direction==UISwipeGestureRecognizerDirectionLeft ? 1 : -1];
}
- (UIView *)comparisonCell:(NSDictionary *)item color:(UIColor *)color {
    if (!item) return CTCard([UIView new],CTSurface(),0,0);
    NSString *name=[self name:item[@"senderID"]];
    NSString *time=[NSDateFormatter localizedStringFromDate:item[@"date"] dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle];
    UILabel *author=CTLabel(name,13,UIFontWeightMedium,color);
    author.numberOfLines=1;
    UILabel *clock=CTLabel(time,12,UIFontWeightRegular,CTMuted());
    [clock setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *head=CTStack(@[author,clock],4,YES);
    UILabel *body=CTLabel(item[@"body"],15,UIFontWeightRegular,CTInk());
    UIView *pad=[UIView new];
    [pad setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisVertical];
    UIView *card=CTCard(CTStack(@[head,body,pad],9,NO),CTSurface(),13,0);
    [self linkPhrase:item toCard:card heading:name];
    return card;
}
- (void)showComparison:(NSArray *)rows {
    self.comparisonRows=rows;
    if (self.sections.count>1) {
        [self.sections removeLastObject]; [self.headers removeLastObject];
    }
    [self groupTitle:nil];
    if (!rows.count) {
        [self add:@"没有找到同日的文字记录" icon:@"calendar" detail:@"可以选择另一个月日。" action:nil];
    } else {
        __weak typeof(self) weak=self;
        NSInteger first=MIN(self.comparePosition,MAX(0,(NSInteger)rows.count-2));
        NSArray *pair=[rows subarrayWithRange:NSMakeRange(first,MIN(2,rows.count))];
        UIStackView *layout=CTStack(@[],12,NO);
        if (rows.count>2) {
            UIButton *next=CTButton(@"",@"chevron.right",NO,^{[weak moveComparison:1];});
            UIButton *prev=CTButton(@"",@"chevron.left",NO,^{[weak moveComparison:-1];});
            prev.enabled=first>0;next.enabled=first+2<(NSInteger)rows.count;
            prev.accessibilityLabel=@"较近一年"; next.accessibilityLabel=@"较早一年";
            for (UIButton *b in @[next,prev]) [b.widthAnchor constraintEqualToConstant:48].active=YES;
            NSString *title=[NSString stringWithFormat:@"%@  ↔  %@",[self phraseDate:pair[0][@"day"] pattern:@"yyyy"],
                [self phraseDate:pair[1][@"day"] pattern:@"yyyy"]];
            UILabel *years=CTLabel(title,18,UIFontWeightSemibold,CTAccent()); years.textAlignment=NSTextAlignmentCenter;
            [layout addArrangedSubview:CTStack(@[prev,years,next],12,YES)];
        }
        UIStackView *columns=CTStack(@[],10,YES);columns.distribution=UIStackViewDistributionFillEqually;
        NSArray *colors=@[CTAccent(),CTColor(0x994e30,0xf7b997)];
        NSArray *backgrounds=@[CTColor(0xddece3,0x213e34),CTColor(0xf8ead8,0x482e21)];
        NSUInteger count=MAX([pair.firstObject[@"messages"] count],[pair.lastObject[@"messages"] count]);
        NSMutableArray *aligned=[NSMutableArray array];
        for (NSUInteger i=0;i<pair.count;i++) {
            NSDictionary *entry=pair[i]; NSDate *date=entry[@"day"];
            UILabel *year=CTLabel([self phraseDate:date pattern:@"yyyy"],30,UIFontWeightSemibold,colors[i]);
            year.textAlignment=NSTextAlignmentCenter;
            year.font=[UIFont fontWithName:@"Georgia-Bold" size:28] ?: year.font;
            UILabel *week=CTLabel([self phraseDate:date pattern:@"EEEE"],14,UIFontWeightMedium,colors[i]);
            week.textAlignment=NSTextAlignmentCenter;
            year.textColor=week.textColor=i ? CTColor(0x934425,0x934425) : CTColor(0x165646,0x165646);
            UIStackView *heading=CTStack(@[year,week],6,NO);
            heading.layoutMargins=UIEdgeInsetsMake(14,4,27,4);
            heading.layoutMarginsRelativeArrangement=YES;
            UIView *mast=CTCard(heading,backgrounds[i],0,0);
            UIImageView *landscape=[[UIImageView alloc] initWithImage:CTArt(i?@"autumn":@"summer")];
            landscape.frame=mast.bounds;
            landscape.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
            [mast insertSubview:landscape atIndex:0];
            UIStackView *col=CTStack(@[mast],1,NO);
            NSArray *items=entry[@"messages"];
            for (NSUInteger j=0;j<count;j++) {
                UIView *cell=[self comparisonCell:j<items.count?items[j]:nil color:colors[i]];
                [col addArrangedSubview:cell];
            }
            NSString *label=[NSString stringWithFormat:@"%@ 条 · 看当天",entry[@"count"]];
            UIButton *open=CTButton(label,nil,NO,^{if (weak.valid) [weak openDay:date];});
            open.titleLabel.adjustsFontSizeToFitWidth=YES;open.titleLabel.minimumScaleFactor=.76;
            UIButtonConfiguration *style=open.configuration;
            style.baseForegroundColor=colors[i];style.baseBackgroundColor=backgrounds[i];
            style.cornerStyle=UIButtonConfigurationCornerStyleMedium;open.configuration=style;
            [col addArrangedSubview:CTCard(open,CTSurface(),10,0)];
            [columns addArrangedSubview:CTCard(col,CTColor(0xe3e8e3,0x303c39),0,18)];
            if (i==0) [aligned addObjectsFromArray:col.arrangedSubviews];
            else for (NSUInteger n=0;n<aligned.count;n++) {
                UIView *mate=aligned[n];
                [col.arrangedSubviews[n].heightAnchor constraintEqualToAnchor:mate.heightAnchor].active=YES;
            }
        }
        [layout addArrangedSubview:columns];
        if (rows.count>2) for (NSNumber *direction in @[@(UISwipeGestureRecognizerDirectionLeft),@(UISwipeGestureRecognizerDirectionRight)]) {
            UISwipeGestureRecognizer *pan=[[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(slideComparison:)];
            pan.direction=direction.unsignedIntegerValue;
            [layout addGestureRecognizer:pan];
        }
        [self addView:layout];
    }
    self.status=@"按当前设备可读的同月同日记录对照，每年最多展示前 3 条文字。点按查看原文，长按可加入时光机。";
    [self.tableView reloadData];
}
