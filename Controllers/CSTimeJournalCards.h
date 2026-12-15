// Private drawing and layout helpers shared by the journal grid and the opened letter.
#import "CSTimeDesign.h"

static NSString *JournalDay(NSString *day) {
    return [day stringByReplacingOccurrencesOfString:@"-" withString:@"."];
}
static UIColor *JournalMint(void) { return CTColor(0xE1EFE6,0x203932); }
static UIColor *JournalBrown(void) { return CTColor(0x664331,0xF4D6B7); }

static UIView *JournalPanel(UIView *parent,CGRect frame,UIColor *color,CGFloat radius) {
    UIView *v=[[UIView alloc] initWithFrame:frame];
    v.backgroundColor=color;
    v.layer.cornerRadius=radius;
    v.layer.cornerCurve=kCACornerCurveContinuous;
    [parent addSubview:v];
    return v;
}
static UILabel *JournalLabel(UIView *parent,CGRect frame,NSString *text,CGFloat size,UIColor *color) {
    UILabel *label=CTLabel(text,size,UIFontWeightMedium,color);
    label.translatesAutoresizingMaskIntoConstraints=YES;
    label.frame=frame;
    label.numberOfLines=1;
    label.adjustsFontSizeToFitWidth=YES;
    label.minimumScaleFactor=.78;
    [parent addSubview:label];
    return label;
}
static UILabel *JournalCenter(UIView *parent,CGRect frame,NSString *text,CGFloat size,UIColor *color) {
    UILabel *label=JournalLabel(parent,frame,text,size,color);
    label.textAlignment=NSTextAlignmentCenter;
    return label;
}
static UILabel *JournalText(UIView *parent,CGRect frame,NSString *text,CGFloat size,CGFloat spacing,UIColor *color) {
    // Preview only. The editor retains and opens the complete text.
    if (text.length>256)
        text=[[text substringWithRange:[text rangeOfComposedCharacterSequencesForRange:NSMakeRange(0,255)]] stringByAppendingString:@"…"];
    UILabel *label=JournalLabel(parent,frame,text,size,color);
    label.numberOfLines=0;
    label.adjustsFontSizeToFitWidth=NO;
    label.font=CTSerif(size);
    NSMutableParagraphStyle *paragraph=[NSMutableParagraphStyle new];
    paragraph.lineSpacing=spacing;
    paragraph.lineBreakMode=NSLineBreakByTruncatingTail;
    label.attributedText=[[NSAttributedString alloc] initWithString:text ?: @"" attributes:@{NSParagraphStyleAttributeName:paragraph}];
    CGSize fit=[label sizeThatFits:CGSizeMake(frame.size.width,CGFLOAT_MAX)];
    frame.size.height=MIN(frame.size.height,ceil(fit.height)+1);
    label.frame=frame;
    return label;
}
static UIImageView *JournalImage(UIView *parent,CGRect frame,UIImage *image,CGFloat radius) {
    UIImageView *view=[[UIImageView alloc] initWithImage:image];
    view.frame=frame;
    view.contentMode=UIViewContentModeScaleAspectFill;
    view.clipsToBounds=YES;
    view.layer.cornerRadius=radius;
    [parent addSubview:view];
    return view;
}
static void JournalIcon(UIView *parent,CGRect frame,NSString *symbol,UIColor *ink) {
    UIImageView *v=JournalImage(parent,frame,[UIImage systemImageNamed:symbol],0);
    v.contentMode=UIViewContentModeScaleAspectFit;
    v.tintColor=ink;
}
static UIButton *JournalAction(UIView *parent,CGRect frame,NSString *title,dispatch_block_t action) {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];
    b.frame=frame;
    b.titleLabel.font=[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    b.titleLabel.adjustsFontSizeToFitWidth=YES;
    b.titleLabel.minimumScaleFactor=.78;
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:CTAccent() forState:UIControlStateNormal];
    [b addAction:[UIAction actionWithHandler:^(__unused UIAction *a){ action(); }] forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:b];
    return b;
}
static void JournalCTA(UIView *parent,CGRect frame,NSString *title,NSString *icon,UIColor *color,dispatch_block_t action) {
    UIButton *button=JournalAction(parent,frame,[@"  " stringByAppendingString:title],action);
    button.backgroundColor=color;
    button.layer.cornerRadius=CGRectGetHeight(frame)/2;
    button.tintColor=UIColor.whiteColor;
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [button setImage:[UIImage systemImageNamed:icon] forState:UIControlStateNormal];
}
static void JournalTabs(UIView *parent,CGFloat top,NSArray *titles,NSUInteger selected,void (^change)(NSUInteger)) {
    UIView *tabs=CTTabs(titles,selected,^(NSInteger i){ change(i); });
    tabs.frame=CGRectMake(0,top,CGRectGetWidth(parent.bounds),48);
    [parent addSubview:tabs];
}
static void JournalProgress(UIView *parent,NSDictionary *counts,NSUInteger waiting,NSUInteger memory,NSString *name) {
    CGFloat w=CGRectGetWidth(parent.bounds);
    UIView *panel=JournalPanel(parent,CGRectMake(0,12,w,158),JournalMint(),22);
    CGFloat diameter=MIN(108,w*.31), mid=diameter/2+18;
    CGPoint center=CGPointMake(mid,79);
    NSUInteger done=[counts[@"done"] unsignedIntegerValue], total=[counts[@"wish"] unsignedIntegerValue];
    // Bound the number of strokes even for a full account of 4096 wishes.
    NSUInteger ticks=MAX(1,MIN(24,total));
    CGFloat step=2*M_PI/ticks;
    for (NSUInteger i=0;i<ticks;i++) {
        CGFloat start=-M_PI_2+step*i+.095, end=start+step-.19;
        CAShapeLayer *line=[CAShapeLayer layer];
        line.path=[UIBezierPath bezierPathWithArcCenter:center radius:diameter/2 startAngle:start endAngle:end clockwise:YES].CGPath;
        line.fillColor=UIColor.clearColor.CGColor;
        line.lineWidth=5; line.lineCap=kCALineCapRound;
        line.strokeColor=(i<round((double)done*ticks/MAX(1,total)) ? CTAccent() : [CTMuted() colorWithAlphaComponent:.20]).CGColor;
        [panel.layer addSublayer:line];
    }
    NSString *amount=[NSString stringWithFormat:@"%lu / %lu",(unsigned long)done,(unsigned long)total];
    UILabel *number=JournalCenter(panel,CGRectMake(26,56,diameter-16,30),amount,23,CTAccent());
    number.font=CTSerif(23);
    number.minimumScaleFactor=.45;
    JournalCenter(panel,CGRectMake(22,88,diameter-8,20),@"已实现",12,CTAccent());
    CGFloat x=diameter+42;
    JournalLabel(panel,CGRectMake(x,28,w-x-17,34),name,20,CTInk()).font=CTSerif(20);
    for (NSUInteger i=0;i<2;i++) {
        JournalLabel(panel,CGRectMake(x,76+30*i,w-x-65,24),i ? @"留作回忆" : @"仍在期待",14,CTMuted());
        JournalLabel(panel,CGRectMake(w-72,76+30*i,52,24),[NSString stringWithFormat:@"%lu 个",(unsigned long)(i ? memory : waiting)],14,CTInk()).textAlignment=NSTextAlignmentRight;
    }
}

static void JournalWish(UIView *card,NSDictionary *entry,NSString *name,NSString *text,NSUInteger index) {
    CGFloat w=CGRectGetWidth(card.bounds),h=CGRectGetHeight(card.bounds);
    NSArray *colors=@[CTColor(0xFFF0D3,0x453622),CTColor(0xE4ECF4,0x233447),
                     CTColor(0xE5EFD9,0x293924),CTColor(0xF6E7DC,0x452F27)];
    NSArray *tones=@[CTColor(0xB56A1F,0xFDBC70),CTColor(0x50759D,0xA4C4E9),
                    CTColor(0x437950,0x9AC699),CTColor(0xBC5838,0xEEA58A)];
    UIColor *tone=tones[index%4];
    card.backgroundColor=colors[index%4];
    NSString *state=entry[@"status"];
    JournalIcon(card,CGRectMake(15,15,18,18),[state isEqual:@"done"] ? @"checkmark.circle.fill" :
                ([state isEqual:@"memory"] ? @"bookmark.fill" : @"star"),tone);
    JournalLabel(card,CGRectMake(37,13,w-51,23),JournalDay(entry[@"date"]),12,tone).textAlignment=NSTextAlignmentRight;
    JournalText(card,CGRectMake(15,48,w-30,h-106),text,17,5,CTInk());
    if (name.length) JournalLabel(card,CGRectMake(15,h-40,w-76,25),name,12,tone);
    else JournalIcon(card,CGRectMake(16,h-39,16,18),@"arrow.right",tone);
    NSArray *icons=@[@"play.rectangle.fill",@"mountain.2.fill",@"leaf.fill",@"sun.haze.fill"];
    NSString *icon=icons[index%icons.count];
    if (![UIImage systemImageNamed:icon]) icon=@"sun.max.fill";
    JournalIcon(card,CGRectMake(w-60,h-56,44,40),icon,[tone colorWithAlphaComponent:.76]);
}
static void JournalSaved(UIView *card,NSDictionary *entry,NSString *name,NSString *text,NSUInteger index) {
    CGFloat w=CGRectGetWidth(card.bounds),h=CGRectGetHeight(card.bounds);
    NSArray *papers=@[JournalMint(),CTColor(0xF4E9CC,0x433725),CTColor(0xE3EBF5,0x25384B)];
    NSUInteger style=index%3;
    card.backgroundColor=papers[style];
    JournalIcon(card,CGRectMake(14,16,22,21),@[@"quote.opening",@"pencil.line",@"moon.stars"][style],CTMuted());
    JournalText(card,CGRectMake(14,52,w-28,h-96),text,16,5,CTInk());
    NSString *date=JournalDay(entry[@"date"]);
    NSString *meta=[NSString stringWithFormat:@"%@   ·   %@",[date substringFromIndex:5],name];
    JournalLabel(card,CGRectMake(14,h-38,w-28,24),meta,12,CTMuted());
}
static void JournalSealed(UIView *card,NSDictionary *entry,NSString *name,BOOL due) {
    CGFloat w=CGRectGetWidth(card.bounds);
    BOOL opened=entry[@"opened"]!=nil;
    JournalIcon(card,CGRectMake(16,15,16,18),opened ? @"envelope.open" : due ? @"envelope" : @"lock",JournalBrown());
    JournalLabel(card,CGRectMake(42,13,w-55,24),opened ? @"拆信日期" : due ? @"可以拆信了" : @"开启日期",13,CTMuted());
    JournalLabel(card,CGRectMake(15,49,w-30,32),JournalDay(entry[@"opened"] ?: entry[@"unlock"]),20,JournalBrown()).font=CTSerif(20);
    NSString *subtitle=name.length ? name : [NSString stringWithFormat:@"%@ 封存",JournalDay(entry[@"date"])];
    JournalLabel(card,CGRectMake(15,92,w-28,22),subtitle,13,CTMuted());
}
static void JournalEnvelope(UIView *parent,NSDictionary *entry,NSDictionary *counts,NSString *name,dispatch_block_t open) {
    CGFloat w=CGRectGetWidth(parent.bounds);
    BOOL due=[counts[@"due"] integerValue]>0;
    UIView *paper=JournalPanel(parent,CGRectMake(0,10,w,414),CTColor(0xFBF0D7,0x3B3025),24);
    NSString *amount=[NSString stringWithFormat:@"%@ 封待拆    /    共 %@ 封",counts[@"due"],counts[@"capsule"]];
    JournalCenter(paper,CGRectMake(16,20,w-32,27),amount,14,JournalBrown());
    NSString *title=due ? @"今天，可以拆信了" : [NSString stringWithFormat:@"%@ 开启",JournalDay(entry[@"unlock"])];
    JournalCenter(paper,CGRectMake(18,55,w-36,40),title,25,JournalBrown()).font=CTSerif(25);
    UIImageView *envelope=JournalImage(paper,CGRectMake(17,110,w-34,188),CTArt(@"envelope"),0);
    envelope.contentMode=UIViewContentModeScaleAspectFit;
    envelope.transform=CGAffineTransformMakeRotation(-.055);
    envelope.clipsToBounds=NO;
    envelope.layer.shadowColor=UIColor.blackColor.CGColor;
    envelope.layer.shadowOpacity=.14;
    envelope.layer.shadowOffset=CGSizeMake(0,9);
    envelope.layer.shadowRadius=10;
    NSString *date=[NSString stringWithFormat:@"%@%@封存于 %@",name ?: @"",name.length ? @"  ·  " : @"",JournalDay(entry[@"date"])];
    JournalCenter(paper,CGRectMake(19,310,w-38,25),date,14,JournalBrown());
    JournalCTA(paper,CGRectMake((w-168)/2,349,168,45),due ? @"拆开胶囊" : @"查看开启日",due ? @"envelope" : @"lock",
               CTColor(0xA64D30,0xA74C33),open);
}
