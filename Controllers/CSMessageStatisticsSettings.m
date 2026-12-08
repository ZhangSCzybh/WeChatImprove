#import "CSMessageStatisticsSettings.h"

NSString *const CSMessageStatisticsEnabledKey = @"com.wechat.enhance.message_statistics.enabled";
NSNotificationName const CSMessageStatisticsSettingsDidChangeNotification = @"CSMessageStatisticsSettingsDidChange";
NSNotificationName const CSMessageStatisticsAISettingsDidChangeNotification = @"CSMessageStatisticsAISettingsDidChange";
NSNotificationName const CSMessageStatisticsIncomingSettingsDidChangeNotification = @"CSMessageStatisticsIncomingSettingsDidChange";
NSUInteger const CSMessageStatisticsAIPromptLengthLimit = 4000;

BOOL CSMessageStatisticsIsEnabled(void) {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:CSMessageStatisticsEnabledKey];
    return [value isKindOfClass:NSNumber.class] && [value isEqual:@YES];
}

void CSMessageStatisticsSetEnabled(BOOL enabled) {
    if (CSMessageStatisticsIsEnabled() == enabled) return;
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:CSMessageStatisticsEnabledKey];
    [NSNotificationCenter.defaultCenter postNotificationName:CSMessageStatisticsSettingsDidChangeNotification object:nil];
}

static NSString *CSMessageStatisticsAIKey(NSString *accountID, NSString *field) {
    if (![accountID isKindOfClass:NSString.class] || !accountID.length) return nil;
    return [NSString stringWithFormat:@"com.wechat.enhance.message_statistics.ai.%@.%@", field, accountID];
}

static id CSMessageStatisticsAIValue(NSString *accountID, NSString *field) {
    NSString *key = CSMessageStatisticsAIKey(accountID, field);
    return key ? [NSUserDefaults.standardUserDefaults objectForKey:key] : nil;
}

static void CSMessageStatisticsAISetValue(NSString *accountID, NSString *field, id value) {
    NSString *key = CSMessageStatisticsAIKey(accountID, field);
    if (!key) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    id previous = [defaults objectForKey:key];
    if (previous == value || [previous isEqual:value]) return;
    if (value) [defaults setObject:value forKey:key];
    else [defaults removeObjectForKey:key];
    [NSNotificationCenter.defaultCenter postNotificationName:CSMessageStatisticsAISettingsDidChangeNotification object:[accountID copy]];
}

BOOL CSMessageStatisticsAIIsEnabled(NSString *accountID) {
    id value = CSMessageStatisticsAIValue(accountID, @"enabled");
    return [value isKindOfClass:NSNumber.class] && [value isEqual:@YES];
}

void CSMessageStatisticsAISetEnabled(NSString *accountID, BOOL enabled) {
    CSMessageStatisticsAISetValue(accountID, @"enabled", enabled ? @YES : nil);
}

NSString *CSMessageStatisticsAIDefaultPrompt(void) {
    return @"请用简洁的中文归纳聊天记录中的主要话题、已达成的结论和待办事项。以提供的记录为依据，区分事实与猜测，避免重复和编造。";
}

NSString *CSMessageStatisticsAIPrompt(NSString *accountID) {
    id value = CSMessageStatisticsAIValue(accountID, @"prompt");
    if (![value isKindOfClass:NSString.class] || ![value length] || [value length] > CSMessageStatisticsAIPromptLengthLimit)
        return CSMessageStatisticsAIDefaultPrompt();
    return value;
}

BOOL CSMessageStatisticsAISetPrompt(NSString *accountID, NSString *prompt) {
    if (!CSMessageStatisticsAIKey(accountID, @"prompt") || ![prompt isKindOfClass:NSString.class]) return NO;
    NSString *trimmed = [prompt stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length > CSMessageStatisticsAIPromptLengthLimit) return NO;
    if ([trimmed isEqualToString:CSMessageStatisticsAIDefaultPrompt()]) trimmed = nil;
    CSMessageStatisticsAISetValue(accountID, @"prompt", trimmed.length ? trimmed : nil);
    return YES;
}

NSString *CSMessageStatisticsAIConnectionIdentifier(NSString *accountID) {
    id value = CSMessageStatisticsAIValue(accountID, @"connection");
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}

void CSMessageStatisticsAISetConnectionIdentifier(NSString *accountID, NSString *identifier) {
    if (identifier && (![identifier isKindOfClass:NSString.class] || !identifier.length)) return;
    CSMessageStatisticsAISetValue(accountID, @"connection", identifier);
}

static BOOL CSMessageStatisticsPreferenceIdentity(id value) {
    if (![value isKindOfClass:NSString.class] || ![value length] || [value length] > 256) return NO;
    static NSCharacterSet *invalidCharacters;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *characters = [NSCharacterSet.whitespaceAndNewlineCharacterSet mutableCopy];
        [characters formUnionWithCharacterSet:NSCharacterSet.controlCharacterSet];
        invalidCharacters = [characters copy];
    });
    return [value rangeOfCharacterFromSet:invalidCharacters].location == NSNotFound;
}

static NSString *CSMessageStatisticsRemarkKey(NSString *accountID) {
    // Preserve the account's saved choice from the original Top10 setting.
    return CSMessageStatisticsPreferenceIdentity(accountID)
        ? [@"com.wechat.enhance.message_statistics.top10_remark." stringByAppendingString:accountID] : nil;
}

BOOL CSMessageStatisticsPrefersRemark(NSString *accountID) {
    NSString *key = CSMessageStatisticsRemarkKey(accountID);
    id value = key ? [NSUserDefaults.standardUserDefaults objectForKey:key] : nil;
    return [value isKindOfClass:NSNumber.class] && [value isEqual:@YES];
}

void CSMessageStatisticsSetPrefersRemark(NSString *accountID, BOOL prefersRemark) {
    NSString *key = CSMessageStatisticsRemarkKey(accountID);
    if (!key) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (prefersRemark) [defaults setBool:YES forKey:key];
    else [defaults removeObjectForKey:key];
}

static NSString *CSMessageStatisticsIncomingKey(NSString *accountID) {
    return CSMessageStatisticsPreferenceIdentity(accountID)
        ? [@"com.wechat.enhance.message_statistics.incoming." stringByAppendingString:accountID] : nil;
}

static BOOL CSMessageStatisticsIncomingEnabled(id value) {
    return [value isKindOfClass:NSNumber.class] && [value isEqual:@YES];
}

NSDictionary<NSString *, NSDictionary *> *CSMessageStatisticsIncomingRules(NSString *accountID) {
    NSString *key = CSMessageStatisticsIncomingKey(accountID);
    id value = key ? [NSUserDefaults.standardUserDefaults objectForKey:key] : nil;
    return [value isKindOfClass:NSDictionary.class] ? value : @{};
}

BOOL CSMessageStatisticsIncomingSetRule(NSString *accountID, NSString *conversationID,
    BOOL statistics, BOOL analyze, NSArray<NSString *> *aiMembers) {
    NSString *key = CSMessageStatisticsIncomingKey(accountID);
    if (!key || !CSMessageStatisticsPreferenceIdentity(conversationID) || [conversationID isEqual:accountID] ||
        ![aiMembers isKindOfClass:NSArray.class]) return NO;

    BOOL group = [conversationID hasSuffix:@"@chatroom"];
    if (!group && aiMembers.count) return NO;
    NSMutableSet<NSString *> *validated = [NSMutableSet setWithCapacity:aiMembers.count];
    for (NSString *member in aiMembers) {
        if (!CSMessageStatisticsPreferenceIdentity(member) || [member isEqual:accountID] || [member hasSuffix:@"@chatroom"]) return NO;
        [validated addObject:member];
    }
    if (group && analyze && !validated.count) return NO;

    NSDictionary *rule = statistics || analyze || validated.count
        ? @{@"statistics": @(statistics), @"analyze": @(analyze),
            @"aiMembers": [validated.allObjects sortedArrayUsingSelector:@selector(compare:)]} : nil;
    NSDictionary *previous = CSMessageStatisticsIncomingRules(accountID);
    if (previous[conversationID] == rule || [previous[conversationID] isEqual:rule]) return YES;
    NSMutableDictionary *next = [previous mutableCopy];
    next[conversationID] = rule;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (next.count) [defaults setObject:next forKey:key];
    else [defaults removeObjectForKey:key];
    [NSNotificationCenter.defaultCenter postNotificationName:CSMessageStatisticsIncomingSettingsDidChangeNotification object:[accountID copy]];
    return YES;
}

BOOL CSMessageStatisticsIncomingAllows(NSString *accountID, NSString *conversationID, NSString *senderID, BOOL analyze) {
    if (!CSMessageStatisticsPreferenceIdentity(conversationID) || !CSMessageStatisticsPreferenceIdentity(senderID) ||
        [senderID isEqual:accountID] || [senderID hasSuffix:@"@chatroom"]) return NO;
    id rule = CSMessageStatisticsIncomingRules(accountID)[conversationID];
    if (![rule isKindOfClass:NSDictionary.class] || !CSMessageStatisticsIncomingEnabled(rule[analyze ? @"analyze" : @"statistics"])) return NO;
    if (![conversationID hasSuffix:@"@chatroom"]) return [senderID isEqual:conversationID];
    if (!analyze) return YES;
    id members = rule[@"aiMembers"];
    return [members isKindOfClass:NSArray.class] && [members containsObject:senderID];
}
