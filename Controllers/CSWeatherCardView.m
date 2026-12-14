#import "CSWeatherCardView.h"
#import "CSCalendarImageDates.h"
#import "CSCalendarImageView.h"
#import "CSWeatherDusk.h"
#import "CSSettingsTableViewController.h"
#import "CSSettingTableViewCell.h"

static NSString *CSWTemperature(NSNumber *number) {
    return [number isKindOfClass:NSNumber.class] ? [NSString stringWithFormat:@"%ld°", (long)number.integerValue] : @"--";
}

static BOOL CSWEnabled(NSDictionary *snapshot, NSString *key) {
    return !snapshot[key] || [snapshot[key] boolValue];
}

static NSString *CSWNotice(NSDictionary *snapshot) {
    if ([snapshot[@"status"] length]) return snapshot[@"status"];
    if (!CSWEnabled(snapshot, @"remind")) return nil;
    return [snapshot[@"alert"] length] ? snapshot[@"alert"] : snapshot[@"summary"];
}

static NSString *CSWAttribution(NSDictionary *snapshot) {
    NSString *provider = snapshot[@"provider"];
    if (!provider.length) return @"";
    if (!CSWEnabled(snapshot, @"showAir") || ![snapshot[@"air"] length]) return provider;
    return [provider stringByAppendingString:[provider isEqual:@"Open-Meteo"] ? @" · 美国 AQI" : @" · 中国 AQI"];
}

// Both supported AQI scales use the same first five index cutoffs.
static UIColor *CSWAirColor(NSString *air, BOOL dark) {
    NSInteger value = [[[air componentsSeparatedByString:@" "] lastObject] integerValue];
    if (value <= 50) return CSCalendarColor(dark ? 0x98f0d8 : 0x0c805c);
    if (value <= 100) return CSCalendarColor(dark ? 0xffdf85 : 0x886400);
    if (value <= 150) return CSCalendarColor(dark ? 0xffca85 : 0xa7540d);
    if (value <= 200) return CSCalendarColor(dark ? 0xffb5ad : 0xbd2920);
    if (value <= 300) return CSCalendarColor(dark ? 0xe3bbff : 0x802da8);
    return CSCalendarColor(dark ? 0xffade2 : 0x861346);
}

static NSString *CSWDate(NSDate *date, BOOL full) {
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    NSDateComponents *d = [calendar components:NSCalendarUnitMonth|NSCalendarUnitDay|NSCalendarUnitWeekday|
                          NSCalendarUnitYear|NSCalendarUnitWeekOfYear fromDate:date];
    if (full) return [NSString stringWithFormat:@"%ld年%ld月%ld日 · 第%ld周", (long)d.year, (long)d.month, (long)d.day, (long)d.weekOfYear];
    return [NSString stringWithFormat:@"%ld月%ld日  周%@", (long)d.month, (long)d.day, @[@"日",@"一",@"二",@"三",@"四",@"五",@"六"][d.weekday-1]];
}

static UIImage *CSWDusk(void) {
    static UIImage *image;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        image = [UIImage imageWithData:[[NSData alloc] initWithBase64EncodedString:CSWeatherDuskJPEG options:0] scale:2];
    });
    return image;
}

static void CSWFill(CGRect rect, CGFloat radius, UIColor *color) {
    [color setFill];
    if (radius > 0) [[UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:radius] fill];
    else UIRectFill(rect);
}

// Coordinates are logical points. Fit short values to narrow columns and truncate long user text.
static void CSWText(NSString *text, CGFloat x, CGFloat centerY, CGFloat width, CGFloat size, UIFontWeight weight,
                    UIColor *color, NSTextAlignment alignment) {
    if (!text.length || width <= 0) return;
    UIFont *font = [UIFont systemFontOfSize:size weight:weight];
    CGFloat measured = [text sizeWithAttributes:@{NSFontAttributeName:font}].width;
    if (measured > width) {
        font = [UIFont systemFontOfSize:size * MAX(.80, width/measured) weight:weight];
    }
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.lineBreakMode = NSLineBreakByTruncatingTail;
    paragraph.alignment = alignment;
    CGRect rect = CGRectMake(x, centerY - font.lineHeight/2, width, ceil(font.lineHeight)+1);
    [text drawInRect:rect withAttributes:@{NSFontAttributeName:font, NSForegroundColorAttributeName:color,
                                           NSParagraphStyleAttributeName:paragraph}];
}

static void CSWIcon(NSString *name, CGFloat x, CGFloat y, CGFloat side, UIColor *color) {
    UIImage *icon = [UIImage systemImageNamed:name.length ? name : @"cloud.fill"];
    if (!icon) icon = [UIImage systemImageNamed:@"cloud.fill"];
    CGFloat ratio = side / MAX(1, MAX(icon.size.width, icon.size.height));
    CGSize size = CGSizeMake(icon.size.width * ratio, icon.size.height * ratio);
    [[icon imageWithTintColor:color renderingMode:UIImageRenderingModeAlwaysOriginal]
        drawInRect:CGRectMake(x-size.width/2, y-size.height/2, size.width, size.height)];
}

typedef NS_ENUM(NSInteger, CSWeatherSection) {
    CSWeatherHome, CSWeatherOverview, CSWeatherHours, CSWeatherDays, CSWeatherItems
};

@interface CSWeatherDetails : CSSettingsTableViewController
@property(nonatomic, copy) NSDictionary *snapshot;
@property(nonatomic, strong) CSWeatherCardView *sourceCard;
@property(nonatomic) BOOL standalone;
@property(nonatomic) BOOL invalidated;
@end

@interface CSWeatherCardView ()
@property(nonatomic, copy) NSDictionary *snapshot;
@property(nonatomic, weak) CSWeatherDetails *details;
@property(nonatomic) CSWeatherSection section;
@property(nonatomic, strong) UIColor *ink, *muted, *rule, *accent;
@end

@implementation CSWeatherCardView

+ (CGFloat)heightForStyle:(NSInteger)style {
    return style == 1 ? 260 : style == 2 ? 134 : 235;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.contentMode = UIViewContentModeRedraw;
        self.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        self.isAccessibilityElement = YES;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(dayChanged:)
            name:UIApplicationSignificantTimeChangeNotification object:nil];
    }
    return self;
}

- (void)dayChanged:(NSNotification *)notification {
    // Location or network failure can leave the data unchanged across midnight.
    [self setNeedsDisplay];
}

- (void)applySnapshot:(NSDictionary *)snapshot {
    if ([_snapshot isEqual:snapshot]) return;
    _snapshot = snapshot.copy;
    self.details.snapshot = snapshot;
    self.accessibilityTraits = self.section == CSWeatherHome ? UIAccessibilityTraitButton : UIAccessibilityTraitStaticText;
    self.accessibilityHint = self.section == CSWeatherHome ? @"轻点查看天气与事项详情" : nil;
    [self setNeedsDisplay];
}

- (NSString *)accessibilityLabel {
    NSDictionary *s = self.snapshot;
    NSMutableArray *text = [NSMutableArray array];
    if (self.section == CSWeatherHome) {
        [text addObjectsFromArray:@[CSWDate(NSDate.date, NO), CSCalendarImageLunarTitle(NSDate.date, NSTimeZone.localTimeZone),
            s[@"place"] ?: @"", s[@"condition"] ?: @"", CSWTemperature(s[@"temp"]),
            CSWEnabled(s, @"showAir") ? s[@"air"] ?: @"" : @"", CSWNotice(s) ?: @""]];
    }
    if (self.section == CSWeatherHome) {
        if (![s[@"items"] count]) [text addObject:s[@"empty"] ?: @"近期暂无事项"];
        for (NSDictionary *item in s[@"items"]) [text addObjectsFromArray:@[item[@"title"] ?: @"", item[@"time"] ?: @""]];
    } else if (self.section == CSWeatherHours) {
        for (NSDictionary *h in s[@"hours"]) [text addObjectsFromArray:@[h[@"time"] ?: @"", CSWTemperature(h[@"temp"])]];
    } else if (self.section == CSWeatherDays) {
        for (NSDictionary *d in s[@"days"]) [text addObjectsFromArray:@[d[@"day"] ?: @"", d[@"condition"] ?: @"",
            CSWTemperature(d[@"low"]), CSWTemperature(d[@"high"])]];
    }
    return [text componentsJoinedByString:@"，"];
}

- (BOOL)showingDetails { return self.details.viewIfLoaded.window && !self.details.invalidated; }
- (void)detailsVisibilityChanged {}

- (void)presentDetailsFrom:(UIViewController *)owner {
    if (!owner.viewIfLoaded.window || owner.presentedViewController || owner.isBeingDismissed ||
        owner.isMovingFromParentViewController || !self.snapshot || self.details) return;
    UINavigationController *navigation=owner.navigationController;
    if (navigation && (navigation.presentedViewController || navigation.transitionCoordinator)) return;
    // A conversation list can be embedded in the visible host controller.
    UIViewController *parent=owner;
    while (parent && parent!=navigation.topViewController) parent=parent.parentViewController;
    if (navigation && !parent) return;
    CSWeatherDetails *controller = [[CSWeatherDetails alloc] initWithStyle:UITableViewStyleInsetGrouped];
    self.details = controller;
    controller.sourceCard = self;
    controller.snapshot = self.snapshot;
    if (navigation) {
        [navigation pushViewController:controller animated:YES];
        return;
    }
    controller.standalone = YES;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:controller];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [owner presentViewController:nav animated:YES completion:nil];
}

- (void)drawBackground:(NSInteger)style {
    BOOL mountain = style == 1;
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    self.ink = mountain ? UIColor.whiteColor : CSCalendarColor(dark ? 0xeff6ff : 0x192f49);
    self.muted = CSCalendarColor(mountain ? 0xd6e4f7 : dark ? 0xb3c3d6 : 0x60738b);
    self.rule = mountain || dark ? [UIColor.whiteColor colorWithAlphaComponent:.21] : CSCalendarColor(0xdae6f1);
    self.accent = CSCalendarColor(mountain ? 0xcbebff : dark ? 0x72bfff : 0x3389e9);
    if (mountain) {
        [CSWDusk() drawInRect:self.bounds];
    } else if (style == 0) {
        NSArray *colors = @[(id)CSCalendarColor(dark ? 0x1e3853 : 0xdcedff).CGColor,
                            (id)CSCalendarColor(dark ? 0x1b2330 : 0xffffff).CGColor];
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, NULL);
        CGContextDrawLinearGradient(UIGraphicsGetCurrentContext(), gradient, CGPointZero,
            CGPointMake(self.bounds.size.width*.22, self.bounds.size.height*.77), kCGGradientDrawsAfterEndLocation);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
    } else {
        CSWFill(self.bounds, 0, UIColor.secondarySystemGroupedBackgroundColor);
    }
}

- (void)drawWeatherAt:(CGFloat)y width:(CGFloat)width {
    NSDictionary *s = self.snapshot;
    CGFloat dateWidth = MIN(112, width * .32);
    CGFloat symbol = MIN(38, width * .115);
    CSWIcon(s[@"symbol"], symbol/2, y, symbol, self.accent);
    CGFloat tempWidth = MIN(68, width * .165);
    CSWText(CSWTemperature(s[@"temp"]), symbol+3, y, tempWidth, 36, UIFontWeightMedium, self.ink, NSTextAlignmentCenter);
    CGFloat x = symbol + tempWidth + 8, w = width - dateWidth - x - 2;
    NSString *location = s[@"place"], *condition = s[@"condition"];
    NSString *title = condition.length && location.length ? [NSString stringWithFormat:@"%@ · %@",location,condition] :
        condition.length ? condition : location.length ? location : @"天气";
    CSWText(title, x, y-9, w, 14, UIFontWeightSemibold, self.ink, NSTextAlignmentLeft);
    NSString *range = s[@"low"] && s[@"high"] ? [NSString stringWithFormat:@"%@–%@",CSWTemperature(s[@"low"]),CSWTemperature(s[@"high"])] : @"暂无气温";
    NSString *air = CSWEnabled(s,@"showAir") ? s[@"air"] : nil;
    CGFloat badge = air.length ? MIN(49, w*.46) : 0;
    CSWText(range, x, y+10, w-badge, 12, UIFontWeightRegular, self.muted, NSTextAlignmentLeft);
    if (badge > 0) {
        UIColor *color = CSWAirColor(air, [self.ink isEqual:UIColor.whiteColor] ||
                                    self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
        CSWFill(CGRectMake(x+w-badge+1, y+2, badge-1, 16), 5, [color colorWithAlphaComponent:.13]);
        CSWText(air,x+w-badge+2,y+10,badge-3,10.5,UIFontWeightMedium,color,NSTextAlignmentCenter);
    }
    NSDate *now = NSDate.date;
    CSWText(CSWDate(now,NO),width-dateWidth,y-9,dateWidth,14,UIFontWeightSemibold,self.ink,NSTextAlignmentRight);
    CSWText(CSCalendarImageLunarTitle(now,NSTimeZone.localTimeZone),width-dateWidth,y+10,dateWidth,12,UIFontWeightRegular,self.muted,NSTextAlignmentRight);
}

- (void)drawHoursAt:(CGFloat)y width:(CGFloat)width plot:(BOOL)plot {
    NSArray *hours = self.snapshot[@"hours"];
    NSUInteger count = MIN(6, hours.count);
    if (!count) {
        CSWText(@"暂无分时预报",0,y+32,width,12,UIFontWeightRegular,self.muted,NSTextAlignmentCenter);
        return;
    }
    CGFloat column = width/count, low = CGFLOAT_MAX, high = -CGFLOAT_MAX;
    for (NSDictionary *hour in hours) {
        CGFloat temp = [hour[@"temp"] doubleValue];
        low = MIN(low,temp);
        high = MAX(high,temp);
    }
    UIBezierPath *line = [UIBezierPath bezierPath];
    CGPoint points[6];
    for (NSUInteger i = 0; i < count; i++) {
        NSDictionary *hour = hours[i];
        CGFloat x = column*i;
        UIColor *color = plot && !i ? self.accent : self.ink;
        CSWText(hour[@"time"],x,y+9,column,plot ? 11 : 12,UIFontWeightMedium,i ? self.muted : color,NSTextAlignmentCenter);
        CSWText(CSWTemperature(hour[@"temp"]),x,y+56,column,plot ? 12 : 14,UIFontWeightMedium,color,NSTextAlignmentCenter);
        if (!plot) {
            CSWIcon(hour[@"symbol"],x+column/2,y+32,21,self.accent);
            continue;
        }
        CGFloat u = high > low ? ([hour[@"temp"] doubleValue] - low)/(high - low) : .5;
        points[i] = CGPointMake(x+column/2, y+41-u*18);
        if (i) [line addLineToPoint:points[i]];
        else [line moveToPoint:points[i]];
    }
    if (!plot) return;
    UIBezierPath *shade = [line copy];
    [shade addLineToPoint:CGPointMake(width-column/2,y+47)];
    [shade addLineToPoint:CGPointMake(column/2,y+47)];
    [shade closePath];
    [[self.accent colorWithAlphaComponent:.10] setFill];
    [shade fill];
    [self.accent setStroke];
    line.lineWidth = 1.6;
    [line stroke];
    for (NSUInteger i = 0; i < count; i++) {
        CGFloat radius = i ? 2.3 : 3.1;
        UIBezierPath *dot = [UIBezierPath bezierPathWithArcCenter:points[i] radius:radius startAngle:0 endAngle:2*M_PI clockwise:YES];
        [(i ? UIColor.systemBackgroundColor : self.accent) setFill];
        [dot fill];
        dot.lineWidth = 1.2;
        [dot stroke];
    }
}

- (void)drawDaysAt:(CGFloat)y width:(CGFloat)width expanded:(BOOL)expanded {
    NSArray *days = self.snapshot[@"days"];
    NSUInteger count = MIN(3,days.count);
    if (!count) {
        CSWText(@"暂无每日预报",0,y+22,width,12,UIFontWeightRegular,self.muted,NSTextAlignmentCenter);
        return;
    }
    CGFloat low = CGFLOAT_MAX, high = -CGFLOAT_MAX;
    for (NSDictionary *day in days) {
        low = MIN(low,[day[@"low"] doubleValue]);
        high = MAX(high,[day[@"high"] doubleValue]);
    }
    for (NSUInteger i = 0; i < count; i++) {
        NSDictionary *day = days[i];
        NSString *a = CSWTemperature(day[@"low"]), *b = CSWTemperature(day[@"high"]);
        if (!expanded) {
            CGFloat w = width/count, x = w*i;
            CSWText(day[@"day"],x,y+12,w*.56,11.5,UIFontWeightMedium,self.muted,NSTextAlignmentRight);
            CSWIcon(day[@"symbol"],x+w*.76,y+12,16,self.accent);
            CSWText([NSString stringWithFormat:@"%@ / %@",a,b],x,y+33,w,12,UIFontWeightMedium,self.ink,NSTextAlignmentCenter);
        } else {
            CGFloat cy = y + 40*i + 20, x = width*.54, track = width*.32;
            CSWText(day[@"day"],0,cy,width*.14,14,UIFontWeightMedium,self.ink,NSTextAlignmentLeft);
            CSWIcon(day[@"symbol"],width*.18,cy,21,self.accent);
            CSWText(day[@"condition"],width*.24,cy,width*.18,13,UIFontWeightRegular,self.muted,NSTextAlignmentLeft);
            CSWText(a,width*.42,cy,width*.10,14,UIFontWeightMedium,self.muted,NSTextAlignmentRight);
            CSWFill(CGRectMake(x,cy-2.5,track,5),2.5,self.rule);
            CGFloat start = high > low ? ([day[@"low"] doubleValue]-low)/(high-low) : .5;
            CGFloat end = high > low ? ([day[@"high"] doubleValue]-low)/(high-low) : .5;
            CSWFill(CGRectMake(x+start*(track-5),cy-2.5,5+(end-start)*(track-5),5),2.5,self.accent);
            CSWText(b,width*.88,cy,width*.12,14,UIFontWeightMedium,self.ink,NSTextAlignmentRight);
        }
    }
}

- (void)drawItemsIn:(CGRect)rect style:(NSInteger)style {
    NSArray *items = self.snapshot[@"items"];
    NSUInteger count = MIN(3,items.count);
    CGFloat y = rect.origin.y, h = rect.size.height, width = rect.size.width;
    if (!count) {
        CSWText(self.snapshot[@"empty"] ?: @"近期暂无事项",0,y+h/2,width,13,UIFontWeightRegular,self.muted,NSTextAlignmentCenter);
        return;
    }
    NSInteger colors[] = {0x348efb, 0xfc9d38, 0x12b782};
    NSUInteger shown = style == 2 ? 1 : count;
    CGFloat step = MIN(style == 0 ? 40 : 25, h/shown);
    for (NSUInteger i = 0; i < shown; i++) {
        NSDictionary *item = items[i];
        CGFloat cy = y + h/2 + (i+.5-shown*.5)*step;
        CGFloat stripe = style == 0 ? 28 : 15;
        CSWFill(CGRectMake(0,cy-stripe/2,3,stripe),1.5,CSCalendarColor([item[@"holiday"] boolValue] ? 0xff705b : colors[i]));
        if (style == 0) {
            CSWText(item[@"title"],10,cy-8,width-16,14,UIFontWeightSemibold,self.ink,NSTextAlignmentLeft);
            CSWText(item[@"time"],10,cy+9,width-16,11.5,UIFontWeightRegular,self.muted,NSTextAlignmentLeft);
        } else {
            NSString *suffix = style == 2 && count > 1 ? [NSString stringWithFormat:@"另 %ld 项",(long)count-1] : nil;
            CGFloat available = width - (suffix ? 61 : 0);
            CGFloat titleWidth = available*.51;
            CSWText(item[@"title"],10,cy,titleWidth-15,14,UIFontWeightSemibold,self.ink,NSTextAlignmentLeft);
            CSWText(item[@"short"] ?: item[@"time"],titleWidth,cy,available-titleWidth,12.5,UIFontWeightRegular,self.muted,NSTextAlignmentRight);
            if (suffix) CSWText(suffix,available,cy,61,12,UIFontWeightRegular,self.muted,NSTextAlignmentRight);
        }
    }
}

- (void)drawFooterAt:(CGFloat)y width:(CGFloat)width {
    NSDictionary *s = self.snapshot;
    NSString *notice = CSWNotice(s);
    BOOL warning = ![s[@"status"] length] && CSWEnabled(s,@"remind") && [s[@"alert"] length];
    NSString *icon = warning ? @"exclamationmark.triangle.fill" : [s[@"status"] length] ? @"info.circle.fill" :
        [notice containsString:@"雨"] ? @"umbrella.fill" : @"cloud.sun.fill";
    NSString *update = [s[@"updated"] length] ? [s[@"updated"] stringByAppendingString:@" 更新"] : @"详情";
    CGFloat tail = [s[@"updated"] length] ? 82 : 41;
    UIColor *tint = warning ? UIColor.systemOrangeColor : self.accent;
    CSWFill(CGRectMake(0,y,width,.5),0,self.rule);
    CSWIcon(icon,7.5,y+17,15,tint);
    CSWText(notice.length ? notice : @"天气与事项",21,y+17,width-tail-23,12.5,UIFontWeightMedium,
        warning ? tint : self.ink,NSTextAlignmentLeft);
    CSWText(update,width-tail,y+17,tail-14,11,UIFontWeightRegular,self.muted,NSTextAlignmentRight);
    CSWIcon(@"chevron.right",width-5,y+17,10,self.muted);
}

- (void)drawRect:(CGRect)rect {
    NSInteger style = self.section == CSWeatherHome ? [self.snapshot[@"style"] integerValue] : 2;
    CGFloat inset = self.bounds.size.width < 325 ? 10 : 14;
    CGFloat w = self.bounds.size.width-2*inset;
    if (w < 140) return;
    [self drawBackground:style];
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    CGContextTranslateCTM(context,inset,0);
    if (self.section == CSWeatherHours) {
        [self drawHoursAt:9 width:w plot:NO];
    } else if (self.section == CSWeatherDays) {
        [self drawDaysAt:5 width:w expanded:YES];
    } else {
        CGFloat head = style == 2 ? 60 : 65;
        [self drawWeatherAt:head/2 width:w];
        CSWFill(CGRectMake(0,head,w,.5),0,self.rule);
        if (style == 0) {
            CGFloat left = w*.42;
            [self drawItemsIn:CGRectMake(0,head,left,135) style:style];
            CSWFill(CGRectMake(left,head+10,.5,115),0,self.rule);
            CGContextSaveGState(context);
            CGContextTranslateCTM(context,left+5,0);
            CGFloat right = w-left-5;
            [self drawHoursAt:head+7 width:right plot:YES];
            CSWFill(CGRectMake(0,head+79,right,.5),0,self.rule);
            [self drawDaysAt:head+83 width:right expanded:NO];
            CGContextRestoreGState(context);
        } else if (style == 1) {
            [self drawHoursAt:head+6 width:w plot:NO];
            CSWFill(CGRectMake(0,head+76,w,.5),0,self.rule);
            [self drawItemsIn:CGRectMake(0,head+76,w,84) style:style];
        } else {
            [self drawItemsIn:CGRectMake(0,head,w,40) style:style];
        }
        [self drawFooterAt:self.bounds.size.height-34 width:w];
    }
    CGContextRestoreGState(context);
}
@end

// Unlike the single-line settings cell, notices and event names need to wrap.
// Keep its grouped background and the same 15 + 29 + 10 pt icon column.
@interface CSWeatherTextCell : UITableViewCell
@property(nonatomic, strong) UIImageView *symbolView;
@property(nonatomic, strong) UILabel *nameLabel, *timeLabel;
- (void)displayItem:(CSSettingItem *)item muted:(BOOL)muted;
@end

@implementation CSWeatherTextCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self=[super initWithStyle:style reuseIdentifier:identifier])) {
        self.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;
        self.selectionStyle=UITableViewCellSelectionStyleNone;
        self.separatorInset=UIEdgeInsetsMake(0,54,0,0);
        self.isAccessibilityElement=YES;
        _symbolView=[UIImageView new];
        _symbolView.contentMode=UIViewContentModeCenter;
        _nameLabel=[UILabel new];
        _timeLabel=[UILabel new];
        _timeLabel.textColor=UIColor.secondaryLabelColor;
        _timeLabel.textAlignment=NSTextAlignmentRight;
        for (UILabel *label in @[_nameLabel,_timeLabel]) {
            label.numberOfLines=0;
            label.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
            label.adjustsFontForContentSizeCategory=YES;
            [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
        }
        [_timeLabel setContentHuggingPriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisHorizontal];
        [_nameLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        UIStackView *labels=[[UIStackView alloc] initWithArrangedSubviews:@[_nameLabel,_timeLabel]];
        labels.alignment=UIStackViewAlignmentCenter;
        labels.spacing=8;
        UIView *content=self.contentView;
        for (UIView *view in @[_symbolView,labels]) {
            view.translatesAutoresizingMaskIntoConstraints=NO;
            [content addSubview:view];
        }
        [NSLayoutConstraint activateConstraints:@[
            [_symbolView.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:15],
            [_symbolView.centerYAnchor constraintEqualToAnchor:content.centerYAnchor],
            [_symbolView.widthAnchor constraintEqualToConstant:29],
            [_symbolView.heightAnchor constraintEqualToConstant:29],
            [labels.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:54],
            [labels.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-15],
            [labels.centerYAnchor constraintEqualToAnchor:content.centerYAnchor],
            [labels.topAnchor constraintGreaterThanOrEqualToAnchor:content.topAnchor constant:10],
            [_timeLabel.widthAnchor constraintLessThanOrEqualToAnchor:labels.widthAnchor multiplier:0.66],
            [content.heightAnchor constraintGreaterThanOrEqualToConstant:46]
        ]];
    }
    return self;
}

- (void)displayItem:(CSSettingItem *)item muted:(BOOL)muted {
    self.symbolView.image=[UIImage systemImageNamed:item.iconName];
    self.symbolView.tintColor=item.iconColor;
    self.nameLabel.text=item.title;
    self.nameLabel.textColor=muted ? UIColor.secondaryLabelColor : UIColor.labelColor;
    self.timeLabel.text=item.detail;
    self.timeLabel.hidden=!item.detail.length;
    self.accessibilityLabel=item.title;
    self.accessibilityValue=item.detail;
}
@end

@implementation CSWeatherDetails {
    NSArray<NSNumber *> *_sections;
    NSArray<CSSettingItem *> *_overview;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"天气与事项";
    if (self.standalone)
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
            target:self action:@selector(closeStandalone)];
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorInset = UIEdgeInsetsMake(0,54,0,0);
    [CSSettingTableViewCell registerToTableView:self.tableView];
    [self.tableView registerClass:CSWeatherTextCell.class forCellReuseIdentifier:@"weatherText"];
    self.tableView.allowsSelection = NO;
    self.tableView.estimatedRowHeight = 46;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(accountChanged:) name:@"CSBackupAccountChanged" object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(dayChanged:) name:UIApplicationSignificantTimeChangeNotification object:nil];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.invalidated) { [self accountChanged:nil]; return; }
    [self.sourceCard detailsVisibilityChanged];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [self.sourceCard detailsVisibilityChanged];
}

- (void)closeStandalone {
    if (self.standalone) [self.navigationController dismissViewControllerAnimated:YES completion:nil];
}

- (void)dayChanged:(NSNotification *)notification {
    self.snapshot = self.snapshot;
}

- (void)accountChanged:(NSNotification *)notification {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self accountChanged:nil]; });
        return;
    }
    self.invalidated = YES;
    self.viewIfLoaded.hidden = YES;
    _snapshot=nil;
    _overview=nil;
    _sections=nil;
    [self.tableView reloadData];
    UINavigationController *nav=self.navigationController;
    if (self.standalone) {
        if (nav.presentingViewController.presentedViewController==nav) [nav dismissViewControllerAnimated:NO completion:nil];
    } else if (nav.topViewController==self && !self.isMovingFromParentViewController) {
        [nav popViewControllerAnimated:NO];
    }
}

- (void)setSnapshot:(NSDictionary *)snapshot {
    if (self.invalidated) return;
    _snapshot = snapshot.copy;
    NSDate *now=NSDate.date;
    NSString *temperature=CSWTemperature(snapshot[@"temp"]);
    NSString *weather=[snapshot[@"condition"] length] ?
        [NSString stringWithFormat:@"%@  %@",snapshot[@"condition"],temperature] : temperature;
    NSMutableArray *rows=[NSMutableArray arrayWithObjects:
        [CSSettingItem itemWithTitle:CSWDate(now,NO) iconName:@"calendar" iconColor:UIColor.systemRedColor
            detail:CSCalendarImageLunarTitle(now,NSTimeZone.localTimeZone)],
        [CSSettingItem itemWithTitle:snapshot[@"place"] ?: @"当前位置" iconName:snapshot[@"symbol"] ?: @"location.fill"
            iconColor:UIColor.systemBlueColor detail:weather],nil];
    if (snapshot[@"low"] && snapshot[@"high"]) {
        NSString *range=[NSString stringWithFormat:@"%@ – %@",CSWTemperature(snapshot[@"low"]),CSWTemperature(snapshot[@"high"])];
        [rows addObject:[CSSettingItem itemWithTitle:@"今日气温" iconName:@"thermometer" iconColor:UIColor.systemOrangeColor detail:range]];
    }
    if (CSWEnabled(snapshot,@"showAir") && [snapshot[@"air"] length]) {
        [rows addObject:[CSSettingItem itemWithTitle:@"空气质量" iconName:@"wind" iconColor:UIColor.systemTealColor detail:snapshot[@"air"]]];
    }
    _overview=rows.copy;
    NSMutableArray *sections = [NSMutableArray arrayWithObject:@(CSWeatherOverview)];
    if ([snapshot[@"hours"] count]) [sections addObject:@(CSWeatherHours)];
    if ([snapshot[@"days"] count]) [sections addObject:@(CSWeatherDays)];
    [sections addObject:@(CSWeatherItems)];
    _sections = sections.copy;
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch ([_sections[section] integerValue]) {
        case CSWeatherOverview: return _overview.count + (CSWNotice(self.snapshot).length > 0);
        case CSWeatherItems: return MAX(1, [self.snapshot[@"items"] count]);
        default: return 1;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch ([_sections[section] integerValue]) {
        case CSWeatherHours: return @"分时预报";
        case CSWeatherDays: return @"未来三天";
        case CSWeatherItems: return @"近期事项";
        default: return @"今日天气";
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    CSWeatherSection kind=[_sections[section] integerValue];
    if (kind==CSWeatherItems) return self.snapshot[@"source"];
    if (kind!=CSWeatherOverview) return nil;
    NSMutableArray *parts=[NSMutableArray arrayWithObject:CSWDate(NSDate.date,YES)];
    if ([self.snapshot[@"updated"] length]) [parts addObject:[self.snapshot[@"updated"] stringByAppendingString:@" 更新"]];
    NSString *provider=CSWAttribution(self.snapshot);
    if (provider.length) [parts addObject:provider];
    return [parts componentsJoinedByString:@" · "];
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)path {
    switch ([_sections[path.section] integerValue]) {
        case CSWeatherOverview: return path.row < (NSInteger)_overview.count ? 46 : UITableViewAutomaticDimension;
        case CSWeatherHours: return 82;
        case CSWeatherDays: return 10 + MIN(3,[self.snapshot[@"days"] count])*40;
        default: return UITableViewAutomaticDimension;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    CSWeatherSection section = [_sections[path.section] integerValue];
    if (section==CSWeatherOverview && path.row < (NSInteger)_overview.count) {
        CSSettingTableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:CSSettingTableViewCell.reuseIdentifier forIndexPath:path];
        [cell configureWithItem:_overview[path.row]];
        cell.selectionStyle=UITableViewCellSelectionStyleNone;
        return cell;
    }
    if (section==CSWeatherOverview || section==CSWeatherItems) {
        CSWeatherTextCell *cell=[tableView dequeueReusableCellWithIdentifier:@"weatherText" forIndexPath:path];
        BOOL empty=section==CSWeatherItems && ![self.snapshot[@"items"] count];
        CSSettingItem *row;
        if (section==CSWeatherOverview) {
            BOOL alert=[self.snapshot[@"alert"] length] && ![self.snapshot[@"status"] length];
            row=[CSSettingItem itemWithTitle:CSWNotice(self.snapshot)
                iconName:alert ? @"exclamationmark.triangle.fill" : @"info.circle.fill"
                iconColor:alert ? UIColor.systemOrangeColor : UIColor.systemBlueColor detail:nil];
        } else if (empty) {
            row=[CSSettingItem itemWithTitle:self.snapshot[@"empty"] ?: @"近期暂无事项"
                iconName:@"list.bullet.rectangle" iconColor:UIColor.secondaryLabelColor detail:nil];
        } else {
            NSDictionary *item=self.snapshot[@"items"][path.row];
            BOOL holiday=[item[@"holiday"] boolValue];
            BOOL system=[self.snapshot[@"source"] isEqual:@"系统日历"];
            row=[CSSettingItem itemWithTitle:item[@"title"]
                iconName:holiday ? @"calendar" : system ? @"calendar.badge.clock" : @"list.bullet.rectangle"
                iconColor:holiday ? UIColor.systemRedColor : system ? UIColor.systemBlueColor : UIColor.systemOrangeColor
                detail:item[@"time"]];
        }
        [cell displayItem:row muted:empty];
        return cell;
    }
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"forecast"];
    if (!cell) {
        cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"forecast"];
        cell.selectionStyle=UITableViewCellSelectionStyleNone;
        cell.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;
        cell.isAccessibilityElement=NO;
        CSWeatherCardView *panel=[[CSWeatherCardView alloc] initWithFrame:cell.contentView.bounds];
        panel.autoresizingMask=UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        panel.tag=7601;
        [cell.contentView addSubview:panel];
    }
    CSWeatherCardView *panel=(CSWeatherCardView *)[cell.contentView viewWithTag:7601];
    panel.section=section;
    [panel applySnapshot:self.snapshot];
    [panel setNeedsDisplay];
    return cell;
}
@end
