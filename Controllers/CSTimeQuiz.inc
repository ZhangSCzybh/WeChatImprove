// Included in CSHistoryPage. Use the active sample set for both display and
// actions so that turning a page never queries the conversation again.
static UILabel *CTQuizExcerpt(NSString *text,CGFloat size,UIColor *ink) {
    UILabel *label=CTLabel(nil,size,UIFontWeightRegular,ink);
    label.font=CTSerif(size);
    NSMutableParagraphStyle *style=[NSMutableParagraphStyle new];
    style.lineSpacing=7;style.lineBreakMode=NSLineBreakByWordWrapping;
    label.attributedText=[[NSAttributedString alloc] initWithString:text ?: @""
        attributes:@{NSParagraphStyleAttributeName:style}];
    [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    return label;
}
static NSString *CTQuizTime(NSDate *date) {
    NSDateFormatter *fmt=[NSDateFormatter new];
    fmt.locale=[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    fmt.timeZone=NSTimeZone.localTimeZone;
    fmt.dateFormat=@"yyyy.MM.dd  HH:mm";
    return [fmt stringFromDate:date];
}
static UIImageView *CTQuizMark(UIColor *ink) {
    UIImageView *image=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"quote.opening"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:27 weight:UIImageSymbolWeightBold]]];
    image.contentMode=UIViewContentModeLeft;image.tintColor=ink;
    return image;
}
static UIView *CTQuizBubble(NSDictionary *item) {
    UIView *card=[UIView new];
    // Stretch only the quiet strip above the cat. Long quotations must leave
    // the lower illustration, tail and timestamp intact.
    UIImage *art=[CTArt(@"cat") resizableImageWithCapInsets:UIEdgeInsetsMake(60,42,128,100)
        resizingMode:UIImageResizingModeStretch];
    UIImageView *sky=[[UIImageView alloc] initWithImage:art];
    UIImageView *mark=CTQuizMark(CTColor(0xaed3c8,0xaed3c8));
    UILabel *text=CTQuizExcerpt(item[@"body"],22,CTColor(0xfffaf0,0xfffaf0));
    UILabel *time=CTLabel(CTQuizTime(item[@"date"]),13,UIFontWeightRegular,CTColor(0xd7e6df,0xd7e6df));
    for (UIView *v in @[sky,mark,text,time]) {
        v.translatesAutoresizingMaskIntoConstraints=NO;
        [card addSubview:v];
    }
    [sky setContentCompressionResistancePriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [sky setContentCompressionResistancePriority:1 forAxis:UILayoutConstraintAxisVertical];
    [NSLayoutConstraint activateConstraints:@[
        [card.heightAnchor constraintGreaterThanOrEqualToConstant:270],
        [sky.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],[sky.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        [sky.topAnchor constraintEqualToAnchor:card.topAnchor],[sky.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
        [mark.topAnchor constraintEqualToAnchor:card.topAnchor constant:33],[mark.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:25],
        [text.leadingAnchor constraintEqualToAnchor:mark.leadingAnchor],[text.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-25],
        [text.topAnchor constraintEqualToAnchor:card.topAnchor constant:83],
        [text.bottomAnchor constraintLessThanOrEqualToAnchor:card.bottomAnchor constant:-124],
        [time.topAnchor constraintGreaterThanOrEqualToAnchor:text.bottomAnchor constant:13],
        [time.leadingAnchor constraintEqualToAnchor:text.leadingAnchor],
        [time.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-102],
        [time.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-68]
    ]];
    return card;
}
- (UIView *)quizOption:(NSString *)user answer:(NSString *)answer {
    NSString *name=[self name:user];
    BOOL right=self.selected && [answer isEqual:user],wrong=!right && [self.selected isEqual:user];
    UILabel *label=CTLabel(name,16,UIFontWeightSemibold,CTInk());
    label.textAlignment=NSTextAlignmentCenter;
    UIStackView *contents=CTStack(@[CTUserAvatar(user,name,58),label],11,NO);
    contents.alignment=UIStackViewAlignmentCenter;
    UIView *card=CTCard(contents,right ? CTColor(0xe0f3e8,0x244437) : wrong ? CTColor(0xffeee5,0x503428) : CTSurface(),11,20);
    [card.heightAnchor constraintGreaterThanOrEqualToConstant:128].active=YES;
    card.isAccessibilityElement=YES;
    card.accessibilityLabel=name;
    if (right || wrong) {
        UIColor *color=right ? CTAccent() : UIColor.systemOrangeColor;
        card.layer.borderColor=color.CGColor;card.layer.borderWidth=1;
        UIImageView *icon=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:right ? @"checkmark" : @"xmark"]];
        icon.tintColor=color;icon.translatesAutoresizingMaskIntoConstraints=NO;
        [card addSubview:icon];
        [NSLayoutConstraint activateConstraints:@[[icon.topAnchor constraintEqualToAnchor:card.topAnchor constant:9],
            [icon.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-8]]];
        card.accessibilityValue=right ? @"正确答案" : @"你的选择";
    }
    if (!self.selected) {
        __weak typeof(self) weak=self;
        NSInteger index=self.position;
        CTTap(card,^{if (weak.valid && weak.position==index) [weak pickAnswer:user];});
    }
    return card;
}
- (void)guess {
    if ((NSUInteger)self.position>=self.questions.count) return;
    [self groupTitle:nil];
    NSDictionary *item=self.questions[self.position];
    NSString *answer=item[@"senderID"];
    NSUInteger count=self.questions.count;
    NSString *title=[NSString stringWithFormat:@"第 %02ld / %02lu 题",(long)self.position+1,(unsigned long)count];
    UILabel *number=CTLabel(title,17,UIFontWeightSemibold,CTInk());
    [number setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *room=CTLabel(self.session.displayName,14,UIFontWeightRegular,CTMuted());
    room.textAlignment=NSTextAlignmentRight;room.numberOfLines=1;
    UIStackView *progress=CTStack(@[],5,YES);
    progress.distribution=UIStackViewDistributionFillEqually;
    NSUInteger segments=MIN(count,24);
    for (NSUInteger i=0;i<segments;i++) {
        UIView *tick=[UIView new];tick.layer.cornerRadius=2;
        tick.backgroundColor=i*count<(self.position+1)*segments ? CTAccent() : CTColor(0xd5e1db,0x344a42);
        [progress addArrangedSubview:tick];
    }
    [progress.heightAnchor constraintEqualToConstant:4].active=YES;
    NSString *prompt=@"这是谁说的？";
    if (self.selected) prompt=[NSString stringWithFormat:[self.selected isEqual:answer] ? @"答对了，是%@！" : @"这句话来自%@",[self name:answer]];
    if (self.options.count<2) prompt=@"这段时间可区分的发言者不足两位，请扩大时间范围再试。";
    UILabel *result=CTLabel(prompt,19,UIFontWeightSemibold,self.selected ? CTAccent() : CTInk());
    result.textAlignment=NSTextAlignmentCenter;
    UIStackView *stack=CTStack(@[CTStack(@[number,room],8,YES),progress,CTQuizBubble(item),result],16,NO);
    [stack setCustomSpacing:31 afterView:progress];
    [stack setCustomSpacing:7 afterView:stack.arrangedSubviews[2]];
    if (self.options.count>=2) {
        UIStackView *options=CTStack(@[],10,YES);
        options.distribution=UIStackViewDistributionFillEqually;
        for (NSString *user in self.options) [options addArrangedSubview:[self quizOption:user answer:answer]];
        [stack setCustomSpacing:24 afterView:result];
        [stack addArrangedSubview:options];
    }
    __weak typeof(self) weak=self;
    dispatch_block_t next=^{if (weak.valid) [weak nextQuestion];};
    if (self.selected) {
        UIStackView *actions=CTStack(@[CTButton(@"查看当天聊天",nil,NO,^{
            if (weak.valid) [weak openDay:[weak.session.timeline.calendar startOfDayForDate:item[@"date"]]];
        })],10,YES);
        if (count>1) [actions addArrangedSubview:CTButton(@"下一题  →",nil,YES,next)];
        actions.distribution=UIStackViewDistributionFillEqually;
        [stack addArrangedSubview:actions];
        UIButton *source=[UIButton buttonWithType:UIButtonTypeSystem];
        [source setTitle:@"回到原文  ›" forState:UIControlStateNormal];source.tintColor=CTAccent();
        [source.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;
        [source addAction:[UIAction actionWithHandler:^(__unused UIAction *a){
            if (weak.valid) CSTimeMachineOpenOriginal(weak,weak.session,item);
        }] forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:source];
    } else if (count>1) {
        UIButton *skip=CTButton(@"换一道题",@"shuffle",NO,next);
        [skip.widthAnchor constraintGreaterThanOrEqualToConstant:152].active=YES;
        UIStackView *center=CTStack(@[skip],0,NO);center.alignment=UIStackViewAlignmentCenter;
        [stack setCustomSpacing:42 afterView:stack.arrangedSubviews.lastObject];
        [stack addArrangedSubview:center];
    }
    [self addView:stack];
}
// Each slot in the shuffled batch keeps its own paper, including across wraparound.
typedef struct { NSInteger paper,night,ink,mark; } CTQuotePalette;
static const CTQuotePalette CTQuotePapers[]={
    {0xffe6c6,0x5a4033,0x603922,0xbd6d3c},
    {0xcde8da,0x294e43,0x244c40,0x478873},
    {0xd1e4f7,0x344c68,0x254461,0x527faf},
    {0xf7d8d8,0x603e49,0x65383b,0xb2606b},
    {0xe3dcf6,0x494260,0x493765,0x8268ad},
    {0xf6e8b6,0x574926,0x564621,0xb28534},
    {0xd2e6eb,0x284b59,0x244955,0x44849b},
    {0xf7d6c1,0x614033,0x643b2b,0xb76443},
    {0xdde7cb,0x404f34,0x3e502c,0x70894b},
    {0xeed9e9,0x5c4056,0x5b3856,0xa06493},
    {0xc7e6e2,0x295050,0x224a48,0x398780},
    {0xd7dff6,0x3b4667,0x35436a,0x647bb8}
};
static const CGFloat CTQuoteInset=22, CTQuoteGap=8;
static CGFloat CTQuoteTravel(NSInteger step,CGFloat width,BOOL reduced) {
    return reduced ? 0 : (step>0 ? 1 : -1)*(width+CTQuoteGap);
}
static void CTQuoteEdges(NSArray<UIView *> *edges,NSArray<UIView *> *cards,NSUInteger index) {
    NSUInteger count=cards.count;
    if (count<2) return;
    edges.firstObject.backgroundColor=cards[(index+count-1)%count].backgroundColor;
    edges.lastObject.backgroundColor=cards[(index+1)%count].backgroundColor;
}
- (NSString *)quoteCounter {
    return [NSString stringWithFormat:@"%@    ·    %02ld / %02lu",self.session.displayName ?: @"聊天语录",
        (long)self.quotePosition+1,(unsigned long)self.quoteBatch.count];
}
// Only the strip moves. The cards keep a fixed gap even if a previous visit
// to the same quote left it on the opposite side of the screen.
- (void)slideQuoteStrip:(UIView *)strip by:(CGFloat)travel completion:(dispatch_block_t)done {
    if (!strip.window || !UIView.areAnimationsEnabled) { done(); return; }
    [UIView animateWithDuration:.26 delay:0
        options:UIViewAnimationOptionAllowUserInteraction|UIViewAnimationOptionCurveEaseInOut
        animations:^{ strip.transform=CGAffineTransformMakeTranslation(-travel,0); }
        completion:^(__unused BOOL finished){ done(); }];
}
- (void)quoteTurn:(NSInteger)step {
    NSInteger count=self.quoteBatch.count;
    if (!self.valid || count<2 || !step) return;
    NSMutableDictionary *row=(id)self.sections.lastObject.lastObject;
    NSArray<UIView *> *cards=row[@"cards"],*edges=row[@"edges"];
    if (cards.count!=count || (NSUInteger)self.quotePosition>=cards.count) return;
    NSInteger direction=step>0 ? 1 : -1;
    if (row[@"turning"]) {
        // Coalesce opposite inputs and complete loops without competing animations.
        row[@"pending"]=@(([row[@"pending"] integerValue]+direction)%count);
        return;
    }
    NSInteger before=self.quotePosition, next=(before+direction+count)%count;
    UIView *outgoing=cards[before],*incoming=cards[next],*strip=outgoing.superview;
    CGFloat travel=CTQuoteTravel(direction,CGRectGetWidth(strip.bounds),UIAccessibilityIsReduceMotionEnabled());
    row[@"turning"]=@YES;
    outgoing.userInteractionEnabled=NO;
    outgoing.accessibilityElementsHidden=YES;

    __weak typeof(self) weak=self;
    dispatch_block_t commit=^{
        CSHistoryPage *page=weak;
        if (page.sections.lastObject.lastObject!=row || !page.valid) return;
        strip.transform=CGAffineTransformIdentity;
        outgoing.alpha=0;
        incoming.alpha=1;
        incoming.transform=CGAffineTransformIdentity;
        incoming.userInteractionEnabled=YES;
        incoming.accessibilityElementsHidden=NO;
        edges.firstObject.transform=edges.lastObject.transform=CGAffineTransformIdentity;
        CTQuoteEdges(edges,cards,next);
        page.quotePosition=next;
        row[@"memory"]=page.quoteBatch[next];
        UILabel *caption=row[@"caption"];
        caption.text=page.quoteCounter;
        UIStackView *track=row[@"track"];
        track.arrangedSubviews[before].backgroundColor=CTColor(0xd4dfd8,0x394941);
        track.arrangedSubviews[next].backgroundColor=CTAccent();
    };
    dispatch_block_t finish=^{
        CSHistoryPage *page=weak;
        if (page.sections.lastObject.lastObject!=row || !page.valid) return;
        [row removeObjectForKey:@"turning"];
        NSInteger pending=[row[@"pending"] integerValue];
        if (pending) {
            NSInteger sign=pending>0 ? 1 : -1;
            row[@"pending"]=@(pending-sign);
            [page quoteTurn:sign];
        } else UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification,incoming);
    };
    if (!travel) {
        [UIView transitionWithView:strip.superview duration:.13
            options:UIViewAnimationOptionTransitionCrossDissolve|UIViewAnimationOptionAllowUserInteraction
            animations:commit completion:^(__unused BOOL finished){ finish(); }];
        return;
    }

    // Prepare [previous edge, outgoing, incoming, next edge] in a single
    // coordinate space. Mirror it for the other direction, including 1 <-> 12.
    [UIView performWithoutAnimation:^{
        incoming.transform=CGAffineTransformMakeTranslation(travel,0);
        incoming.alpha=1;
        UIView *farEdge=direction>0 ? edges.lastObject : edges.firstObject;
        farEdge.backgroundColor=cards[(next+direction+count)%count].backgroundColor;
        farEdge.transform=incoming.transform;
    }];
    [self slideQuoteStrip:strip by:travel completion:^{
        [UIView performWithoutAnimation:commit];
        finish();
    }];
}
- (void)turnPostcard:(UISwipeGestureRecognizer *)gesture {
    [self quoteTurn:gesture.direction==UISwipeGestureRecognizerDirectionLeft ? 1 : -1];
}
- (UIButton *)quoteArrow:(NSInteger)step {
    __weak typeof(self) weak=self;
    UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];
    button.accessibilityLabel=step<0 ? @"上一句" : @"下一句";
    [button setImage:[UIImage systemImageNamed:step<0 ? @"chevron.left" : @"chevron.right"] forState:UIControlStateNormal];
    [button.widthAnchor constraintEqualToConstant:44].active=YES;
    [button.heightAnchor constraintEqualToConstant:44].active=YES;
    button.tintColor=CTAccent();
    [button addAction:[UIAction actionWithHandler:^(__unused UIAction *a){[weak quoteTurn:step];}] forControlEvents:UIControlEventTouchUpInside];
    return button;
}
- (UIView *)quotePicture:(NSDictionary *)item palette:(CTQuotePalette)palette {
    UIColor *ink=CTColor(palette.ink,0xfff9ef);
    UILabel *quote=CTQuizExcerpt(item[@"body"],23,ink);
    NSString *byline=[NSString stringWithFormat:@"%@ · %@  ›",item[@"sender"],CTQuizTime(item[@"date"])];
    UIStackView *author=CTStack(@[CTUserAvatar(item[@"senderID"],item[@"sender"],29),
        CTLabel(byline,13,UIFontWeightRegular,ink)],9,YES);
    author.alignment=UIStackViewAlignmentCenter;
    UIImageView *mark=CTQuizMark(CTColor(palette.mark,palette.paper));
    UIStackView *copy=CTStack(@[mark,quote,author],29,NO);
    copy.alignment=UIStackViewAlignmentFill;
    UIView *words=CTCard(copy,UIColor.clearColor,25,0);
    [words.heightAnchor constraintGreaterThanOrEqualToConstant:277].active=YES;
    UIImageView *landscape=[[UIImageView alloc] initWithImage:CTArt(@"field")];
    [landscape.heightAnchor constraintEqualToAnchor:landscape.widthAnchor multiplier:215./313].active=YES;
    [landscape setContentCompressionResistancePriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *picture=CTStack(@[words,landscape],0,NO);
    picture.backgroundColor=CTColor(palette.paper,palette.night);
    picture.layer.cornerRadius=20;picture.layer.cornerCurve=kCACornerCurveContinuous;picture.clipsToBounds=YES;
    picture.isAccessibilityElement=YES;
    picture.accessibilityLabel=[NSString stringWithFormat:@"%@，%@",quote.text,byline];
    picture.accessibilityHint=@"查看原文";
    __weak typeof(self) weak=self;
    CTTap(picture,^{
        NSDictionary *current=weak.sections.lastObject.lastObject;
        if (weak.valid && !current[@"turning"] && current[@"memory"]==item)
            CSTimeMachineOpenOriginal(weak,weak.session,item);
    });
    return picture;
}
- (void)quotes {
    if (!self.quoteBatch.count) {
        NSArray *items=Shuffled(self.index.messages);
        NSMutableArray *batch=[NSMutableArray array];
        for (NSDictionary *sample in [items subarrayWithRange:NSMakeRange(0,MIN(items.count,sizeof(CTQuotePapers)/sizeof(*CTQuotePapers)))]) {
            NSMutableDictionary *entry=sample.mutableCopy;
            entry[@"sender"]=[self name:entry[@"senderID"]];
            [batch addObject:entry.copy];
        }
        self.quoteBatch=batch;
        self.quotePosition=0;
    }
    if ((NSUInteger)self.quotePosition>=self.quoteBatch.count) return;
    [self groupTitle:nil];
    UILabel *caption=CTLabel(self.quoteCounter,14,UIFontWeightMedium,CTMuted());
    caption.textAlignment=NSTextAlignmentCenter;
    // The bounded batch shares one layout footprint. Even a multiline quote or
    // a larger font cannot move the navigation arrows mid-turn.
    UIView *picture=[UIView new];
    NSMutableArray<UIView *> *cards=[NSMutableArray array];
    for (NSDictionary *entry in self.quoteBatch) {
        UIView *card=[self quotePicture:entry palette:CTQuotePapers[cards.count]];
        BOOL active=cards.count==self.quotePosition;
        card.userInteractionEnabled=active;card.accessibilityElementsHidden=!active;
        card.alpha=active ? 1 : 0;
        card.translatesAutoresizingMaskIntoConstraints=NO;
        [picture addSubview:card];[cards addObject:card];
        [NSLayoutConstraint activateConstraints:@[
            [card.leadingAnchor constraintEqualToAnchor:picture.leadingAnchor],
            [card.trailingAnchor constraintEqualToAnchor:picture.trailingAnchor],
            [card.topAnchor constraintEqualToAnchor:picture.topAnchor],
            [card.bottomAnchor constraintEqualToAnchor:picture.bottomAnchor]]];
    }
    NSMutableArray<UIView *> *edges=[NSMutableArray array];
    UIView *stage=CTCard(picture,UIColor.clearColor,cards.count>1 ? CTQuoteInset : 16,0);
    if (self.quoteBatch.count>1) {
        for (NSNumber *direction in @[@(-1),@1]) {
            BOOL left=direction.integerValue<0;
            UISwipeGestureRecognizer *swipe=[[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(turnPostcard:)];
            swipe.direction=left ? UISwipeGestureRecognizerDirectionRight : UISwipeGestureRecognizerDirectionLeft;
            [stage addGestureRecognizer:swipe];
            UIView *edge=[UIView new];edge.translatesAutoresizingMaskIntoConstraints=NO;
            edge.layer.cornerRadius=20;edge.layer.cornerCurve=kCACornerCurveContinuous;
            edge.userInteractionEnabled=NO;
            [edges addObject:edge];
            [picture addSubview:edge];
            [NSLayoutConstraint activateConstraints:@[
                left ? [edge.rightAnchor constraintEqualToAnchor:picture.leftAnchor constant:-CTQuoteGap]
                     : [edge.leftAnchor constraintEqualToAnchor:picture.rightAnchor constant:CTQuoteGap],
                [edge.widthAnchor constraintEqualToConstant:44],
                [edge.topAnchor constraintEqualToAnchor:picture.topAnchor constant:22],
                [edge.bottomAnchor constraintEqualToAnchor:picture.bottomAnchor constant:-22]]];
        }
        CTQuoteEdges(edges,cards,self.quotePosition);
    }
    UIStackView *stack=CTStack(@[caption,stage],10,NO);
    UIStackView *track=CTStack(@[],0,YES);
    if (self.quoteBatch.count>1) {
        track.distribution=UIStackViewDistributionFillEqually;
        for (NSInteger i=0;i<(NSInteger)self.quoteBatch.count;i++) {
            UIView *tick=[UIView new];
            tick.backgroundColor=i==self.quotePosition ? CTAccent() : CTColor(0xd4dfd8,0x394941);
            [track addArrangedSubview:tick];
        }
        [track.heightAnchor constraintEqualToConstant:4].active=YES;
        UIStackView *pager=CTStack(@[[self quoteArrow:-1],track,[self quoteArrow:1]],8,YES);
        pager.alignment=UIStackViewAlignmentCenter;
        [stack setCustomSpacing:0 afterView:stage];
        [stack addArrangedSubview:pager];
    }
    __weak typeof(self) weak=self;
    UIButton *shuffle=CTButton(@"换一组",@"shuffle",NO,^{
        if (!weak.valid) return;
        weak.quoteBatch=nil;
        [weak render];
    });
    __weak UIView *owner=stack;
    UIButton *save=CTButton(@"加入时光机",@"bookmark",YES,^{
        NSDictionary *current=weak.sections.lastObject.lastObject;
        if (weak.valid && owner && current[@"view"]==owner && !current[@"turning"] && current[@"memory"])
            CSTimeJournalAddMemory(weak,weak.config,current[@"memory"]);
    });
    UIStackView *actions=CTStack(@[shuffle,save],12,YES);
    actions.distribution=UIStackViewDistributionFillEqually;
    [stack addArrangedSubview:actions];
    [self.sections.lastObject addObject:[@{@"view":stack,@"memory":self.quoteBatch[self.quotePosition],
        @"cards":cards,@"edges":edges,@"track":track,@"caption":caption} mutableCopy]];
}
