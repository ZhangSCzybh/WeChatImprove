// A drawn item is either a day's aggregate or a bounded foreground excerpt.
// All actions use this page's current session and recheck it on delivery.
- (NSDictionary *)drawnMemory:(NSDictionary *)source {
    NSMutableDictionary *message=source.mutableCopy;
    message[@"sender"]=[self name:source[@"senderID"]];
    return message.copy;
}
- (UIView *)drawnText:(NSDictionary *)message {
    UILabel *words=CTLabel(message[@"body"],21,UIFontWeightMedium,UIColor.whiteColor);
    words.font=CTSerif(21);
    UILabel *by=CTLabel([NSString stringWithFormat:@"%@  ·  %@",message[@"sender"],When(message[@"date"],YES)],
        13,UIFontWeightRegular,[UIColor colorWithWhite:1 alpha:.87]);
    UIStackView *block=CTStack(@[words,by],7,NO);
    __weak typeof(self) weak=self;
    CTTap(block,^{ if (weak.valid) CSTimeMachineOpenOriginal(weak,weak.session,message); });
    block.isAccessibilityElement=YES;
    block.accessibilityLabel=[NSString stringWithFormat:@"%@，%@",words.text,by.text];
    block.accessibilityHint=@"查看聊天原文";
    block.accessibilityCustomActions=@[[[UIAccessibilityCustomAction alloc] initWithName:@"加入时光机" actionHandler:^BOOL(UIAccessibilityCustomAction *action){
        if (!weak.valid) return NO;
        CSTimeJournalAddMemory(weak,weak.config,message); return YES;
    }]];
    return block;
}
- (void)blind {
    __weak typeof(self) weak=self;
    NSString *mode=self.blindFilter;
    NSArray *modes=@[@"随机",@"深夜",@"旧消息",@"热闹",@"珍藏",@"年份"];
    NSArray *titles=@[@"随机一天",@"深夜聊天",@"很久以前",@"热闹一天",@"曾经珍藏",@"指定年份"];
    NSArray *icons=@[@"shuffle",@"moon.stars",@"clock.arrow.circlepath",@"flame",@"bookmark",@"calendar"];
    NSArray *hints=@[@"随机抽取有聊天记录的一天",@"23:00 至次日 05:00，至少两人参与，最多 6 条",
        @"距今至少 180 天的消息",@"从消息量最高的 10 天里抽取",@"仅抽取带原消息的珍藏",@"选择年份后从当年有记录的日期中抽取"];
    NSUInteger slot=[modes indexOfObject:mode]; if (slot==NSNotFound) slot=0;
    [self groupTitle:nil];
    UIStackView *text=CTStack(@[],15,NO);
    NSString *tip=titles[slot];
    NSDictionary *memory=nil;
    NSDate *day=self.selectedDay;
    if (!self.blindPick) {
        NSString *empty=@{@"深夜":@"这段时间没有找到双方参与的深夜对话。",@"旧消息":@"没有找到距今至少 180 天的消息。",
            @"珍藏":@"这段时间还没有带原消息的珍藏。"}[mode] ?: @"这段时间没有可读取的消息。";
        [text addArrangedSubview:CTLabel(empty,20,UIFontWeightMedium,UIColor.whiteColor)];
        tip=@"试试右上角的其他时间范围";
    } else if (day) {
        UILabel *label=CTLabel(When(day,NO),24,UIFontWeightSemibold,UIColor.whiteColor);
        label.font=CTSerif(26);
        [text addArrangedSubview:label];
        [text addArrangedSubview:CTLabel([NSString stringWithFormat:@"这一天，我们聊了 %@",
            Quantity([self.index.days[day] unsignedIntegerValue],@"条消息")],16,UIFontWeightMedium,UIColor.whiteColor)];
        tip=@"查看这一天的聊天  ›";
    } else if ([mode isEqual:@"深夜"]) {
        for (NSDictionary *raw in self.blindPick) {
            NSDictionary *entry=[self drawnMemory:raw];
            UIView *excerpt=[self drawnText:entry];
            UIStackView *row=CTStack(@[excerpt,CTButton(@"",@"bookmark",NO,^{
                if (weak.valid) CSTimeJournalAddMemory(weak,weak.config,entry);
            })],8,YES);
            row.alignment=UIStackViewAlignmentCenter;
            row.arrangedSubviews.lastObject.accessibilityLabel=@"加入时光机";
            [row.arrangedSubviews.lastObject.widthAnchor constraintEqualToConstant:44].active=YES;
            [text addArrangedSubview:row];
        }
    } else {
        NSMutableDictionary *source=[self.blindPick mutableCopy];
        if ([mode isEqual:@"珍藏"]) source[@"body"]=CSTimeMachineReadOriginalText(self.session,source);
        if ([source[@"body"] length]) {
            memory=[self drawnMemory:source];
            [text addArrangedSubview:[self drawnText:memory]];
            tip=[tip stringByAppendingString:@"  ·  查看原文  ›"];
        } else [text addArrangedSubview:CTLabel(@"原消息暂时无法读取",17,UIFontWeightMedium,UIColor.whiteColor)];
    }
    UIView *scene=CTCard(text,UIColor.clearColor,0,0);
    text.layoutMargins=UIEdgeInsetsMake(98,23,68,23);
    text.layoutMarginsRelativeArrangement=YES;
    [scene.heightAnchor constraintGreaterThanOrEqualToConstant:275].active=YES;
    scene.backgroundColor=[UIColor colorWithRed:.10 green:.20 blue:.29 alpha:1];
    UIImageView *sky=[[UIImageView alloc] initWithImage:CTArt(@"night")];
    sky.translatesAutoresizingMaskIntoConstraints=NO; sky.contentMode=UIViewContentModeScaleToFill;
    [sky setContentCompressionResistancePriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [sky setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisVertical];
    [scene insertSubview:sky atIndex:0];
    [NSLayoutConstraint activateConstraints:@[[sky.leadingAnchor constraintEqualToAnchor:scene.leadingAnchor],
        [sky.trailingAnchor constraintEqualToAnchor:scene.trailingAnchor],[sky.topAnchor constraintEqualToAnchor:scene.topAnchor],
        [sky.bottomAnchor constraintEqualToAnchor:scene.bottomAnchor]]];
    UILabel *info=CTLabel(tip,15,UIFontWeightMedium,CTInk());info.textAlignment=NSTextAlignmentCenter;
    UIView *link=CTCard(info,CTSurface(),15,0);
    if (day) CTTap(scene,^{if (weak.valid) [weak openDay:day];});
    if (day || memory) CTTap(link,^{
        if (!weak.valid) return;
        if (day) [weak openDay:day]; else CSTimeMachineOpenOriginal(weak,weak.session,memory);
    });
    UIStackView *ticket=CTStack(@[scene,link],0,NO);
    if (self.blindCount>1) {
        UIView *again=CTButton(@"再抽一次",@"shuffle",NO,^{if (weak.valid) [weak drawDay];});
        [ticket addArrangedSubview:CTCard(again,CTSurface(),10,0)];
    }
    NSMutableDictionary *card=[@{@"view":CTCard(CTCard(ticket,CTSurface(),0,20),UIColor.clearColor,10,0)} mutableCopy];
    if (memory) {card[@"memory"]=memory; card[@"title"]=memory[@"body"];}
    [self.sections.lastObject addObject:card];
    UIStackView *choices=CTStack(@[CTLabel(@"怎么抽？",18,UIFontWeightSemibold,CTInk())],10,NO);
    for (NSInteger row=0;row<2;row++) {
        UIStackView *group=CTStack(@[],8,YES); group.distribution=UIStackViewDistributionFillEqually;
        for (NSUInteger i=row*3;i<row*3+3;i++) {
            NSString *key=modes[i];
            UIButtonConfiguration *style=UIButtonConfiguration.filledButtonConfiguration;
            style.attributedTitle=[[NSAttributedString alloc] initWithString:titles[i] attributes:@{
                NSFontAttributeName:[UIFont systemFontOfSize:14 weight:i==slot ? UIFontWeightSemibold : UIFontWeightRegular]}]; style.image=[UIImage systemImageNamed:icons[i]];
            style.imagePlacement=NSDirectionalRectEdgeTop; style.imagePadding=9;
            style.contentInsets=NSDirectionalEdgeInsetsMake(10,4,10,4);
            style.baseForegroundColor=i==slot?CTAccent():CTInk();
            style.baseBackgroundColor=i==slot?CTColor(0xe0efe6,0x163d32):CTSurface();
            style.background.cornerRadius=15;
            if (i==slot) {style.background.strokeWidth=1;style.background.strokeOutset=-1;style.background.strokeColor=CTAccent();}
            UIButton *button=[UIButton buttonWithConfiguration:style primaryAction:nil];
            button.titleLabel.adjustsFontSizeToFitWidth=YES;button.titleLabel.minimumScaleFactor=.68;
            button.accessibilityHint=hints[i]; button.accessibilityIdentifier=[@"draw." stringByAppendingString:key];
            if (i==slot) button.accessibilityTraits|=UIAccessibilityTraitSelected;
            [button.heightAnchor constraintGreaterThanOrEqualToConstant:80].active=YES;
            [button addAction:[UIAction actionWithHandler:^(UIAction *a){
                if (!weak.valid) return;
                if ([key isEqual:@"年份"]) [weak pickBlindYear];else [weak selectBlindMode:key];
            }] forControlEvents:UIControlEventTouchUpInside];
            [group addArrangedSubview:button];
        }
        [choices addArrangedSubview:group];
    }
    [choices addArrangedSubview:CTLabel(hints[slot],13,UIFontWeightRegular,CTMuted())];
    [self addView:choices];
    self.status=[self.status stringByAppendingString:memory ? @" 左滑可加入时光机。" : @""];
}
