// Included inside CSHistoryPage. These layouts only consume its current,
// privacy-filtered snapshot. Section changes never start another history read.
extern UIView *CSTimeYearNotes(NSArray<NSString *> *notes);

static UIColor *ReportOrange(void) {return CTColor(0xce5b34,0xf1a078);}
static UILabel *ReportText(NSString *text,CGFloat size,UIColor *color) {
    UILabel *label=CTLabel(text,size,UIFontWeightMedium,color);
    label.numberOfLines=1;
    label.adjustsFontSizeToFitWidth=YES;
    label.minimumScaleFactor=.72;
    label.lineBreakMode=NSLineBreakByTruncatingTail;
    return label;
}
static UILabel *ReportCenter(NSString *text,CGFloat size,UIColor *color) {
    UILabel *label=ReportText(text,size,color);
    label.textAlignment=NSTextAlignmentCenter;
    return label;
}
static UILabel *ReportBookLine(NSString *text,CGFloat size) {
    UILabel *label=CTLabel(text,size,UIFontWeightMedium,CTInk());
    label.font=CTSerif(size);
    label.numberOfLines=0;
    label.textAlignment=NSTextAlignmentCenter;
    return label;
}
static NSString *ReportNumber(NSUInteger n) {
    return [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle];
}
static UIStackView *ReportColumns(NSArray<UIView *> *views,CGFloat gap) {
    UIStackView *row=CTStack(views,gap,YES);
    row.distribution=UIStackViewDistributionFillEqually;
    return row;
}
static UIStackView *ReportRow(NSArray<UIView *> *views,CGFloat gap) {
    UIStackView *row=CTStack(views,gap,YES);
    row.alignment=UIStackViewAlignmentCenter;
    return row;
}
static UIImageView *ReportSymbol(NSString *icon,CGFloat point,UIColor *color) {
    UIImageView *view=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:icon
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:point weight:UIImageSymbolWeightMedium]]];
    view.tintColor=color;
    view.contentMode=UIViewContentModeScaleAspectFit;
    [view setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return view;
}
static NSString *ReportDate(NSDate *day,NSCalendar *calendar,NSString *pattern) {
    NSDateFormatter *f=[NSDateFormatter new];
    f.locale=[NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    f.calendar=calendar;
    f.timeZone=calendar.timeZone;
    f.dateFormat=pattern;
    return [f stringFromDate:day] ?: @"";
}
static UIView *ReportRule(void) {
    UIView *v=[UIView new];
    v.backgroundColor=[CTMuted() colorWithAlphaComponent:.18];
    [v.heightAnchor constraintEqualToConstant:.7].active=YES;
    return v;
}
static UIView *ReportCard(NSArray<UIView *> *views,CGFloat gap) {
    return CTCard(CTStack(views,gap,NO),CTSurface(),16,19);
}
- (void)displayHeatColor:(NSString *)key {
    self.tint=CSTimeHeatColor(key);
    CSTimeRecolorActivityChart(self.heatChart,self.tint);
    self.heatSelectionLabel.text=[NSString stringWithFormat:@"%@ · 同步首页",CSTimeHeatName(key)];
    for (UIButton *button in self.heatSwatches) {
        button.selected=[button.accessibilityIdentifier isEqual:key];
        button.accessibilityTraits=UIAccessibilityTraitButton | (button.selected ? UIAccessibilityTraitSelected : 0);
    }
    for (NSInteger i=0;i<5;i++) [self.heatChart.superview viewWithTag:710+i].backgroundColor=self.tint;
}
- (void)selectHeatColor:(NSString *)key {
    if (!self.valid || ![self.mode isEqual:@"heat"] || ![CSTimeHeatKeys() containsObject:key]) return;
    if ([key isEqual:CSTimeHeatSelection(self.config)]) { [self displayHeatColor:key]; return; }
    NSString *account=self.config[@"account"], *chat=self.config[@"conversation"];
    __block BOOL saved=NO;
    CSBackupPerformAtAccountEpoch(self.epoch,^{
        if (!self.valid) return;
        NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
        NSMutableDictionary *entry=[CSTimeEntry(d,account,chat) mutableCopy];
        entry[@"heatColor"]=key;
        saved=entry && CSTimeSaveEntry(d,entry);
    });
    if (!saved) {
        self.heatSelectionLabel.text=@"配色未保存，请稍后重试。";
        return;
    }
    [self displayHeatColor:key];
    [NSNotificationCenter.defaultCenter postNotificationName:CSTimeHeatColorChanged object:nil
        userInfo:@{@"account":account,@"conversation":chat,@"heatColor":key}];
}
- (void)heatPalette {
    [self groupTitle:nil];
    UILabel *label=ReportText(@"",13,CTAccent());
    label.textAlignment=NSTextAlignmentRight;
    self.heatSelectionLabel=label;
    UIView *title=ReportRow(@[CTLabel(@"热力图配色",17,UIFontWeightSemibold,CTInk()),[UIView new],label],4);
    UIStackView *palette=CTStack(@[title],8,NO);
    NSMutableArray *buttons=[NSMutableArray array];
    UIStackView *row=nil;
    __weak typeof(self) weak=self;
    UIImageSymbolConfiguration *size=[UIImageSymbolConfiguration configurationWithPointSize:27 weight:UIImageSymbolWeightMedium];
    UIImage *circle=[UIImage systemImageNamed:@"circle.fill" withConfiguration:size];
    UIImage *selected=[UIImage systemImageNamed:@"checkmark.circle.fill" withConfiguration:size];
    for (NSString *key in CSTimeHeatKeys()) {
        if (buttons.count%6==0) {
            row=ReportColumns(@[],0);
            [row.heightAnchor constraintEqualToConstant:44].active=YES;
            [palette addArrangedSubview:row];
        }
        UIButton *button=[UIButton buttonWithType:UIButtonTypeCustom];
        button.tintColor=CSTimeHeatColor(key);
        button.accessibilityLabel=CSTimeHeatName(key);
        button.accessibilityIdentifier=key;
        [button setImage:circle forState:UIControlStateNormal];
        [button setImage:selected forState:UIControlStateSelected];
        [button addAction:[UIAction actionWithHandler:^(__unused UIAction *a){[weak selectHeatColor:key];}]
            forControlEvents:UIControlEventTouchUpInside];
        [row addArrangedSubview:button];
        [buttons addObject:button];
    }
    self.heatSwatches=buttons;
    [self addView:CTCard(palette,CTSurface(),16,19)];
    [self displayHeatColor:CSTimeHeatSelection(self.config)];
}
- (void)heat {
    CSTimeHistoryIndex *r=self.index;
    [self groupTitle:nil];
    NSString *other=self.group ? @"其他成员" : [self name:self.config[@"conversation"]];
    UISegmentedControl *filter=[[UISegmentedControl alloc] initWithItems:@[@"全部消息",@"我发送的",
        other.length<=5 ? [other stringByAppendingString:@"发送的"] : @"对方发送的"]];
    filter.selectedSegmentIndex=self.filter;
    filter.selectedSegmentTintColor=CTSurface();
    [filter setTitleTextAttributes:@{NSForegroundColorAttributeName:CTAccent()} forState:UIControlStateSelected];
    [filter setTitleTextAttributes:@{NSForegroundColorAttributeName:CTMuted()} forState:UIControlStateNormal];
    __weak typeof(self) weak=self;
    [filter addAction:[UIAction actionWithHandler:^(UIAction *a){
        if (!weak.valid) return;
        weak.filter=[(UISegmentedControl *)a.sender selectedSegmentIndex];
        [weak render];
    }] forControlEvents:UIControlEventValueChanged];
    NSMutableArray *days=[NSMutableArray array];
    for(NSDate *d=r.start;[d compare:r.end]==NSOrderedAscending;d=[r.calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:d options:0]) {
        [days addObject:d];
        if (days.count>=366) break;
    }
    NSString *range=[NSString stringWithFormat:@"%@ — %@",ReportDate(days.firstObject,r.calendar,@"MM.dd"),ReportDate(days.lastObject,r.calendar,@"MM.dd")];
    UIStackView *title=ReportRow(@[ReportText(range,16,CTInk()),[UIView new],ReportText(@"少",12,CTMuted())],4);
    for (NSInteger i=0;i<5;i++) {
        UIView *swatch=[UIView new];swatch.tag=710+i;swatch.alpha=.08+.23*i;
        swatch.layer.cornerRadius=3;
        [swatch.widthAnchor constraintEqualToConstant:12].active=YES;
        [swatch.heightAnchor constraintEqualToConstant:12].active=YES;
        [title addArrangedSubview:swatch];
    }
    [title addArrangedSubview:ReportText(@"多",12,CTMuted())];
    UIView *chart=CSTimeActivityChart(r,days,self.filter,self.tint,^(NSDate *d){
        if (weak.valid) [weak openDay:d];
    });
    self.heatChart=(UIScrollView *)chart;
    NSString *day=[NSString stringWithFormat:@"%@ 最热闹，共 %@ 条消息",ReportDate(r.peakDay,r.calendar,@"M 月 d 日"),ReportNumber([r.days[r.peakDay] unsignedIntegerValue])];
    UIView *peak=ReportRow(@[ReportSymbol(@"flame",15,ReportOrange()),ReportText(day,14,CTInk()),[UIView new],ReportSymbol(@"chevron.right",13,CTMuted())],7);
    CTTap(peak,^{if (weak.valid) [weak openDay:weak.index.peakDay];});
    NSArray *labels=@[@"聊过天",@"全部消息",@"最长连续"];
    NSArray *values=@[Quantity(r.days.count,@"天"),Quantity(r.total,@"条"),Quantity(r.longest,@"天")];
    UIStackView *stats=ReportColumns(@[],6);
    for (NSInteger i=0;i<3;i++)
        [stats addArrangedSubview:CTStack(@[ReportCenter(values[i],20,i ? CTInk() : CTAccent()),ReportCenter(labels[i],12,CTMuted())],8,NO)];
    [self addView:CTStack(@[filter,ReportCard(@[title,chart,ReportRule(),peak],10),CTCard(stats,CTSurface(),18,20)],14,NO)];
    [self heatPalette];
    self.status=[self.status stringByAppendingFormat:@" 左右滑动查看日期，点选一格查看当天记录。统计数字包含%@消息。聊天高峰 %02lu:00 – %02lu:00，有 %@聊到凌晨。",
         self.group ? @"所有成员" : @"双方",(unsigned long)r.peakHour,(unsigned long)r.peakHour+1,Quantity(r.lateDays.count,@"天")];
}

#pragma mark - Conversation report

// Draw daily totals for short ranges. For longer ranges display the complete
// bucketed series produced by the worker, including initially empty periods.
- (UIView *)reportSummary {
    CSTimeHistoryIndex *r=self.index;
    NSArray *counts=r.report.trendCounts,*dates=r.report.trendDates;
    if (self.length==30 && !self.year) {
        NSMutableArray *daily=[NSMutableArray array],*ticks=[NSMutableArray array];
        for(NSInteger i=0;i<30;i++){
            NSDate *day=[r.calendar dateByAddingUnit:NSCalendarUnitDay value:i toDate:r.start options:0];
            [daily addObject:r.days[day] ?: @0]; [ticks addObject:day];
        }
        counts=daily; dates=ticks;
    }
    UILabel *number=ReportText(ReportNumber(r.total),35,CTInk());
    number.font=[UIFont systemFontOfSize:35 weight:UIFontWeightBold];
    UIStackView *caption=CTStack(@[ReportText([@"有聊天的日子　" stringByAppendingString:Quantity(r.days.count,@"天")],13,CTMuted()),
        ReportText([@"最长连续聊天　" stringByAppendingString:Quantity(r.longest,@"天")],13,CTMuted())],8,NO);
    caption.alignment=UIStackViewAlignmentTrailing;
    UIView *head=ReportRow(@[CTStack(@[ReportText(@"消息总量",14,CTMuted()),number],4,NO),[UIView new],caption],6);
    if (!dates.count) return ReportCard(@[head],0);
    NSUInteger peak=MAX(1,[[counts valueForKeyPath:@"@max.self"] unsignedIntegerValue]);
    UIStackView *bars=ReportColumns(@[],2);
    [bars.heightAnchor constraintEqualToConstant:103].active=YES;
    UILabel *message=ReportCenter(@"",12,ReportOrange());
    __weak UIStackView *weakBars=bars;
    NSDate *last=r.start.timeIntervalSince1970<=1 ? r.lastDate : [r.end dateByAddingTimeInterval:-1];
    for (NSUInteger i=0;i<counts.count;i++) {
        NSUInteger count=[counts[i] unsignedIntegerValue];
        UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom];
        UIView *bar=[UIView new]; bar.userInteractionEnabled=NO;
        bar.translatesAutoresizingMaskIntoConstraints=NO;bar.layer.cornerRadius=3;
        bar.backgroundColor=count==peak ? CTColor(0xe38053,0xf2a57e) :
            [CTAccent() colorWithAlphaComponent:!count ? .15 : i<counts.count/2 ? .43 : .94];
        [b addSubview:bar];
        [NSLayoutConstraint activateConstraints:@[
            [bar.centerXAnchor constraintEqualToAnchor:b.centerXAnchor],
            [bar.widthAnchor constraintEqualToAnchor:b.widthAnchor multiplier:.84],
            [bar.heightAnchor constraintEqualToConstant:MAX(3,100.*count/peak)],
            [bar.bottomAnchor constraintEqualToAnchor:b.bottomAnchor]]];
        NSDate *end=i+1<dates.count ? [dates[i+1] dateByAddingTimeInterval:-1] : last;
        NSString *span=ReportDate(dates[i],r.calendar,@"yyyy.MM.dd");
        if (![r.calendar isDate:dates[i] inSameDayAsDate:end])
            span=[span stringByAppendingFormat:@" – %@",ReportDate(end,r.calendar,@"yyyy.MM.dd")];
        b.accessibilityLabel=[NSString stringWithFormat:@"%@ · %@",span,Quantity(count,@"条")];
        if (count==peak && !message.text.length) message.text=b.accessibilityLabel;
        [b addAction:[UIAction actionWithHandler:^(UIAction *a){
            UIButton *button=a.sender;
            message.text=button.accessibilityLabel;
            for (UIView *v in weakBars.arrangedSubviews) v.alpha=v==button ? 1 : .48;
        }] forControlEvents:UIControlEventTouchUpInside];
        [bars addArrangedSubview:b];
    }
    NSString *pattern=[r.calendar isDate:dates.firstObject equalToDate:last toUnitGranularity:NSCalendarUnitYear] ? @"MM.dd" : @"yy.MM.dd";
    UILabel *endText=ReportText(ReportDate(last,r.calendar,pattern),12,CTMuted());
    endText.textAlignment=NSTextAlignmentRight;
    UIView *axis=ReportColumns(@[ReportText(ReportDate(dates.firstObject,r.calendar,pattern),12,CTMuted()),
        ReportCenter(ReportDate(dates[(dates.count-1)/2],r.calendar,pattern),12,CTMuted()),endText],2);
    return ReportCard(@[head,message,bars,axis],8);
}
- (UIView *)reportComparison:(NSDictionary *)counts label:(NSString *)label unit:(NSString *)unit compact:(BOOL)compact {
    NSUInteger mine=[counts[self.config[@"account"]] unsignedIntegerValue];
    NSUInteger other=[counts[self.config[@"conversation"]] unsignedIntegerValue];
    NSUInteger high=MAX(MAX(mine,other),1);
    UIStackView *track=ReportColumns(@[],6);
    for (NSInteger side=0;side<2;side++) {
        UIView *base=[UIView new];
        base.backgroundColor=CTPaper(); base.layer.cornerRadius=3.5;
        [base.heightAnchor constraintEqualToConstant:7].active=YES;
        [track addArrangedSubview:base];
        CGFloat amount=side ? other : mine;
        if (!amount) continue;
        UIView *fill=[UIView new];fill.translatesAutoresizingMaskIntoConstraints=NO;
        fill.backgroundColor=side ? CTColor(0xec996b,0xefab82) : CTAccent();
        fill.layer.cornerRadius=3.5;
        [base addSubview:fill];
        [NSLayoutConstraint activateConstraints:@[
            [fill.widthAnchor constraintEqualToAnchor:base.widthAnchor multiplier:amount/high],
            [fill.topAnchor constraintEqualToAnchor:base.topAnchor],
            [fill.bottomAnchor constraintEqualToAnchor:base.bottomAnchor],
            side ? [fill.leadingAnchor constraintEqualToAnchor:base.leadingAnchor] : [fill.trailingAnchor constraintEqualToAnchor:base.trailingAnchor]]];
    }
    UILabel *left=ReportText(Quantity(mine,unit),15,CTAccent());
    UILabel *right=ReportText(Quantity(other,unit),15,ReportOrange());right.textAlignment=NSTextAlignmentRight;
    if (compact) {
        [left.widthAnchor constraintEqualToConstant:48].active=YES;
        [right.widthAnchor constraintEqualToConstant:48].active=YES;
        return CTStack(@[ReportCenter(label,12,CTMuted()),ReportRow(@[left,track,right],5)],1,NO);
    }
    return CTStack(@[ReportColumns(@[left,ReportCenter(label,14,CTInk()),right],4),track],9,NO);
}
- (UIView *)reportPeople:(BOOL)compact {
    CSTimeHistoryIndex *r=self.index;
    NSString *account=self.config[@"account"], *chat=self.config[@"conversation"], *other=[self name:chat];
    CGFloat size=compact ? 28 : 48;
    UIView *names=ReportRow(@[CTUserAvatar(account,@"我",size),ReportText(@"我",16,CTAccent()),[UIView new],
        ReportText(other,16,ReportOrange()),CTUserAvatar(chat,other,size)],8);
    NSMutableArray *content=[NSMutableArray arrayWithObject:names];
    if (compact) [content addObject:[self reportComparison:r.speakers label:@"发消息" unit:@"" compact:YES]];
    [content addObject:[self reportComparison:r.openers label:compact ? @"先开口" : @"谁先开口" unit:@"天" compact:compact]];
    if (!compact) {
        [content addObject:[self reportComparison:r.report.goodNights label:@"晚安" unit:@"条" compact:NO]];
        [content addObject:[self reportComparison:r.report.images label:@"图片" unit:@"张" compact:NO]];
        [content addObject:[self reportComparison:r.speakers label:@"消息" unit:@"条" compact:NO]];
    }
    return ReportCard(content,compact ? 8 : 21);
}
- (UIView *)reportWeekday {
    NSArray *counts=self.index.report.weekdayCounts;
    NSNumber *peak=[counts valueForKeyPath:@"@max.self"];
    NSArray *days=@[@"周一",@"周二",@"周三",@"周四",@"周五",@"周六",@"周日"];
    NSMutableArray *best=[NSMutableArray new];
    UIStackView *chart=ReportColumns(@[],6);
    [chart.heightAnchor constraintEqualToConstant:128].active=YES;
    for (NSUInteger i=0;i<counts.count;i++) {
        NSNumber *count=counts[i];
        BOOL high=[count isEqual:peak];
        if (high) [best addObject:days[i]];
        UIColor *text=high ? CTAccent() : CTMuted();
        UIView *bar=[UIView new];
        bar.backgroundColor=[CTAccent() colorWithAlphaComponent:high ? .90 : .28];
        bar.layer.cornerRadius=5;
        [bar.heightAnchor constraintEqualToConstant:MAX(2,79*count.doubleValue/MAX(1,peak.doubleValue))].active=YES;
        UIView *column=CTStack(@[[UIView new],ReportCenter(count.stringValue,12,text),bar,ReportCenter(days[i],12,text)],6,NO);
        [chart addArrangedSubview:column];
    }
    NSString *list=[best componentsJoinedByString:@"、"];
    NSString *title=[NSString stringWithFormat:@"%@最常在%@聊天",self.group?@"大家":@"我们",list];
    return ReportCard(@[CTLabel(title,18,UIFontWeightSemibold,CTInk()),
        CTLabel([NSString stringWithFormat:@"%@%@ %@ 条消息。",list,best.count>1 ? @"各有" : @"共有",peak],14,UIFontWeightRegular,CTMuted()),chart],9);
}
- (UIView *)reportBusiest {
    CSTimeHistoryIndex *r=self.index;
    __weak typeof(self) weak=self;
    UIColor *blue=CTColor(0x466886,0xa1cbee);
    UIView *peak=ReportCard(@[ReportRow(@[ReportSymbol(@"flame",15,ReportOrange()),ReportText(@"最热闹的一天",13,ReportOrange())],6),
        ReportText(ReportDate(r.peakDay,r.calendar,self.year || (self.length && self.length<=365) ? @"M 月 d 日" : @"yyyy.MM.dd"),20,CTInk()),
        ReportText([NSString stringWithFormat:@"%@ 条消息   ›",ReportNumber([r.days[r.peakDay] unsignedIntegerValue])],13,CTMuted())],9);
    CTTap(peak,^{ if (weak.valid) [weak openDay:weak.index.peakDay]; });
    NSString *span=[NSString stringWithFormat:@"%02lu:00 – %02lu:00",(unsigned long)r.peakHour,(unsigned long)r.peakHour+1];
    UIView *hour=ReportCard(@[ReportRow(@[ReportSymbol(@"moon.stars",15,blue),ReportText(@"聊天高峰",13,blue)],6),
        ReportText(span,19,CTInk()),ReportText([NSString stringWithFormat:@"有 %@ 聊到了凌晨",Quantity(r.lateDays.count,@"天")],13,CTMuted())],9);
    return ReportColumns(@[peak,hour],10);
}
- (UIView *)reportLongest {
    CSTimeConversationReport *r=self.index.report;
    if (!r.longestStart) return ReportCard(@[ReportText(@"最长的一次对话",16,CTInk()),
        CTLabel(@"暂无至少两人参与的连续对话。",14,UIFontWeightRegular,CTMuted())],6);
    NSUInteger seconds=(NSUInteger)r.longestDuration;
    NSString *duration=seconds>=3600 ? [NSString stringWithFormat:@"%lu 小时 %lu 分",(unsigned long)(seconds/3600),(unsigned long)(seconds/60%60)] :
        (seconds>=60 ? Quantity(seconds/60,@"分钟") : Quantity(seconds,@"秒"));
    BOOL same=[self.index.calendar isDate:r.longestStart inSameDayAsDate:r.longestEnd];
    NSString *detail=[NSString stringWithFormat:@"%@ – %@ · %@ 条",ReportDate(r.longestStart,self.index.calendar,@"M 月 d 日 HH:mm"),
        ReportDate(r.longestEnd,self.index.calendar,same?@"HH:mm":@"M 月 d 日 HH:mm"),ReportNumber(r.longestMessageCount)];
    UILabel *title=ReportText([@"最长的一次对话　" stringByAppendingString:duration],15,CTInk());
    UIView *row=ReportRow(@[ReportSymbol(@"clock",18,CTAccent()),CTStack(@[title,CTLabel(detail,13,UIFontWeightRegular,CTMuted())],5,NO),
        [UIView new],ReportSymbol(@"chevron.right",13,CTMuted())],10);
    UIView *card=CTCard(row,CTSurface(),15,18);
    __weak typeof(self) weak=self;
    CTTap(card,^{if (weak.valid) [weak openDay:weak.index.report.longestStart];});
    return card;
}
- (UIView *)reportRanking:(NSDictionary *)counts title:(NSString *)title limit:(NSUInteger)limit unit:(NSString *)unit {
    NSMutableArray *views=[NSMutableArray arrayWithObject:CTLabel(title,17,UIFontWeightSemibold,CTInk())];
    NSArray *ranked=[self.index ranked:counts limit:limit];
    if (!ranked.count) [views addObject:ReportText(@"暂无记录",14,CTMuted())];
    NSInteger rank=0;
    for (NSString *sender in ranked) {
        NSString *name=[self name:sender];
        UILabel *place=ReportCenter(@(++rank).stringValue,13,CTAccent());
        [place.widthAnchor constraintEqualToConstant:18].active=YES;
        NSString *summary=[NSString stringWithFormat:@"%@ %@",counts[sender],unit];
        UIView *label=ReportText(name,15,CTInk());
        if (limit>3) label=CTStack(@[label,ReportText([NSString stringWithFormat:@"%@ 天第一位发言",self.index.openers[sender] ?: @0],12,CTMuted())],3,NO);
        [views addObject:ReportRow(@[place,CTUserAvatar(sender,name,32),label,[UIView new],ReportText(summary,15,CTAccent())],9)];
    }
    return ReportCard(views,14);
}
- (UIView *)reportWords:(NSDictionary *)counts title:(NSString *)title {
    NSArray *words=[self.index ranked:counts limit:5];
    NSMutableArray *rows=[NSMutableArray arrayWithObject:CTLabel(title,16,UIFontWeightSemibold,CTInk())];
    if (!words.count) [rows addObject:CTLabel(@"暂未发现重复表达",13,UIFontWeightRegular,CTMuted())];
    for (NSString *word in words) {
        UILabel *count=ReportText([NSString stringWithFormat:@"× %@",counts[word]],13,CTAccent());
        [count setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [rows addObject:ReportRow(@[CTLabel(word,14,UIFontWeightRegular,CTInk()),[UIView new],count],2)];
    }
    return ReportCard(rows,12);
}
- (void)conversationReport {
    CSTimeHistoryIndex *index=self.index;
    CSTimeConversationReport *r=index.report;
    __weak typeof(self) weak=self;
    [self groupTitle:nil];
    NSArray *tabs=@[@"总览",self.group?@"群成员":@"我们俩",@"聊天习惯",@"常用词"];
    UIView *picker=CTTabs(tabs,self.reportTab,^(NSInteger i){
        if (!weak.valid || weak.reportTab==i) return;
        weak.reportTab=i; [weak render];
    });
    UIStackView *body=CTStack(@[picker],12,NO);
    [self addView:body];
    if (self.reportTab==0) {
        [body addArrangedSubview:[self reportSummary]];
        [body addArrangedSubview:self.group ? [self reportRanking:index.speakers title:[NSString stringWithFormat:@"%@ 位发言者 · 前三位",ReportNumber(index.speakers.count)] limit:3 unit:@"条"] : [self reportPeople:YES]];
        [body addArrangedSubview:[self reportBusiest]];
        [body addArrangedSubview:[self reportLongest]];
        self.status=[self.status stringByAppendingString:@" 点按柱形查看消息量。连续对话至少两人参与，相邻消息间隔不超过 30 分钟。"];
    } else if (self.reportTab==1) {
        if (self.group) {
            [body addArrangedSubview:[self reportRanking:r.goodNights title:@"谁说的晚安最多 · 前三位" limit:3 unit:@"条"]];
            [body addArrangedSubview:[self reportRanking:r.images title:@"谁发送的图片最多 · 前三位" limit:3 unit:@"张"]];
            [body addArrangedSubview:[self reportRanking:index.speakers title:[NSString stringWithFormat:@"%@ 位发言者 · 最多显示前 20 位",ReportNumber(index.speakers.count)] limit:20 unit:@"条"]];
        } else [body addArrangedSubview:[self reportPeople:NO]];
        [body addArrangedSubview:[self reportWeekday]];
        self.status=[self.status stringByAppendingString:@" “晚安”按含这个词的消息条数统计。"];
    } else if (self.reportTab==2) {
        [self groupTitle:@"聊天趋势"];
        if (r.trendCounts.count) [self addView:CSTimeTrendChart(index)];
        if (r.halfDays) {
            NSInteger change=(NSInteger)r.laterCount-(NSInteger)r.earlierCount;
            NSString *label=change ? [NSString stringWithFormat:@"后半段%@了 %@",change>0 ? @"增加":@"减少",Quantity(labs(change),@"条消息")] : @"前后两段消息量持平";
            [self addView:ReportCard(@[CTLabel(label,17,UIFontWeightSemibold,CTInk()),
                CTLabel([NSString stringWithFormat:@"前 %lu 天 %@  ·  后 %lu 天 %@",(unsigned long)r.halfDays,Quantity(r.earlierCount,@"条"),(unsigned long)r.halfDays,Quantity(r.laterCount,@"条")],14,UIFontWeightRegular,CTMuted())],6)];
        }
        NSMutableArray *rows=[NSMutableArray arrayWithObject:CTLabel(@"消息类型",17,UIFontWeightSemibold,CTInk())];
        for (NSNumber *type in [index.categories keysSortedByValueUsingSelector:@selector(compare:)].reverseObjectEnumerator) {
            NSString *name=CSMessageStatisticsCategoryName(type.unsignedIntegerValue);
            CGFloat ratio=[index.categories[type] doubleValue]/MAX(index.total,1);
            UIProgressView *progress=[UIProgressView new];
            progress.progress=ratio;
            progress.progressTintColor=CTAccent(); progress.trackTintColor=CTPaper();
            [rows addObject:CTStack(@[ReportRow(@[ReportText(name,14,CTInk()),[UIView new],
                ReportText(Quantity([index.categories[type] unsignedIntegerValue],@"条"),14,CTMuted())],5),progress],4,NO)];
        }
        [self groupTitle:nil]; [self addView:ReportCard(rows,13)];
    } else {
        [self groupTitle:@"常用词与口头禅"];
        NSString *them=self.group ? @"其他成员" : @"对方";
        [self addView:CTStack(@[ReportColumns(@[[self reportWords:r.myWords title:@"我的常用词"],
            [self reportWords:r.otherWords title:[them stringByAppendingString:@"的常用词"]]],10),
            [self reportWords:r.myPhrases title:@"我的口头禅"],[self reportWords:r.otherPhrases title:[them stringByAppendingString:@"的口头禅"]]],12,NO)];
        self.status=[self.status stringByAppendingString:@" 常用词和短句展示重复出现的前五项，长记录采用近似统计。"];
    }
}
- (void)activity {
    if (self.index.report) [self conversationReport];
}

#pragma mark - Year book and poster

- (UIView *)yearCover:(BOOL)limited {
    BOOL small=self.yearTab && !limited;
    UIImageView *scene=[[UIImageView alloc] initWithImage:CTArt(@"train")];
    scene.contentMode=UIViewContentModeScaleAspectFill;
    scene.clipsToBounds=YES;
    [scene setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [scene.heightAnchor constraintEqualToAnchor:scene.widthAnchor multiplier:small ? .38 : .64].active=YES;
    if (small) {
        // Keep the train in frame when the cover folds into a chapter banner.
        scene.contentMode=UIViewContentModeScaleToFill;
        scene.layer.contentsRect=CGRectMake(0,.40,1,.60);
        scene.layer.cornerRadius=14;
        return scene;
    }
    UILabel *year=ReportBookLine(@(self.year).stringValue,limited ? 46 : 65);
    year.textColor=CTColor(0x20544a,0x20544a);
    UILabel *name=ReportBookLine(limited ? @"这一年的消息太多了" :
        [NSString stringWithFormat:@"我和%@的这一年",self.session.displayName ?: @"你"],20);
    name.textColor=CTColor(0x234f46,0x234f46);
    name.numberOfLines=2;
    name.adjustsFontSizeToFitWidth=YES;name.minimumScaleFactor=.7;
    UIStackView *heading=CTStack(@[year,name],6,NO);
    if (limited) [heading addArrangedSubview:ReportCenter(@"本机消息量超出了单次查询上限",14,CTColor(0x57736a,0x57736a))];
    UIView *cover=CTStack(@[CTCard(heading,UIColor.clearColor,18,0),scene],0,NO);
    cover.clipsToBounds=YES; cover.layer.cornerRadius=14;
    cover.backgroundColor=CTColor(0xfbf8ed,0xfbf8ed);
    UIView *spine=[UIView new];spine.backgroundColor=[UIColor.blackColor colorWithAlphaComponent:.06];
    spine.translatesAutoresizingMaskIntoConstraints=NO;[cover addSubview:spine];
    [NSLayoutConstraint activateConstraints:@[[spine.leadingAnchor constraintEqualToAnchor:cover.leadingAnchor constant:9],
        [spine.topAnchor constraintEqualToAnchor:cover.topAnchor],[spine.bottomAnchor constraintEqualToAnchor:cover.bottomAnchor],
        [spine.widthAnchor constraintEqualToConstant:1.5]]];
    if (!limited) {
        UIImageView *mark=ReportSymbol(@"bookmark.fill",35,CTColor(0xc16141,0xc16141));
        mark.translatesAutoresizingMaskIntoConstraints=NO;[cover addSubview:mark];
        [mark.trailingAnchor constraintEqualToAnchor:cover.trailingAnchor constant:-20].active=YES;
        [mark.topAnchor constraintEqualToAnchor:cover.topAnchor constant:-5].active=YES;
    }
    return cover;
}
- (void)limitedYearReview {
    [self groupTitle:nil];
    UILabel *notice=CTLabel(@"为避免把部分记录当作全年统计，\n暂时无法生成这一年的回忆。",15,UIFontWeightRegular,CTMuted());
    notice.textAlignment=NSTextAlignmentCenter;notice.numberOfLines=0;
    UIButton *change=CTButton(@"选择其他年份",@"calendar",YES,nil);
    change.menu=self.navigationItem.rightBarButtonItem.menu; change.showsMenuAsPrimaryAction=YES;
    [self addView:CTStack(@[[self yearCover:YES],notice,change],30,NO)];
}
- (void)yearReview {
    CSTimeHistoryIndex *r=self.index;
    NSDictionary *journal=CSTimeJournalYear(self.config[@"conversation"],self.year);
    __weak typeof(self) weak=self;
    [self groupTitle:nil];
    UIView *tabs=CTTabs(@[@"相伴",@"日常",@"珍藏",@"约定"],self.yearTab,^(NSInteger tab){
        if (!weak.valid || weak.yearTab==tab) return;
        weak.yearTab=tab; [weak render];
    });
    UIStackView *body=CTStack(@[[self yearCover:NO],tabs],21,NO);
    NSString *first=ReportDate(r.firstDate,r.calendar,@"M 月 d 日");
    if (self.yearTab==0) {
        NSString *days=ReportNumber(r.days.count);
        UILabel *summary=ReportBookLine([NSString stringWithFormat:@"这一年，我们聊了 %@ 天。",days],20);
        NSMutableAttributedString *title=summary.attributedText.mutableCopy;
        [title addAttributes:@{NSFontAttributeName:CTSerif(28),NSForegroundColorAttributeName:CTAccent()} range:[title.string rangeOfString:days]];
        summary.attributedText=title;
        [body addArrangedSubview:summary];
        [body addArrangedSubview:ReportCenter([NSString stringWithFormat:@"共 %@ 条消息，最长连续聊天 %@ 天。",ReportNumber(r.total),ReportNumber(r.longest)],15,CTMuted())];
        [body addArrangedSubview:CTButton([NSString stringWithFormat:@"回到 %@，看看第一条消息 ›",first],nil,NO,^{
            if (weak.valid) [weak openDay:weak.index.firstDate];
        })];
    } else if (self.yearTab==1) {
        [body addArrangedSubview:ReportBookLine(@"这一年，我们的日常",21)];
        [body addArrangedSubview:[self reportBusiest]];
        [body addArrangedSubview:CTButton(@"看看这一年的热力图",@"square.grid.3x3.fill",NO,^{if (weak.valid) [weak related:@"heat"];})];
    } else if (self.yearTab==2) {
        [body addArrangedSubview:ReportBookLine([NSString stringWithFormat:@"留下了 %@ 条回忆，写了 %@ 篇后记",journal[@"saved"] ?: @0,journal[@"after"] ?: @0],19)];
        if ([journal[@"notes"] count]) [body addArrangedSubview:CSTimeYearNotes(journal[@"notes"])];
        [body addArrangedSubview:CTButton(@"查看珍藏回忆 ›",nil,NO,^{
            if (weak.valid) [weak.navigationController pushViewController:CSTimeJournalPage(weak.config[@"conversation"],@"saved") animated:YES];
        })];
    } else {
        [body addArrangedSubview:ReportBookLine([NSString stringWithFormat:@"记下 %@ 个愿望，完成了 %@ 个。",journal[@"wish"] ?: @0,journal[@"done"] ?: @0],20)];
        [body addArrangedSubview:ReportCenter([NSString stringWithFormat:@"还写下了 %@ 封时间胶囊。",journal[@"capsule"] ?: @0],16,CTMuted())];
        [body addArrangedSubview:CTButton(@"查看愿望清单 ›",nil,NO,^{
            if (weak.valid) [weak.navigationController pushViewController:CSTimeJournalPage(weak.config[@"conversation"],@"wish") animated:YES];
        })];
    }
    [body addArrangedSubview:CTButton(@"制作年度纪念海报",@"photo",YES,^{if(weak.valid) [weak related:@"poster"];})];
    [self addView:body];
}

- (UIView *)posterOption:(NSString *)title selected:(BOOL)selected enabled:(BOOL)enabled action:(CSHistoryAction)action {
    UIColor *tint=selected ? CTAccent() : CTMuted();
    UIView *row=ReportRow(@[ReportText(title,15,selected ? tint : CTInk()),[UIView new],
        ReportSymbol(selected ? @"checkmark.circle.fill" : @"circle",20,tint)],4);
    UIView *option=CTCard(row,selected ? [tint colorWithAlphaComponent:.10] : CTSurface(),13,13);
    __weak typeof(self) weak=self;
    if (enabled) CTTap(option,^{CSHistoryPage *p=weak; if(p.valid) action(p);});
    else option.alpha=.42;
    option.isAccessibilityElement=YES;
    option.accessibilityLabel=title;
    option.accessibilityTraits=UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0) |
        (enabled ? 0 : UIAccessibilityTraitNotEnabled);
    if (selected) {
        option.layer.borderWidth=1;
        option.layer.borderColor=[tint colorWithAlphaComponent:.5].CGColor;
    }
    return option;
}
- (void)poster {
    self.art=CSTimeYearImage(self.index,self.year,self.showName ? self.session.displayName : nil,
        self.showCaption ? self.config[@"caption"] : nil,self.showImage ? self.photo : nil,!self.hideNumbers);
    UIImageView *preview=[[UIImageView alloc] initWithImage:self.art];
    preview.contentMode=UIViewContentModeScaleAspectFit;
    preview.layer.cornerRadius=8;preview.clipsToBounds=YES;
    preview.isAccessibilityElement=YES; preview.accessibilityLabel=@"年度聊天纪念海报";
    [preview.heightAnchor constraintEqualToAnchor:preview.widthAnchor multiplier:1.45].active=YES;
    [preview setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [preview setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisVertical];
    UIView *framed=CTCard(preview,UIColor.clearColor,0,8);
    framed.clipsToBounds=NO;
    framed.layer.shadowColor=UIColor.blackColor.CGColor;
    framed.layer.shadowOffset=CGSizeMake(0,6);
    framed.layer.shadowOpacity=.12; framed.layer.shadowRadius=10;
    UIView *center=ReportRow(@[[UIView new],framed,[UIView new]],0);
    [framed.centerXAnchor constraintEqualToAnchor:center.centerXAnchor].active=YES;
    NSLayoutConstraint *width=[framed.widthAnchor constraintEqualToAnchor:center.widthAnchor multiplier:.85];
    width.priority=999;width.active=YES;
    [framed.widthAnchor constraintLessThanOrEqualToConstant:365].active=YES;
    BOOL hasCaption=[self.config[@"caption"] length]>0;
    BOOL hasPhoto=[CSTimeEntry(NSUserDefaults.standardUserDefaults,self.config[@"account"],self.config[@"conversation"])[@"photo"] length]>0;
    UIView *name=[self posterOption:@"会话名称" selected:self.showName enabled:YES action:^(CSHistoryPage *p){p.showName=!p.showName;[p render];}];
    UIView *caption=[self posterOption:@"纪念文案" selected:self.showCaption enabled:hasCaption action:^(CSHistoryPage *p){p.showCaption=!p.showCaption;[p render];}];
    UIView *photo=[self posterOption:@"专属合照" selected:self.showImage enabled:hasPhoto action:^(CSHistoryPage *p){[p usePhoto];}];
    UIView *stats=[self posterOption:@"消息与天数" selected:!self.hideNumbers enabled:YES action:^(CSHistoryPage *p){p.hideNumbers=!p.hideNumbers;[p render];}];
    __weak typeof(self) weak=self;
    UIButton *save=CTButton(@"保存或分享海报",@"square.and.arrow.up",YES,^{[weak exportPoster];});
    UIView *controls=CTStack(@[ReportColumns(@[name,caption],12),ReportColumns(@[photo,stats],12)],9,NO);
    [self groupTitle:nil];
    [self addView:CTStack(@[center,CTLabel(@"海报内容",17,UIFontWeightSemibold,CTInk()),controls,save,
        ReportCenter(@"海报不包含聊天原文和后记。",12,CTMuted())],19,NO)];
}
