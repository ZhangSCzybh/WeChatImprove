#pragma once

#import <Foundation/Foundation.h>

static inline BOOL CSWeChatHostVersionIsAtLeast(id _Nullable value, NSString *_Nonnull minimumVersion) {
    if (![value isKindOfClass:NSString.class]) return NO;

    NSString *version = value;
    NSArray<NSString *> *components = [version componentsSeparatedByString:@"."];
    if (components.count < 3) return NO;

    NSCharacterSet *nonDigits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet;
    for (NSString *component in components) {
        if (!component.length || [component rangeOfCharacterFromSet:nonDigits].location != NSNotFound) return NO;
    }

    return [version compare:minimumVersion options:NSNumericSearch] != NSOrderedAscending;
}

static inline BOOL CSWeChatHostVersionIsSupported(id _Nullable value) {
    return CSWeChatHostVersionIsAtLeast(value, @"8.0.78");
}

static inline BOOL CSWeChatHostSupportsModernChat(void) {
    return CSWeChatHostVersionIsSupported(NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"]);
}
