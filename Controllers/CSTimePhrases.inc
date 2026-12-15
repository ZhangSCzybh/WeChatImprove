// Included by CSHistoryPage. The first-event tabs only project the current index.
// Reading the keyword matches is a separate, explicit action.
- (NSString *)phraseDate:(NSDate *)date pattern:(NSString *)pattern {
    NSDateFormatter *f=[NSDateFormatter new];
    f.locale=[NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    f.calendar=self.session.timeline.calendar;
    f.timeZone=f.calendar.timeZone;
    f.dateFormat=pattern;
    return [f stringFromDate:date] ?: @"";
}
- (UIView *)phraseDivider {
    UIView *line=[UIView new];
    line.backgroundColor=[CTMuted() colorWithAlphaComponent:.20];
    [line.heightAnchor constraintEqualToConstant:1].active=YES;
    return line;
}
- (UIView *)phraseSender:(NSDictionary *)item includeDate:(BOOL)date {
    NSString *uid=item[@"senderID"],*name=[self name:uid];
    if (date) name=[NSString stringWithFormat:@"%@ · %@",name,[self phraseDate:item[@"date"] pattern:@"yyyy.MM.dd HH:mm"]];
    UILabel *label=CTLabel(name,12,UIFontWeightMedium,CTMuted());
    label.numberOfLines=1;
    label.minimumScaleFactor=.8;label.adjustsFontSizeToFitWidth=YES;
    UIStackView *line=CTStack(@[CTUserAvatar(uid,[self name:uid],23),label],8,YES);
    line.alignment=UIStackViewAlignmentCenter;
    if (date) [line addArrangedSubview:CTLabel(@"→",17,UIFontWeightMedium,CTMuted())];
    return line;
}
- (void)linkPhrase:(NSDictionary *)item toCard:(UIView *)card heading:(NSString *)heading {
    __weak typeof(self) weak=self;
    BOOL locatable=[item[@"text"] boolValue] || item[@"messageType"];
    UIButton *hit=[UIButton buttonWithType:UIButtonTypeCustom];
    hit.translatesAutoresizingMaskIntoConstraints=NO;
    hit.accessibilityLabel=[NSString stringWithFormat:@"%@，%@，%@，%@",heading,[self name:item[@"senderID"]],When(item[@"date"],YES),item[@"body"]];
    hit.accessibilityHint=locatable ? @"轻点查看原文，长按加入时光机" : @"轻点查看这一天";
    [hit addAction:[UIAction actionWithHandler:^(__unused UIAction *action){
        if (!weak.valid) return;
        if (locatable) CSTimeMachineOpenOriginal(weak,weak.session,item);
        else [weak openDay:item[@"date"]];
    }] forControlEvents:UIControlEventTouchUpInside];
    if (locatable) {
        UIAction *save=[UIAction actionWithTitle:@"加入时光机" image:[UIImage systemImageNamed:@"bookmark"] identifier:nil
            handler:^(__unused UIAction *action){ if (weak.valid) CSTimeJournalAddMemory(weak,weak.config,item); }];
        hit.menu=[UIMenu menuWithTitle:@"" children:@[save]];
    }
    [card addSubview:hit];
    [NSLayoutConstraint activateConstraints:@[[hit.topAnchor constraintEqualToAnchor:card.topAnchor],
        [hit.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],[hit.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [hit.trailingAnchor constraintEqualToAnchor:card.trailingAnchor]]];
}
- (UIImageView *)phraseStamp:(NSUInteger)index size:(CGFloat)size {
    UIImageView *stamp=[[UIImageView alloc] initWithImage:CTArt([NSString stringWithFormat:@"stamp%lu",(unsigned long)index%3])];
    stamp.contentMode=UIViewContentModeScaleAspectFit;
    stamp.transform=CGAffineTransformMakeRotation(index%3==0 ? .12 : -.09);
    [NSLayoutConstraint activateConstraints:@[[stamp.widthAnchor constraintEqualToConstant:size],[stamp.heightAnchor constraintEqualToConstant:size]]];
    return stamp;
}
- (UIView *)firstPostcard:(NSString *)event item:(NSDictionary *)item index:(NSUInteger)index {
    UIColor *ink=index==0 ? CTColor(0x7D4029,0xFFCE96) : index%2 ? CTColor(0x30567D,0xBDDBFF) : CTAccent();
    UIColor *paper=index==0 ? CTColor(0xFBE8CA,0x422F25) : index%2 ? CTColor(0xE2EBF5,0x253648) : CTColor(0xDFEEE4,0x243E35);
    UILabel *title=CTLabel(event,index ? 21 : 32,UIFontWeightBold,ink);
    title.font=CTSerif(index ? 21 : 32);
    title.numberOfLines=2; title.minimumScaleFactor=.68; title.adjustsFontSizeToFitWidth=YES;
    UIStackView *content;
    if (index==0) {
        NSString *hint=[event hasPrefix:@"第"] ? @"在这段时间里" : @"第一次提到";
        UIStackView *caption=CTStack(@[CTLabel(hint,14,UIFontWeightMedium,ink),title],9,NO);
        UIStackView *top=CTStack(@[caption,[self phraseStamp:0 size:78]],10,YES);
        top.alignment=UIStackViewAlignmentCenter;
        NSString *quote=[item[@"text"] boolValue] ? [NSString stringWithFormat:@"“%@”",item[@"body"]] : item[@"body"];
        UILabel *body=CTLabel(quote,18,UIFontWeightSemibold,CTColor(0x563724,0xFDE5CA));
        body.numberOfLines=5;
        content=CTStack(@[top,body,[self phraseDivider],[self phraseSender:item includeDate:YES]],14,NO);
    } else {
        UIStackView *row=CTStack(@[[self phraseStamp:index size:50],[UIView new],CTLabel(@"→",17,UIFontWeightRegular,ink)],5,YES);
        row.alignment=UIStackViewAlignmentCenter;
        NSString *when=[self phraseDate:item[@"date"] pattern:@"yyyy.MM.dd"];
        NSString *who=[NSString stringWithFormat:@"%@ · %@",[self name:item[@"senderID"]],[self phraseDate:item[@"date"] pattern:@"HH:mm"]];
        UILabel *subtitle=CTLabel(who,13,UIFontWeightMedium,CTMuted());
        subtitle.numberOfLines=2;
        content=CTStack(@[row,title,CTLabel(when,15,UIFontWeightMedium,ink),subtitle],13,NO);
    }
    UIView *card=CTCard(content,paper,index ? 15 : 19,20);
    [self linkPhrase:item toCard:card heading:event];
    return card;
}
- (void)firstCards:(UIStackView *)stack {
    NSArray *groups=CSTimeFirstCategories();
    NSMutableArray *labels=[NSMutableArray array];
    NSMutableSet *other=[NSMutableSet setWithArray:self.index.firsts.allKeys];
    for (NSArray *group in groups) {
        [labels addObject:group.firstObject];
        [other minusSet:[NSSet setWithArray:group]];
    }
    [labels addObject:@"其他"];
    __weak typeof(self) weak=self;
    UIView *tabs=CTTabs(labels,self.firstTab,^(NSInteger idx){
        if (!weak.valid) return;
        weak.firstTab=idx;
        [weak render];
    });
    [stack addArrangedSubview:tabs];
    NSDictionary *firsts=self.index.firsts;
    NSArray *events;
    if (self.firstTab<groups.count) {
        NSArray *group=groups[self.firstTab];
        events=[group subarrayWithRange:NSMakeRange(1,group.count-1)];
    } else events=[other.allObjects sortedArrayUsingComparator:^NSComparisonResult(NSString *a,NSString *b){
        NSComparisonResult date=[firsts[a][@"date"] compare:firsts[b][@"date"]];
        return date==NSOrderedSame ? [a compare:b] : date;
    }];
    NSUInteger n=0;
    UIStackView *pair=nil;
    NSMutableArray *missing=[NSMutableArray new];
    for (NSString *event in events) {
        NSDictionary *item=firsts[event];
        if (!item) { [missing addObject:event]; continue; }
        UIView *card=[self firstPostcard:event item:item index:n];
        if (n==0) [stack addArrangedSubview:card];
        else {
            if (n%2) {
                pair=CTStack(@[],12,YES);
                pair.distribution=UIStackViewDistributionFillEqually;
                [stack addArrangedSubview:pair];
            }
            [pair addArrangedSubview:card];
        }
        n++;
    }
    if (pair.arrangedSubviews.count==1) [pair addArrangedSubview:[UIView new]];
    if (missing.count) {
        NSString *text=[NSString stringWithFormat:@"这段时间暂未找到「%@」",[missing componentsJoinedByString:@"」「"]];
        [stack addArrangedSubview:CTCard(CTLabel(text,14,UIFontWeightRegular,CTMuted()),CTSurface(),15,16)];
    }
    NSDictionary *initial=firsts[@"第一条消息"];
    if (initial && self.firstTab<groups.count) {
        NSString *summary=[NSString stringWithFormat:@"%@    %@",[self phraseDate:initial[@"date"] pattern:@"yyyy.MM.dd"],initial[@"body"]];
        UILabel *excerpt=CTLabel(summary,13,UIFontWeightRegular,CTMuted());
        excerpt.numberOfLines=2;
        UIImageView *icon=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"ellipsis.bubble"]];
        icon.tintColor=CTAccent();
        icon.contentMode=UIViewContentModeScaleAspectFit;
        [icon.widthAnchor constraintEqualToConstant:24].active=YES;
        [excerpt setContentHuggingPriority:240 forAxis:UILayoutConstraintAxisHorizontal];
        UIStackView *line=CTStack(@[icon,CTStack(@[CTLabel(@"第一条消息",15,UIFontWeightSemibold,CTInk()),excerpt],7,NO),
            CTLabel(@"›",23,UIFontWeightMedium,CTMuted())],12,YES);
        line.alignment=UIStackViewAlignmentCenter;
        UIView *card=CTCard(line,CTSurface(),17,18);
        [self linkPhrase:initial toCard:card heading:@"第一条消息"];
        [stack addArrangedSubview:card];
    }
}
- (UIView *)phraseExample:(NSDictionary *)item caption:(NSString *)caption {
    NSString *time=[self phraseDate:item[@"date"] pattern:@"MM.dd HH:mm"];
    UILabel *body=CTLabel(item[@"body"],15,UIFontWeightMedium,CTInk());
    body.numberOfLines=4;
    [body.heightAnchor constraintGreaterThanOrEqualToConstant:52].active=YES;
    UIStackView *content=CTStack(@[CTLabel(caption,14,UIFontWeightSemibold,CTInk()),
                                   CTLabel(time,12,UIFontWeightRegular,CTMuted()),body,[self phraseSender:item includeDate:NO]],8,NO);
    UIView *card=CTCard(content,UIColor.clearColor,0,0);
    [self linkPhrase:item toCard:card heading:caption];
    return card;
}
- (void)focusPhrase:(NSString *)word details:(UIStackView *)host {
    if (!self.valid || !host || !word.length) return;
    self.focusedWord=word;
    for (UIView *v in host.arrangedSubviews) [v removeFromSuperview];
    UILabel *progress=CTLabel(@"正在查找原文…",14,UIFontWeightMedium,CTMuted());
    [host addArrangedSubview:progress];
    __weak typeof(self) weak=self;
    __weak UIStackView *target=host;
    __weak CSTimeMachineSession *session=self.session;
    NSDate *end=self.year ? self.index.end : nil;
    CSTimeHistoryRead(self.session,self.index.start,end,CSTimeHistoryMatch,word,nil,^(CSTimeHistoryIndex *result,NSString *error){
        if (!weak.valid || !target || session!=weak.session || ![weak.focusedWord isEqual:word] ||
            ![target.arrangedSubviews containsObject:progress]) return;
        [progress removeFromSuperview];
        UILabel *heading=CTLabel([NSString stringWithFormat:@"「%@」",word],20,UIFontWeightSemibold,CTAccent());
        heading.font=CTSerif(20);
        heading.numberOfLines=2;
        NSString *info=result ? [NSString stringWithFormat:@"匹配 %@ 条 · 原文  ›",@(result.matches)] : @"查找原文  ›";
        UIButton *all=[UIButton buttonWithType:UIButtonTypeSystem];
        all.tintColor=CTAccent();
        [all setTitle:info forState:UIControlStateNormal];
        all.titleLabel.font=[UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        [all.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;
        [all addAction:[UIAction actionWithHandler:^(__unused UIAction *a){if (weak.valid) [weak match:word];}]
            forControlEvents:UIControlEventTouchUpInside];
        UIStackView *header=CTStack(@[heading,all],8,YES);
        header.alignment=UIStackViewAlignmentCenter;
        [target addArrangedSubview:header];
        [target addArrangedSubview:[weak phraseDivider]];
        if (result.messages.count) {
            UIStackView *examples=CTStack(@[[weak phraseExample:result.messages.firstObject caption:@"首次"]],18,YES);
            examples.distribution=UIStackViewDistributionFillEqually;
            if (result.messages.count>1) [examples addArrangedSubview:[weak phraseExample:result.messages.lastObject
                caption:result.limited ? @"已读范围内最近" : @"最近"]];
            [target addArrangedSubview:examples];
        } else [target addArrangedSubview:CTLabel(error ?: @"这段时间暂未找到。",14,UIFontWeightRegular,CTMuted())];
        if (result.limited) [target addArrangedSubview:CTLabel(@"仅展示已读取的记录，请缩小范围。",13,UIFontWeightRegular,CTMuted())];
        [weak.tableView reloadData];
    });
}
- (UIView *)phraseCloudButton:(NSString *)word rank:(NSUInteger)rank details:(UIStackView *)host {
    BOOL hero=rank==0;
    NSArray *tones=@[CTAccent(),CTColor(0xCA6136,0xFFAC84),CTColor(0x52705B,0xA2CD9A),
        CTColor(0x526F94,0xA1C9EE),CTColor(0x967043,0xE9BC8B),CTColor(0x538579,0xA2D6C2)];
    UILabel *text=CTLabel(word,hero ? 31 : rank<4 ? 22 : 18,UIFontWeightSemibold,hero ? UIColor.whiteColor : tones[rank%tones.count]);
    text.textAlignment=NSTextAlignmentCenter;
    text.adjustsFontSizeToFitWidth=YES;
    text.numberOfLines=word.length>4 ? 2 : 1;
    text.minimumScaleFactor=.55;
    if (hero) text.font=CTSerif(31);
    NSString *detail=[NSString stringWithFormat:@"%@ 次",self.index.words[word]];
    UILabel *count=CTLabel(detail,12,UIFontWeightMedium,hero ? UIColor.whiteColor : CTMuted());
    count.textAlignment=NSTextAlignmentCenter;
    UIStackView *inside=CTStack(@[text,count],2,NO);
    UIView *card=CTCard(inside,hero ? CTColor(0x237C68,0x25745F) : UIColor.clearColor,hero ? 9 : 5,hero ? 36 : 0);
    [card.heightAnchor constraintGreaterThanOrEqualToConstant:hero ? 82 : 65].active=YES;
    __weak typeof(self) weak=self;
    __weak UIStackView *target=host;
    UIButton *button=[UIButton buttonWithType:UIButtonTypeCustom];
    button.accessibilityLabel=[NSString stringWithFormat:@"%@，%@",word,detail];
    button.accessibilityHint=@"轻点查看首次和最近出现的消息";
    [button addAction:[UIAction actionWithHandler:^(__unused UIAction *a){ [weak focusPhrase:word details:target]; }]
        forControlEvents:UIControlEventTouchUpInside];
    button.translatesAutoresizingMaskIntoConstraints=NO;
    [card addSubview:button];
    [NSLayoutConstraint activateConstraints:@[[button.topAnchor constraintEqualToAnchor:card.topAnchor],
        [button.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],[button.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [button.trailingAnchor constraintEqualToAnchor:card.trailingAnchor]]];
    return card;
}
- (void)phraseCloud:(UIStackView *)stack {
    NSMutableArray *words=[NSMutableArray new];
    for (NSString *word in [self.index ranked:self.index.words limit:24])
        if ([self.index.words[word] integerValue]>=2) [words addObject:word];
    if (!words.count) {
        [stack addArrangedSubview:CTCard(CTLabel(@"还没有重复的短句。试试指定关键词或调整范围。",15,UIFontWeightRegular,CTMuted()),CTSurface(),18,18)];
        return;
    }
    UIStackView *details=CTStack(@[CTLabel(@"点一下常说的话，看看第一次和最近一次是谁说的。",15,UIFontWeightMedium,CTMuted())],13,NO);
    NSArray *layout=words.count<4 ? @[@[@0],@[@1,@2]] : @[@[@5,@3,@7],@[@1,@0,@6],@[@8,@2,@9],@[@4,@10]];
    for (NSArray *ranks in layout) {
        UIStackView *row=CTStack(@[],5,YES);
        row.distribution=UIStackViewDistributionFillEqually;
        row.alignment=UIStackViewAlignmentCenter;
        for (NSNumber *num in ranks) {
            NSUInteger i=num.unsignedIntegerValue;
            if (i<words.count) [row addArrangedSubview:[self phraseCloudButton:words[i] rank:i details:details]];
        }
        if (row.arrangedSubviews.count) [stack addArrangedSubview:row];
    }
    [stack addArrangedSubview:CTCard(details,CTSurface(),17,22)];
    if (words.count>11) {
        NSMutableArray *options=[NSMutableArray new];
        __weak typeof(self) weak=self;
        __weak UIStackView *target=details;
        for (NSUInteger i=11;i<words.count;i++) {
            NSString *word=words[i], *label=[NSString stringWithFormat:@"%@  ·  %@ 次",word,self.index.words[word]];
            [options addObject:[UIAction actionWithTitle:label image:nil identifier:nil handler:^(__unused UIAction *a){
                [weak focusPhrase:word details:target];
            }]];
        }
        UIButton *more=CTButton(@"更多常用短句",@"ellipsis",NO,nil);
        more.menu=[UIMenu menuWithChildren:options];
        more.showsMenuAsPrimaryAction=YES;
        [stack addArrangedSubview:more];
    }
}
- (void)phrases {
    BOOL first=[self.mode isEqual:@"first"];
    __weak typeof(self) weak=self;
    UIButton *search=CTButton(first ? @"搜索一句话，找找第一次说起它的日子" : @"查找我们说过的话",
        @"magnifyingglass",NO,^{ if (weak.valid) [weak askWord]; });
    UIButtonConfiguration *style=search.configuration;
    style.baseBackgroundColor=CTSurface();
    style.baseForegroundColor=CTMuted();
    style.cornerStyle=UIButtonConfigurationCornerStyleLarge;
    style.contentInsets=NSDirectionalEdgeInsetsMake(10,15,10,12);
    search.configuration=style;
    search.contentHorizontalAlignment=UIControlContentHorizontalAlignmentLeading;
    UIStackView *stack=CTStack(@[search],14,NO);
    if (first) [self firstCards:stack];
    else [self phraseCloud:stack];
    [self groupTitle:nil];
    [self addView:stack];
    self.status=first ? @"按所选范围内本机最早出现的时间为准。轻点消息查看原文，长按可加入时光机。" :
        @"统计前 3,000 种 16 字以内的完整短句和常见问候语。点选后匹配所有包含这段文字的消息。";
    if (self.index.unresolved) self.status=[self.status stringByAppendingFormat:@" 已排除 %@ 条无法确认发言者的记录。",@(self.index.unresolved)];
}
