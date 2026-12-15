#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <math.h>

/// A calendar day is a civil date, independent of the device's locale or time zone.
NS_INLINE BOOL CSCalendarMemoValidDay(NSString *key) {
    if (![key isKindOfClass:NSString.class] || key.length != 10) return NO;
    NSInteger parts[3] = {0,0,0};
    for (NSUInteger i=0, part=0; i<10; ++i) {
        unichar c=[key characterAtIndex:i];
        if (i==4 || i==7) {
            if (c!='-') return NO;
            ++part;
        } else {
            if (c<'0' || c>'9') return NO;
            parts[part]=parts[part]*10+c-'0';
        }
    }
    NSInteger y=parts[0], m=parts[1], d=parts[2];
    if (y<1 || m<1 || m>12 || d<1) return NO;
    static const NSInteger days[]={31,28,31,30,31,30,31,31,30,31,30,31};
    BOOL leap=m==2 && y%4==0 && (y%100!=0 || y%400==0);
    return d<=days[m-1]+leap;
}

NS_INLINE BOOL CSCalendarMemoValidTime(NSNumber *time) {
    return [time isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)time)!=CFBooleanGetTypeID() &&
        isfinite(time.doubleValue) && time.doubleValue>=0 && time.doubleValue<253402300800.0;
}

NS_INLINE BOOL CSCalendarMemoValidClock(NSString *clock) {
    if (![clock isKindOfClass:NSString.class] || clock.length!=5 || [clock characterAtIndex:2]!=':') return NO;
    for (NSUInteger i=0; i<5; ++i) {
        unichar c=[clock characterAtIndex:i];
        if (i!=2 && (c<'0' || c>'9')) return NO;
    }
    return [clock substringToIndex:2].integerValue<24 && [clock substringFromIndex:3].integerValue<60;
}

NS_INLINE BOOL CSCalendarMemoValidSourceText(NSString *value) {
    return [value isKindOfClass:NSString.class] && value.length && value.length<=256 &&
        [value rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound;
}

/// Shared by local reads and backup validation, including the embedded owner.
NS_INLINE BOOL CSCalendarMemoValidState(NSDictionary *state, NSString *owner) {
    if (![state isKindOfClass:NSDictionary.class] || state.count!=2 || ![state[@"account"] isEqual:owner]) return NO;
    NSDictionary *items=state[@"items"];
    if (![items isKindOfClass:NSDictionary.class] || items.count>4096) return NO;
    NSUInteger bytes=0;
    for (NSString *identifier in items) {
        if (![identifier isKindOfClass:NSString.class] || identifier.length!=36 || ![[NSUUID alloc] initWithUUIDString:identifier]) return NO;
        NSDictionary *item=items[identifier];
        if (![item isKindOfClass:NSDictionary.class] || ![item[@"id"] isEqual:identifier] || !CSCalendarMemoValidDay(item[@"date"])) return NO;
        NSString *content=item[@"content"];
        if (![content isKindOfClass:NSString.class] || content.length>4096 ||
            ![content stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length) return NO;
        bytes+=[content lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        if (bytes>2*1024*1024) return NO;
        NSNumber *done=item[@"completed"];
        if (![done isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)done)!=CFBooleanGetTypeID() ||
            !CSCalendarMemoValidTime(item[@"createdAt"]) || !CSCalendarMemoValidTime(item[@"updatedAt"])) return NO;
        NSUInteger expected=done.boolValue ? 7 : 6;
        if (done.boolValue && !CSCalendarMemoValidTime(item[@"completedAt"])) return NO;
        if (item[@"time"]) {
            if (!CSCalendarMemoValidClock(item[@"time"])) return NO;
            ++expected;
        }
        if (item[@"sourceID"]) {
            if (!CSCalendarMemoValidSourceText(item[@"sourceID"]) || !CSCalendarMemoValidSourceText(item[@"sourceName"]) ||
                !CSCalendarMemoValidSourceText(item[@"sourceSession"]) || !CSCalendarMemoValidTime(item[@"sourceTimestamp"])) return NO;
            expected+=4;
        }
        if (item.count!=expected) return NO;
    }
    return YES;
}

static NSString *const CSCalendarMemoPrefix=@"com.wechat.enhance.calendar_memos.";
NS_INLINE NSString *CSCalendarMemoOwnerKey(NSString *owner) {
    if (![owner isKindOfClass:NSString.class] || !owner.length || owner.length>128) return nil;
    NSCharacterSet *allowed=[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-@"];
    if ([owner rangeOfCharacterFromSet:allowed.invertedSet].location!=NSNotFound) return nil;
    return [CSCalendarMemoPrefix stringByAppendingString:owner];
}
