#import "CSTimeHistoryArt.h"
#import "CSTimeDesign.h"
#import "CSTimeHistoryIndex.h"
#import "CSTimeConversationReport.h"

UIView *CSTimeTrendChart(CSTimeHistoryIndex *index) {
    CSTimeConversationReport *report=index.report;
    NSArray *counts=report.trendCounts,*dates=report.trendDates;
    CGFloat peak=MAX(1,[[counts valueForKeyPath:@"@max.self"] doubleValue]);
    NSDateFormatter *format=[NSDateFormatter new];
    format.calendar=index.calendar;
    format.timeZone=index.calendar.timeZone;
    format.dateFormat=@"yyyy.MM.dd";
    NSDate *last=index.start.timeIntervalSince1970<=1 ? index.lastDate : [index.end dateByAddingTimeInterval:-1];
    UILabel *selection=[UILabel new];
    selection.textColor=CTInk();
    selection.font=[UIFont monospacedDigitSystemFontOfSize:14 weight:UIFontWeightMedium];
    selection.textAlignment=NSTextAlignmentCenter;
    selection.adjustsFontSizeToFitWidth=YES;
    selection.minimumScaleFactor=.75;
    UIStackView *bars=[UIStackView new];
    bars.distribution=UIStackViewDistributionFillEqually;
    [bars.heightAnchor constraintEqualToConstant:94].active=YES;
    __weak UIStackView *weakBars=bars;
    void (^highlight)(UIButton *)=^(UIButton *chosen) {
        for (UIButton *b in weakBars.arrangedSubviews) {
            b.selected=(b==chosen);
            b.alpha=b.selected ? 1 : .42;
        }
        selection.text=chosen.accessibilityLabel;
    };
    for (NSUInteger i=0;i<dates.count;i++) {
        NSDate *start=dates[i],*end=i+1<dates.count ? [dates[i+1] dateByAddingTimeInterval:-1] : last;
        NSString *span=[index.calendar isDate:start inSameDayAsDate:end] ? [format stringFromDate:start] :
            [NSString stringWithFormat:@"%@ – %@",[format stringFromDate:start],[format stringFromDate:end]];
        UIButton *button=[UIButton buttonWithType:UIButtonTypeCustom];
        button.accessibilityLabel=[NSString stringWithFormat:@"%@  ·  %@ 条",span,counts[i]];
        UIView *bar=[UIView new];
        bar.backgroundColor=[counts[i] integerValue] ? CTAccent() : UIColor.tertiaryLabelColor;
        bar.layer.cornerRadius=3;
        bar.userInteractionEnabled=NO;
        bar.translatesAutoresizingMaskIntoConstraints=NO;
        [button addSubview:bar];
        [NSLayoutConstraint activateConstraints:@[[bar.bottomAnchor constraintEqualToAnchor:button.bottomAnchor],
            [bar.centerXAnchor constraintEqualToAnchor:button.centerXAnchor],
            [bar.widthAnchor constraintEqualToAnchor:button.widthAnchor multiplier:.65],
            [bar.heightAnchor constraintEqualToConstant:MAX(2,90*[counts[i] doubleValue]/peak)]]];
        [button addAction:[UIAction actionWithHandler:^(UIAction *a){highlight((UIButton *)a.sender);}]
            forControlEvents:UIControlEventTouchUpInside];
        [bars addArrangedSubview:button];
    }
    highlight((UIButton *)bars.arrangedSubviews.lastObject);
    UILabel *axis=[UILabel new];
    axis.textColor=CTMuted();
    axis.font=[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    axis.textAlignment=NSTextAlignmentCenter;
    axis.text=@"由早到晚排列，点按柱形查看时段消息量";
    UIStackView *chart=[[UIStackView alloc] initWithArrangedSubviews:@[selection,bars,axis]];
    chart.axis=UILayoutConstraintAxisVertical;
    chart.spacing=8;
    return chart;
}

static CGFloat Opacity(NSUInteger count,NSUInteger peak) {
    return count ? .20+.8*sqrt((double)count/MAX(peak,1)) : .07;
}

// Size the 90-day grid to its container. Wider ranges keep the same density
// and start at the newest week. Changes to the palette never move the chart.
@interface CSTimeActivityGrid : UIScrollView
@property(nonatomic,strong) NSMutableArray<UIView *> *tiles;
@property(nonatomic,strong) NSArray<UILabel *> *captions;
@property(nonatomic) NSInteger offset, columns;
@property(nonatomic) CGFloat laidOutWidth;
@end
@implementation CSTimeActivityGrid
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width=self.bounds.size.width;
    if (width<=0 || width==self.laidOutWidth) return;
    BOOL latest=!self.laidOutWidth || self.contentOffset.x+self.laidOutWidth>=self.contentSize.width-1;
    self.laidOutWidth=width;
    CGFloat step=MAX(20,(width-21)/MAX(1,MIN(14,self.columns)));
    for (UILabel *label in self.captions) {
        if (label.tag<0) label.frame=CGRectMake(0,24+(-label.tag-1)*22,18,22);
        else label.frame=CGRectMake(MIN(22+step*label.tag,21+self.columns*step-33),0,33,18);
    }
    for (NSUInteger i=0;i<self.tiles.count;i++) {
        NSInteger slot=i+self.offset;
        UIView *tile=self.tiles[i],*button=tile.superview;
        button.frame=CGRectMake(21+(slot/7)*step,24+(slot%7)*22,step,22);
        tile.frame=CGRectInset(button.bounds,2,2);
    }
    self.contentSize=CGSizeMake(21+self.columns*step,178);
    if (latest) self.contentOffset=CGPointMake(MAX(0,self.contentSize.width-width),0);
}
@end

void CSTimeRecolorActivityChart(UIView *chart,UIColor *color) {
    if (![chart isKindOfClass:CSTimeActivityGrid.class]) return;
    for (UIView *tile in ((CSTimeActivityGrid *)chart).tiles) tile.backgroundColor=color;
}

// Weeks grow to the right. Keep every day a native accessibility element.
UIView *CSTimeActivityChart(CSTimeHistoryIndex *result, NSArray<NSDate *> *days, NSInteger filter,
    UIColor *color, void (^select)(NSDate *day)) {
    CSTimeActivityGrid *scroll=[CSTimeActivityGrid new];
    scroll.tiles=[NSMutableArray arrayWithCapacity:days.count];
    scroll.showsHorizontalScrollIndicator=NO;
    scroll.semanticContentAttribute=UISemanticContentAttributeForceLeftToRight;
    NSUInteger peak=0;
    NSMutableArray *counts=[NSMutableArray arrayWithCapacity:days.count];
    for (NSDate *day in days) {
        NSUInteger all=[result.days[day] unsignedIntegerValue],mine=[result.ownDays[day] unsignedIntegerValue];
        NSUInteger count=filter==1 ? mine : filter==2 ? all-mine : all;
        [counts addObject:@(count)];
        peak=MAX(peak,count);
    }
    scroll.offset=days.count ? ([result.calendar component:NSCalendarUnitWeekday fromDate:days.firstObject]+5)%7 : 0;
    scroll.columns=(days.count+scroll.offset+6)/7;
    NSMutableArray *labels=[NSMutableArray new];
    for (NSInteger i=0;i<7;i+=2){
        UILabel *label=CTLabel([@"一二三四五六日" substringWithRange:NSMakeRange(i,1)],12,UIFontWeightRegular,CTMuted());
        label.tag=-1-i;
        [scroll addSubview:label];
        [labels addObject:label];
    }
    NSInteger lastMonth=-1,lastCol=-2;
    for (NSUInteger i=0;i<days.count;i++) {
        NSDate *day=days[i];
        NSInteger month=[result.calendar component:NSCalendarUnitMonth fromDate:day];
        NSInteger col=(i+scroll.offset)/7;
        if (month!=lastMonth && col-lastCol>=2) {
            UILabel *label=CTLabel([NSString stringWithFormat:@"%ld 月",(long)month],12,UIFontWeightMedium,CTMuted());
            label.tag=col;
            [scroll addSubview:label];
            [labels addObject:label];
            lastCol=col; lastMonth=month;
        }
        NSUInteger n=[counts[i] unsignedIntegerValue];
        UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];
        UIView *tile=[UIView new];
        tile.userInteractionEnabled=NO; tile.layer.cornerRadius=4;
        tile.backgroundColor=color;
        tile.alpha=Opacity(n,peak);
        if ([day isEqual:result.peakDay]) {
            tile.layer.borderColor=CTInk().CGColor;
            tile.layer.borderWidth=1;
        }
        [scroll.tiles addObject:tile];
        [button addSubview:tile];
        button.accessibilityLabel=[NSDateFormatter localizedStringFromDate:day dateStyle:NSDateFormatterLongStyle timeStyle:NSDateFormatterNoStyle];
        button.accessibilityValue=[NSString stringWithFormat:@"%lu 条消息",(unsigned long)n];
        [button addAction:[UIAction actionWithHandler:^(__unused UIAction *a){select(day);}] forControlEvents:UIControlEventTouchUpInside];
        [scroll addSubview:button];
    }
    scroll.captions=labels;
    [scroll.heightAnchor constraintEqualToConstant:178].active=YES;
    return scroll;
}

// A year can have up to three notes, each up to 4,096 characters. The paper
// stays compact while individual long notes remain independently scrollable.
@interface CSTimeNotePages : UIScrollView <UIScrollViewDelegate>
@property(nonatomic,weak) UIPageControl *indicator;
@end
@implementation CSTimeNotePages
- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    if (self.bounds.size.width>0) self.indicator.currentPage=lround(self.contentOffset.x/self.bounds.size.width);
}
@end
UIView *CSTimeYearNotes(NSArray<NSString *> *notes) {
    CSTimeNotePages *pages=[CSTimeNotePages new];
    pages.pagingEnabled=YES;
    pages.delegate=pages;
    pages.showsHorizontalScrollIndicator=NO;
    pages.semanticContentAttribute=UISemanticContentAttributeForceLeftToRight;
    [pages.heightAnchor constraintEqualToConstant:222].active=YES;
    UIStackView *papers=CTStack(@[],0,YES);
    papers.translatesAutoresizingMaskIntoConstraints=NO;
    papers.semanticContentAttribute=UISemanticContentAttributeForceLeftToRight;
    [pages addSubview:papers];
    [NSLayoutConstraint activateConstraints:@[
        [papers.leadingAnchor constraintEqualToAnchor:pages.contentLayoutGuide.leadingAnchor],
        [papers.topAnchor constraintEqualToAnchor:pages.contentLayoutGuide.topAnchor],
        [papers.trailingAnchor constraintEqualToAnchor:pages.contentLayoutGuide.trailingAnchor],
        [papers.bottomAnchor constraintEqualToAnchor:pages.contentLayoutGuide.bottomAnchor],
        [papers.heightAnchor constraintEqualToAnchor:pages.frameLayoutGuide.heightAnchor]]];
    for (NSString *note in notes) {
        UITextView *text=[UITextView new];
        text.editable=NO; text.selectable=NO;
        text.backgroundColor=UIColor.clearColor;
        text.textContainerInset=UIEdgeInsetsZero;
        text.textContainer.lineFragmentPadding=0;
        NSMutableParagraphStyle *paragraph=[NSMutableParagraphStyle new];
        paragraph.minimumLineHeight=32;
        paragraph.maximumLineHeight=32;
        text.attributedText=[[NSAttributedString alloc] initWithString:note attributes:@{NSParagraphStyleAttributeName:paragraph,
            NSFontAttributeName:CTSerif(17),NSForegroundColorAttributeName:CTColor(0x654532,0xf4e8ce)}];
        UILabel *title=CTLabel(@"我的后记",12,UIFontWeightMedium,CTColor(0xc05839,0xeb9f76));
        UIImageView *stamp=[[UIImageView alloc] initWithImage:CTArt(@"stamp0")];
        stamp.contentMode=UIViewContentModeScaleAspectFit;
        stamp.transform=CGAffineTransformMakeRotation(.16);
        [stamp.widthAnchor constraintEqualToConstant:42].active=YES;
        [stamp.heightAnchor constraintEqualToConstant:42].active=YES;
        UIView *paper=CTCard(CTStack(@[title,text,CTStack(@[[UIView new],stamp],0,YES)],6,NO),
            CTColor(0xfffcf3,0x39372f),18,16);
        [papers addArrangedSubview:paper];
        [paper.widthAnchor constraintEqualToAnchor:pages.frameLayoutGuide.widthAnchor].active=YES;
    }
    if (notes.count<2) return pages;
    UIPageControl *indicator=[UIPageControl new];
    indicator.currentPageIndicatorTintColor=CTAccent();
    indicator.pageIndicatorTintColor=[CTAccent() colorWithAlphaComponent:.2];
    indicator.numberOfPages=notes.count;
    pages.indicator=indicator;
    __weak CSTimeNotePages *weak=pages;
    [indicator addAction:[UIAction actionWithHandler:^(UIAction *action){
        NSInteger i=[(UIPageControl *)action.sender currentPage];
        [weak setContentOffset:CGPointMake(i*weak.bounds.size.width,0) animated:YES];
    }] forControlEvents:UIControlEventValueChanged];
    return CTStack(@[pages,indicator],0,NO);
}

static UIColor *ArtColor(NSInteger value) {
    return [UIColor colorWithRed:((value>>16)&255)/255. green:((value>>8)&255)/255. blue:(value&255)/255. alpha:1];
}
// Export uses a fixed canvas. The device text-size setting must not crop
// the year or cause the statistics to overlap the artwork on the shared image.
static UIFont *PosterFont(CGFloat size) {
    return [UIFont fontWithName:@"SongtiSC-Bold" size:size] ?: [UIFont systemFontOfSize:size weight:UIFontWeightSemibold];
}
static void Line(NSString *text,CGRect bounds,UIFont *font,UIColor *color) {
    NSMutableParagraphStyle *p=[NSMutableParagraphStyle new];
    p.alignment=NSTextAlignmentCenter;
    p.lineBreakMode=NSLineBreakByTruncatingTail;
    [text drawInRect:bounds withAttributes:@{NSForegroundColorAttributeName:color, NSParagraphStyleAttributeName:p, NSFontAttributeName:font}];
}
static void Roll(CGRect frame,CGFloat radius,UIColor *color) {
    [color setFill]; [[UIBezierPath bezierPathWithRoundedRect:frame cornerRadius:radius] fill];
}

// The rendered preview is the exact image handed to UIActivityViewController.
// No names, copy or photos enter it unless independently enabled by the user.
UIImage *CSTimeYearImage(CSTimeHistoryIndex *r, NSInteger year, NSString *name, NSString *caption,
    UIImage *photo, BOOL details) {
    UIGraphicsImageRendererFormat *format=[UIGraphicsImageRendererFormat defaultFormat];
    format.scale=3; format.opaque=YES;
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(400,580) format:format];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx){
        UIColor *ink=ArtColor(0x183c3a),*green=ArtColor(0x187862),*light=ArtColor(0x617970);
        Roll(CGRectMake(0,0,400,580),0,ArtColor(0xfbf8ed));
        Line(name.length ? name : @"那些聊过天的日子",CGRectMake(22,23,356,32),PosterFont(21),ArtColor(0x2e6554));
        Line(@(year).stringValue,CGRectMake(22,52,356,82),PosterFont(70),ink);
        UIImage *scene=photo ?: CTArt(@"train");
        if (scene.size.width>0 && scene.size.height>0) {
            CGContextRef c=ctx.CGContext;
            CGContextSaveGState(c);
            CGContextClipToRect(c,CGRectMake(0,135,400,184));
            CGFloat scale=MAX(400/scene.size.width,184/scene.size.height);
            CGFloat w=scene.size.width*scale,h=scene.size.height*scale;
            [scene drawInRect:CGRectMake(200-w/2,227-h/2,w,h)];
            CGContextRestoreGState(c);
        }
        if (details) {
            NSArray *values=@[@(r.days.count),@(r.total),@(r.longest)];
            NSArray *labels=@[@"聊天天数",@"消息条数",@"最长连续天数"];
            for(NSInteger i=0;i<3;i++){
                NSString *n=[NSNumberFormatter localizedStringFromNumber:values[i] numberStyle:NSNumberFormatterDecimalStyle];
                Line(n,CGRectMake(10+126*i,338,128,38),PosterFont(n.length>6 ? 22 : 28),ink);
                Line(labels[i],CGRectMake(10+126*i,378,128,24),[UIFont systemFontOfSize:15 weight:UIFontWeightMedium],light);
            }
            NSDate *d=r.start;
            NSUInteger peak=[r.days[r.peakDay] unsignedIntegerValue];
            NSInteger offset=([r.calendar component:NSCalendarUnitWeekday fromDate:d]+5)%7;
            for (int day=0;day<366 && [d compare:r.end]==NSOrderedAscending;day++) {
                NSUInteger n=[r.days[d] unsignedIntegerValue];
                Roll(CGRectMake(24+(day+offset)/7*6.56,421+(day+offset)%7*7,5.4,5.8),.9,[green colorWithAlphaComponent:Opacity(n,peak)]);
                d=[r.calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:d options:0];
            }
            NSString *peakDay=[NSString stringWithFormat:@"%ld 月 %ld 日，我们聊得最热闹。",(long)[r.calendar component:NSCalendarUnitMonth fromDate:r.peakDay],(long)[r.calendar component:NSCalendarUnitDay fromDate:r.peakDay]];
            Line(peakDay,CGRectMake(20,caption.length ? 481 : 495,360,32),PosterFont(19),ink);
        }
        if (caption.length || !details) {
            Line(caption.length ? caption : @"愿来年，也有聊不完的话。",CGRectMake(23,details ? 511 : 411,354,38),
                PosterFont(details ? 16 : 21),green);
        }
        Line(@"仅基于本机可读取的消息",CGRectMake(26,541,348,25),[UIFont systemFontOfSize:13],light);
    }];
}
