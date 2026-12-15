#import <Foundation/Foundation.h>

// Lifetimes of in-memory results. Account, privacy, day and explicit reset
// boundaries take precedence over every window below.
static const NSTimeInterval CSTimeSummaryTTL = 15 * 60;
static const NSTimeInterval CSTimeHistoryTTL = 30 * 60;
static const NSTimeInterval CSTimeRetryTTL = 2 * 60;
static const NSTimeInterval CSTimeStaleTTL = 60 * 60;

NS_INLINE BOOL CSTimeFresh(NSDate *date, NSTimeInterval ttl) {
    if (!date) return NO;
    NSTimeInterval elapsed = -date.timeIntervalSinceNow;
    return elapsed >= 0 && elapsed < ttl;
}

// Reattaching a card must not grant another full lifetime to cached data.
NS_INLINE NSDate *CSTimeSummaryDeadline(NSDictionary *result) {
    NSDate *retry=result[@"retryAt"];
    if (retry) return retry;
    if (!result || [result[@"unavailable"] boolValue])
        return [NSDate dateWithTimeIntervalSinceNow:CSTimeRetryTTL];
    return [(result[@"asOf"] ?: NSDate.date) dateByAddingTimeInterval:CSTimeSummaryTTL];
}
