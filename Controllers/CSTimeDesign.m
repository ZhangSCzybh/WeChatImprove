#import "CSTimeDesign.h"
#import "CSMomentsNativeMedia.h"


// Keep original artwork with the standalone dylib, independent of the host bundle.
// Only decode the illustrations used on screen. Do not cache user content here.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wc23-extensions"
static const unsigned char Artcat[] = {
#embed "TimeArt/cat.png"
};
static const unsigned char Artcoast[] = {
#embed "TimeArt/coast.png"
};
static const unsigned char Artenvelope[] = {
#embed "TimeArt/envelope.png"
};
static const unsigned char Artfield[] = {
#embed "TimeArt/field.png"
};
static const unsigned char Arthills[] = {
#embed "TimeArt/hills.png"
};
static const unsigned char Artnight[] = {
#embed "TimeArt/night.png"
};
static const unsigned char Artstamp0[] = {
#embed "TimeArt/stamp0.png"
};
static const unsigned char Artstamp1[] = {
#embed "TimeArt/stamp1.png"
};
static const unsigned char Artstamp2[] = {
#embed "TimeArt/stamp2.png"
};
static const unsigned char Arttrain[] = {
#embed "TimeArt/train.png"
};
static const unsigned char Artsummer[] = {
#embed "TimeArt/summer.png"
};
static const unsigned char Artautumn[] = {
#embed "TimeArt/autumn.png"
};
#pragma clang diagnostic pop

UIImage *CTArt(NSString *name) {
    if (!name.length) return nil;
    static NSCache<NSString *,UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once,^{ cache=[NSCache new]; cache.totalCostLimit=6*1024*1024; });
    UIImage *result=[cache objectForKey:name];
    if (result) return result;
    const unsigned char *bytes=NULL;
    size_t length=0;
    if ([name isEqual:@"cat"]) { bytes=Artcat; length=sizeof(Artcat); }
    if ([name isEqual:@"coast"]) { bytes=Artcoast; length=sizeof(Artcoast); }
    if ([name isEqual:@"envelope"]) { bytes=Artenvelope; length=sizeof(Artenvelope); }
    if ([name isEqual:@"field"]) { bytes=Artfield; length=sizeof(Artfield); }
    if ([name isEqual:@"hills"]) { bytes=Arthills; length=sizeof(Arthills); }
    if ([name isEqual:@"night"]) { bytes=Artnight; length=sizeof(Artnight); }
    if ([name isEqual:@"stamp0"]) { bytes=Artstamp0; length=sizeof(Artstamp0); }
    if ([name isEqual:@"stamp1"]) { bytes=Artstamp1; length=sizeof(Artstamp1); }
    if ([name isEqual:@"stamp2"]) { bytes=Artstamp2; length=sizeof(Artstamp2); }
    if ([name isEqual:@"train"]) { bytes=Arttrain; length=sizeof(Arttrain); }
    if ([name isEqual:@"summer"]) { bytes=Artsummer; length=sizeof(Artsummer); }
    if ([name isEqual:@"autumn"]) { bytes=Artautumn; length=sizeof(Artautumn); }
    if (!bytes) return nil;
    NSData *data=[NSData dataWithBytesNoCopy:(void *)bytes length:length freeWhenDone:NO];
    result=[UIImage imageWithData:data scale:2];
    if (result) [cache setObject:result forKey:name cost:CGImageGetBytesPerRow(result.CGImage)*CGImageGetHeight(result.CGImage)];
    return result;
}

UIColor *CTColor(NSInteger lightHex,NSInteger darkHex) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits){
        NSInteger hex=traits.userInterfaceStyle==UIUserInterfaceStyleDark ? darkHex : lightHex;
        return [UIColor colorWithRed:((hex>>16)&255)/255.0 green:((hex>>8)&255)/255.0 blue:(hex&255)/255.0 alpha:1];
    }];
}
UIColor *CTInk(void) { return CTColor(0x1d3533,0xf2f4ef); }
UIColor *CTMuted(void) { return CTColor(0x60756f,0xabc0b9); }
UIColor *CTAccent(void) { return CTColor(0x147660,0x7cd9bf); }
UIColor *CTPaper(void) { return CTColor(0xf5f6f1,0x141b19); }
UIColor *CTSurface(void) { return CTColor(0xffffff,0x222c29); }
UIFont *CTSerif(CGFloat size) {
    UIFont *font=[UIFont fontWithName:@"SongtiSC-Bold" size:size] ?: [UIFont systemFontOfSize:size weight:UIFontWeightSemibold];
    return [UIFontMetrics.defaultMetrics scaledFontForFont:font maximumPointSize:size*1.38];
}
UILabel *CTLabel(NSString *text,CGFloat size,UIFontWeight weight,UIColor *color) {
    UILabel *label=[UILabel new];
    label.numberOfLines=0;
    label.font=[UIFontMetrics.defaultMetrics scaledFontForFont:[UIFont systemFontOfSize:size weight:weight] maximumPointSize:size*1.4];
    label.adjustsFontForContentSizeCategory=YES;
    label.text=text; label.textColor=color;
    [label setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    return label;
}
UIStackView *CTStack(NSArray<UIView *> *views,CGFloat gap,BOOL horizontal) {
    UIStackView *stack=[[UIStackView alloc] initWithArrangedSubviews:views];
    stack.axis=horizontal ? UILayoutConstraintAxisHorizontal : UILayoutConstraintAxisVertical;
    stack.spacing=gap;
    return stack;
}
UIView *CTCard(UIView *content,UIColor *bg,CGFloat inset,CGFloat radius) {
    UIView *card=[UIView new];
    card.backgroundColor=bg; card.layer.cornerRadius=radius; card.layer.cornerCurve=kCACornerCurveContinuous;
    card.clipsToBounds=YES;
    content.translatesAutoresizingMaskIntoConstraints=NO;
    [card addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [content.topAnchor constraintEqualToAnchor:card.topAnchor constant:inset],
        [content.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-inset],
        [content.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:inset],
        [content.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-inset]]];
    return card;
}
UIButton *CTButton(NSString *title,NSString *symbol,BOOL primary,dispatch_block_t action) {
    UIButtonConfiguration *c=UIButtonConfiguration.filledButtonConfiguration;
    c.baseBackgroundColor=primary?CTColor(0x147660,0x247765):CTColor(0xe1efe7,0x293e36);
    c.baseForegroundColor=primary?UIColor.whiteColor:CTAccent();
    c.cornerStyle=UIButtonConfigurationCornerStyleCapsule;
    c.imagePadding=6; c.contentInsets=NSDirectionalEdgeInsetsMake(10,10,10,10);
    if (symbol.length) c.image=[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15]];
    c.attributedTitle=[[NSAttributedString alloc] initWithString:title?:@"" attributes:@{NSFontAttributeName:[UIFont systemFontOfSize:15 weight:UIFontWeightMedium]}];
    UIButton *button=[UIButton buttonWithConfiguration:c primaryAction:nil];
    if (action) [button addAction:[UIAction actionWithHandler:^(__unused UIAction *a){ action(); }] forControlEvents:UIControlEventTouchUpInside];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;
    return button;
}

@interface CSTimeDesignTap : UITapGestureRecognizer
@property(nonatomic,copy) dispatch_block_t tap;
@end
@implementation CSTimeDesignTap
- (void)invoke { if (self.tap) self.tap(); }
@end
void CTTap(UIView *target,dispatch_block_t action) {
    if (!action) return;
    target.userInteractionEnabled=YES;
    CSTimeDesignTap *tap=[CSTimeDesignTap new];
    tap.tap=action;
    [tap addTarget:tap action:@selector(invoke)];
    [target addGestureRecognizer:tap];
    target.accessibilityTraits|=UIAccessibilityTraitButton;
}
UIView *CTUserAvatar(NSString *userID,NSString *name,CGFloat size) {
    UIView *avatar=userID.length ? CSMomentsCreateAvatarView(userID,CGSizeMake(size,size)) : nil;
    if (!avatar) {
        NSString *letter=name.length ? [name substringWithRange:[name rangeOfComposedCharacterSequenceAtIndex:0]] : @"·";
        UILabel *label=CTLabel(letter,size*.44,UIFontWeightSemibold,CTAccent());
        label.backgroundColor=CTColor(0xd4e7dc,0x27493e);
        label.textAlignment=NSTextAlignmentCenter;
        avatar=label;
    }
    avatar.layer.cornerRadius=size*.5;
    avatar.clipsToBounds=YES;
    [avatar.widthAnchor constraintEqualToConstant:size].active=YES;
    [avatar.heightAnchor constraintEqualToConstant:size].active=YES;
    return avatar;
}
UIView *CTAvatar(NSString *name,CGFloat size) { return CTUserAvatar(nil,name,size); }
UIView *CTTabs(NSArray<NSString *> *titles, NSInteger selected, void(^action)(NSInteger)) {
    UIStackView *bar=CTStack(@[],0,YES);
    bar.distribution=UIStackViewDistributionFillEqually;
    [titles enumerateObjectsUsingBlock:^(NSString *title,NSUInteger i,BOOL *stop){
        BOOL active=i==selected;
        UIButton *item=[UIButton buttonWithType:UIButtonTypeSystem];
        [item setTitle:title forState:UIControlStateNormal];
        [item setTitleColor:active?CTAccent():CTMuted() forState:UIControlStateNormal];
        item.titleLabel.font=[UIFont systemFontOfSize:titles.count>4?14:15 weight:active?UIFontWeightSemibold:UIFontWeightRegular];
        item.titleLabel.adjustsFontSizeToFitWidth=YES; item.titleLabel.minimumScaleFactor=.76;
        [item.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;
        if (active) {
            item.accessibilityTraits|=UIAccessibilityTraitSelected;
            UIView *mark=[UIView new]; mark.translatesAutoresizingMaskIntoConstraints=NO;
            mark.backgroundColor=CTAccent(); mark.layer.cornerRadius=1.5;
            [item addSubview:mark];
            [NSLayoutConstraint activateConstraints:@[[mark.widthAnchor constraintEqualToConstant:22],
                [mark.heightAnchor constraintEqualToConstant:3],[mark.centerXAnchor constraintEqualToAnchor:item.centerXAnchor],
                [mark.bottomAnchor constraintEqualToAnchor:item.bottomAnchor]]];
        }
        [item addAction:[UIAction actionWithHandler:^(__unused UIAction *sender){if (action && !active) action(i);}]
            forControlEvents:UIControlEventTouchUpInside];
        [bar addArrangedSubview:item];
    }];
    return bar;
}
