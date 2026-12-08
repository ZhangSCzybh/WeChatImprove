#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString *const CSMessageStatisticsEnabledKey;
FOUNDATION_EXPORT NSNotificationName const CSMessageStatisticsSettingsDidChangeNotification;

FOUNDATION_EXPORT BOOL CSMessageStatisticsIsEnabled(void);
FOUNDATION_EXPORT void CSMessageStatisticsSetEnabled(BOOL enabled);
FOUNDATION_EXPORT BOOL CSMessageStatisticsPrefersRemark(NSString *accountID);
FOUNDATION_EXPORT void CSMessageStatisticsSetPrefersRemark(NSString *accountID, BOOL prefersRemark);

FOUNDATION_EXPORT NSNotificationName const CSMessageStatisticsAISettingsDidChangeNotification;
FOUNDATION_EXPORT NSUInteger const CSMessageStatisticsAIPromptLengthLimit;
FOUNDATION_EXPORT BOOL CSMessageStatisticsAIIsEnabled(NSString *accountID);
FOUNDATION_EXPORT void CSMessageStatisticsAISetEnabled(NSString *accountID, BOOL enabled);
FOUNDATION_EXPORT NSString *CSMessageStatisticsAIDefaultPrompt(void);
FOUNDATION_EXPORT NSString *CSMessageStatisticsAIPrompt(NSString *accountID);
FOUNDATION_EXPORT BOOL CSMessageStatisticsAISetPrompt(NSString *accountID, NSString *prompt);
FOUNDATION_EXPORT NSString * _Nullable CSMessageStatisticsAIConnectionIdentifier(NSString *accountID);
FOUNDATION_EXPORT void CSMessageStatisticsAISetConnectionIdentifier(NSString *accountID, NSString * _Nullable identifier);

FOUNDATION_EXPORT NSNotificationName const CSMessageStatisticsIncomingSettingsDidChangeNotification;
FOUNDATION_EXPORT NSDictionary<NSString *, NSDictionary *> *CSMessageStatisticsIncomingRules(NSString *accountID);
FOUNDATION_EXPORT BOOL CSMessageStatisticsIncomingSetRule(NSString *accountID, NSString *conversationID,
    BOOL statistics, BOOL analyze, NSArray<NSString *> *aiMembers);
FOUNDATION_EXPORT BOOL CSMessageStatisticsIncomingAllows(NSString *accountID, NSString *conversationID, NSString *senderID, BOOL analyze);
NS_ASSUME_NONNULL_END
