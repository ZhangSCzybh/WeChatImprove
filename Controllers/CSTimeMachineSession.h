#import "CSTimeMachineTimeline.h"
#import "CSTimeMachineConfig.h"

/// Main-thread only. A session is pinned to one account, one policy revision, one conversation and one local day.
@interface CSTimeMachineSession : NSObject
@property(nonatomic, readonly) NSDictionary *config;
@property(nonatomic, readonly) CSTimeMachineTimeline *timeline;
@property(nonatomic, readonly) BOOL current;
@property(nonatomic, readonly) NSString *displayName;
@property(nonatomic) BOOL cancelled;
- (instancetype)initWithConfig:(NSDictionary *)config;
/// Cancel native work and discard text. Completed statistics can survive a brief app switch.
+ (void)pauseForBackground;
+ (void)invalidateCache;
/// A short-lived copy for the first frame while statistics are refreshed.
- (NSDictionary *)recentSummary;
- (void)readPreview:(void (^)(NSString *body))completion;
/// asOf is the original statistics snapshot time. A failed refresh can return
/// that snapshot with unavailable and retryAt, without extending its lifetime.
- (void)readSummary:(void (^)(NSDictionary *summary))completion;
- (void)readMemories:(void (^)(NSArray<NSDictionary *> *items))completion;
@end
