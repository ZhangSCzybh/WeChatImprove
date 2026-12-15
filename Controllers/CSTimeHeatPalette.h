#import <UIKit/UIKit.h>
#import "CSTimeBook.h"

static NSNotificationName const CSTimeHeatColorChanged=@"CSTimeHeatColorChanged";

NS_INLINE NSString *CSTimeHeatSelection(NSDictionary *config) {
    NSString *key=CSTimeBookKey(config[@"account"]), *chat=config[@"conversation"];
    if (!key || !chat.length) return @"teal";
    id record=[NSUserDefaults.standardUserDefaults dictionaryForKey:key][chat];
    NSString *color=[record isKindOfClass:NSDictionary.class] ? record[@"heatColor"] : nil;
    return color && [CSTimeHeatKeys() containsObject:color] ? color : @"teal";
}
NS_INLINE UIColor *CSTimeHeatColor(NSString *key) {
    static NSDictionary *colors;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        colors=@{@"teal":UIColor.systemTealColor,@"mint":UIColor.systemMintColor,
            @"green":UIColor.systemGreenColor,@"cyan":UIColor.systemCyanColor,
            @"blue":UIColor.systemBlueColor,@"indigo":UIColor.systemIndigoColor,
            @"purple":UIColor.systemPurpleColor,@"pink":UIColor.systemPinkColor,
            @"red":UIColor.systemRedColor,@"orange":UIColor.systemOrangeColor,
            @"yellow":UIColor.systemYellowColor,@"brown":UIColor.systemBrownColor};
    });
    return colors[key ?: @"teal"] ?: UIColor.systemTealColor;
}
NS_INLINE NSString *CSTimeHeatName(NSString *key) {
    return @{@"teal":@"青色",@"mint":@"薄荷绿",@"green":@"草绿",@"cyan":@"天蓝",
        @"blue":@"海蓝",@"indigo":@"靛蓝",@"purple":@"紫色",@"pink":@"玫粉",
        @"red":@"朱红",@"orange":@"橙色",@"yellow":@"金黄",@"brown":@"棕色"}[key];
}
