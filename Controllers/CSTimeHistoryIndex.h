#import "CSMessageStatisticsPolicy.h"
@class CSTimeMachineSession;
@class CSTimeBlindSamples, CSTimeConversationReport;

typedef NS_ENUM(NSUInteger, CSTimeHistoryKind) {
    CSTimeHistoryCounts,
    CSTimeHistoryFirst,
    CSTimeHistoryPhrases,
    CSTimeHistoryQuotes,
    CSTimeHistoryDay,
    CSTimeHistoryMatch,
    CSTimeHistoryReport,
    CSTimeHistoryBlind
};

NS_INLINE NSArray<NSArray<NSString *> *> *CSTimeFirstCategories(void) {
    static NSArray *groups;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        groups=@[@[@"日常陪伴",@"早安",@"晚安",@"吃饭了吗"],
                 @[@"情感表达",@"想你",@"喜欢你",@"爱你"],
                 @[@"见面约定",@"明天见",@"我到了",@"出发了",@"见面"],
                 @[@"特殊事件",@"生日快乐",@"新年快乐"]];
    });
    return groups;
}

// Confined to a worker queue until complete. Does not retain wrappers, pictures,
// native services or a copy of the full chat. Only explicitly opened text modes
// collect short excerpts, kept for the current presentation.
@interface CSTimeHistoryIndex : NSObject
@property(nonatomic, readonly) NSCalendar *calendar;
@property(nonatomic, readonly) NSDate *start, *end, *firstDate, *lastDate, *peakDay;
@property(nonatomic, readonly) CSTimeHistoryKind kind;
@property(nonatomic, readonly) NSUInteger total, sent, peakHour, longest, matches;
@property(nonatomic, readonly) NSDictionary<NSDate *, NSNumber *> *days, *ownDays, *lateDays;
@property(nonatomic, readonly) NSDictionary<NSNumber *, NSNumber *> *categories;
@property(nonatomic, readonly) NSDictionary<NSString *, NSNumber *> *speakers, *openers, *words;
@property(nonatomic, readonly) NSArray<NSDictionary *> *messages;
@property(nonatomic, readonly) NSDictionary<NSString *, NSDictionary *> *firsts;
@property(nonatomic, readonly) NSString *keyword;
@property(nonatomic, readonly) CSTimeBlindSamples *blind;
@property(nonatomic, readonly) CSTimeConversationReport *report;
@property(nonatomic) NSUInteger unresolved;
@property(nonatomic) BOOL limited;

- (instancetype)initWithCalendar:(NSCalendar *)calendar account:(NSString *)account start:(NSDate *)start
                              end:(NSDate *)end kind:(CSTimeHistoryKind)kind keyword:(NSString *)keyword;
- (void)addRecord:(CSMessageStatisticsRecord *)record body:(NSString *)body;
- (void)finish;
- (NSArray<NSNumber *> *)countsEnding:(NSDate *)day length:(NSUInteger)length;
- (NSArray<NSString *> *)ranked:(NSDictionary<NSString *, NSNumber *> *)counts limit:(NSUInteger)limit;
@end

// End is exclusive. A nil end denotes now. Progress and completion run on main.
FOUNDATION_EXPORT void CSTimeHistoryRead(CSTimeMachineSession *session, NSDate *start, NSDate *end,
    CSTimeHistoryKind kind, NSString *keyword, void (^progress)(NSUInteger count),
    void (^completion)(CSTimeHistoryIndex *index, NSString *error));
/// Explicit user retry can bypass the cooldown of an unsuccessful scan.
FOUNDATION_EXPORT void CSTimeHistoryRetry(CSTimeMachineSession *session, NSDate *start, NSDate *end,
    CSTimeHistoryKind kind, NSString *keyword, void (^progress)(NSUInteger count),
    void (^completion)(CSTimeHistoryIndex *index, NSString *error));
