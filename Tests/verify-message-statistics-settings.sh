#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-message-statistics-settings.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
cat > "$test_dir/settings.m" <<'EOF'
#import "CSMessageStatisticsSettings.h"
#import <objc/runtime.h>

static NSUserDefaults *isolatedDefaults;
static NSUserDefaults *TestDefaults(id receiver, SEL command) { return isolatedDefaults; }

int main(void) {
    @autoreleasepool {
        NSString *suite = [@"com.wechatimprove.test.message-statistics." stringByAppendingString:NSUUID.UUID.UUIDString];
        isolatedDefaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
        Method standardDefaults = class_getClassMethod(NSUserDefaults.class, @selector(standardUserDefaults));
        IMP original = method_setImplementation(standardDefaults, (IMP)TestDefaults);
        NSCAssert(!CSMessageStatisticsIsEnabled(), @"fresh configuration is disabled");
        [isolatedDefaults setObject:@"YES" forKey:CSMessageStatisticsEnabledKey];
        NSCAssert(!CSMessageStatisticsIsEnabled(), @"an invalid stored type cannot enable automatic summaries");
        [isolatedDefaults removeObjectForKey:CSMessageStatisticsEnabledKey];

        __block NSUInteger notifications = 0;
        __block BOOL notifiedValue = NO;
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        id observer = [center addObserverForName:CSMessageStatisticsSettingsDidChangeNotification object:nil queue:nil
            usingBlock:^(NSNotification *note) { notifications++; notifiedValue = CSMessageStatisticsIsEnabled(); }];
        CSMessageStatisticsSetEnabled(YES);
        NSCAssert(CSMessageStatisticsIsEnabled() && notifiedValue && notifications == 1, @"enable saves before publishing change");
        CSMessageStatisticsSetEnabled(YES);
        NSCAssert(notifications == 1, @"an unchanged switch does not publish another change");
        CSMessageStatisticsSetEnabled(NO);
        NSCAssert(!CSMessageStatisticsIsEnabled() && !notifiedValue && notifications == 2, @"disable saves before publishing change");

        [center removeObserver:observer];
        NSString *first = @"first-account";
        NSString *second = @"second-account";
        NSCAssert(!CSMessageStatisticsPrefersRemark(first), @"nickname is the display-name default for an existing account");
        NSString *legacyRemarkKey = @"com.wechat.enhance.message_statistics.top10_remark.first-account";
        [isolatedDefaults setBool:YES forKey:legacyRemarkKey];
        NSCAssert(CSMessageStatisticsPrefersRemark(first) && !CSMessageStatisticsPrefersRemark(second),
            @"an existing Top10 preference carries over to the same account's display names");
        CSMessageStatisticsSetPrefersRemark(first, NO);
        NSCAssert(!CSMessageStatisticsPrefersRemark(first), @"nickname can be selected again");
        CSMessageStatisticsSetPrefersRemark(first, YES);
        NSCAssert(CSMessageStatisticsPrefersRemark(first) && !CSMessageStatisticsPrefersRemark(second),
            @"remark preference belongs to the account that selected it");
        CSMessageStatisticsSetPrefersRemark(@"", YES);
        NSCAssert(!CSMessageStatisticsPrefersRemark(@""), @"unresolved accounts cannot save a preference");
        [isolatedDefaults setObject:@"YES" forKey:legacyRemarkKey];
        NSCAssert(!CSMessageStatisticsPrefersRemark(first), @"malformed preferences use the nickname default");

        NSString *defaultPrompt = CSMessageStatisticsAIDefaultPrompt();
        NSCAssert(!CSMessageStatisticsAIIsEnabled(first) && !CSMessageStatisticsAIConnectionIdentifier(first), @"AI starts disabled with no model selected");
        NSCAssert([CSMessageStatisticsAIPrompt(first) isEqual:defaultPrompt], @"fresh account uses the default prompt");
        __block NSUInteger aiNotifications = 0;
        __block NSString *notifiedAccount;
        observer = [center addObserverForName:CSMessageStatisticsAISettingsDidChangeNotification object:nil queue:nil
            usingBlock:^(NSNotification *note) { aiNotifications++; notifiedAccount = note.object; }];
        CSMessageStatisticsAISetEnabled(first, YES);
        NSCAssert(CSMessageStatisticsAIIsEnabled(first) && !CSMessageStatisticsAIIsEnabled(second), @"enabling AI changes only the target account");
        NSCAssert(aiNotifications == 1 && [notifiedAccount isEqual:first], @"AI setting change identifies the affected account");
        CSMessageStatisticsAISetEnabled(first, YES);
        NSCAssert(aiNotifications == 1, @"unchanged AI option skips the notification");
        NSCAssert(CSMessageStatisticsAISetPrompt(first, @"  自定义\n提示词  "), @"a custom multiline prompt can be stored");
        NSCAssert([CSMessageStatisticsAIPrompt(first) isEqual:@"自定义\n提示词"] && [CSMessageStatisticsAIPrompt(second) isEqual:defaultPrompt], @"prompt retains interior newline and stays scoped to its account");
        NSString *overLimit = [@"" stringByPaddingToLength:CSMessageStatisticsAIPromptLengthLimit + 1 withString:@"字" startingAtIndex:0];
        NSCAssert(!CSMessageStatisticsAISetPrompt(first, overLimit) && [CSMessageStatisticsAIPrompt(first) isEqual:@"自定义\n提示词"], @"overlong prompt leaves the original in place");
        NSCAssert(CSMessageStatisticsAISetPrompt(first, @"  \n") && [CSMessageStatisticsAIPrompt(first) isEqual:defaultPrompt], @"clearing a custom prompt restores the default");
        CSMessageStatisticsAISetConnectionIdentifier(first, @"verified-connection-first");
        CSMessageStatisticsAISetConnectionIdentifier(second, @"verified-connection-second");
        NSCAssert([CSMessageStatisticsAIConnectionIdentifier(first) isEqual:@"verified-connection-first"] && [CSMessageStatisticsAIConnectionIdentifier(second) isEqual:@"verified-connection-second"], @"model selection stays scoped to its account");
        CSMessageStatisticsAISetConnectionIdentifier(first, nil);
        CSMessageStatisticsAISetEnabled(first, NO);
        NSCAssert(!CSMessageStatisticsAIIsEnabled(first) && !CSMessageStatisticsAIConnectionIdentifier(first) && [CSMessageStatisticsAIConnectionIdentifier(second) isEqual:@"verified-connection-second"], @"clearing the first account preserves the second account selection");
        NSUInteger priorNotifications = aiNotifications;
        CSMessageStatisticsAISetEnabled(@"", YES);
        NSCAssert(!CSMessageStatisticsAIIsEnabled(@"") && aiNotifications == priorNotifications, @"empty account cannot activate or change settings");
        NSCAssert(!CSMessageStatisticsIsEnabled(), @"AI preferences are independent of local statistics preferences");
        [center removeObserver:observer];

        NSString *group = @"first@chatroom";
        NSString *otherGroup = @"second@chatroom";
        NSString *member = @"wxid_member";
        NSString *peer = @"wxid_peer";
        NSCAssert(!CSMessageStatisticsIncomingRules(first).count &&
            !CSMessageStatisticsIncomingAllows(first, group, member, NO) &&
            !CSMessageStatisticsIncomingAllows(first, group, member, YES), @"v10 accounts opt in to received commands per conversation");
        __block NSUInteger incomingNotifications = 0;
        observer = [center addObserverForName:CSMessageStatisticsIncomingSettingsDidChangeNotification object:nil queue:nil
            usingBlock:^(NSNotification *note) {
                incomingNotifications++;
                NSCAssert([note.object isEqual:first], @"incoming settings notification identifies the affected account");
            }];
        NSCAssert(CSMessageStatisticsIncomingSetRule(first, group, YES, NO, @[]) && incomingNotifications == 1,
            @"statistics can be enabled independently of AI in a group");
        NSCAssert(CSMessageStatisticsIncomingAllows(first, group, member, NO) &&
            !CSMessageStatisticsIncomingAllows(first, group, member, YES), @"xxtj and aifx use independent rules");
        NSCAssert(!CSMessageStatisticsIncomingAllows(first, otherGroup, member, NO) &&
            !CSMessageStatisticsIncomingAllows(second, group, member, NO), @"the same sender cannot reuse permissions across rooms or accounts");
        NSCAssert(!CSMessageStatisticsIncomingSetRule(first, group, YES, YES, @[]) && incomingNotifications == 1,
            @"an empty group AI member list cannot authorize all members");
        NSCAssert(CSMessageStatisticsIncomingSetRule(first, group, YES, YES, @[member, member]) && incomingNotifications == 2,
            @"AI stores a canonical member allowlist");
        NSCAssert(CSMessageStatisticsIncomingAllows(first, group, member, YES) &&
            !CSMessageStatisticsIncomingAllows(first, group, peer, YES), @"AI admits only selected group members");
        NSCAssert(CSMessageStatisticsIncomingSetRule(first, group, YES, YES, @[member]) && incomingNotifications == 2,
            @"repeated delivery of the same member selection does not invalidate other work");
        NSCAssert(!CSMessageStatisticsIncomingAllows(first, group, first, NO) &&
            !CSMessageStatisticsIncomingAllows(first, group, otherGroup, NO), @"remote policy rejects own and group identities as senders");
        NSCAssert(CSMessageStatisticsIncomingSetRule(first, peer, NO, YES, @[]) &&
            CSMessageStatisticsIncomingAllows(first, peer, peer, YES) &&
            !CSMessageStatisticsIncomingAllows(first, peer, member, YES) &&
            !CSMessageStatisticsIncomingAllows(first, peer, peer, NO), @"only the selected private peer may trigger the selected command");
        NSCAssert(!CSMessageStatisticsIncomingSetRule(first, peer, YES, YES, @[member]) &&
            !CSMessageStatisticsIncomingSetRule(first, group, NO, YES, @[first]), @"cannot assign group member permissions to a private chat or own identity");
        NSCAssert(CSMessageStatisticsIncomingSetRule(first, group, YES, NO, @[]) &&
            !CSMessageStatisticsIncomingAllows(first, group, member, YES) &&
            CSMessageStatisticsIncomingAllows(first, group, member, NO), @"clearing AI members revokes only group AI permission");
        NSCAssert(CSMessageStatisticsIncomingSetRule(first, group, NO, NO, @[]) &&
            !CSMessageStatisticsIncomingRules(first)[group] && CSMessageStatisticsIncomingAllows(first, peer, peer, YES),
            @"clearing a group rule keeps the other conversation's rule");
        NSString *ruleKey = [@"com.wechat.enhance.message_statistics.incoming." stringByAppendingString:first];
        [isolatedDefaults setObject:@{group: @{ @"statistics": @"YES", @"analyze": @YES, @"aiMembers": member }} forKey:ruleKey];
        NSCAssert(!CSMessageStatisticsIncomingAllows(first, group, member, NO) &&
            !CSMessageStatisticsIncomingAllows(first, group, member, YES), @"malformed persisted flags and member lists fail closed");
        [center removeObserver:observer];
        method_setImplementation(standardDefaults, original);
        [isolatedDefaults removePersistentDomainForName:suite];
        printf("Message statistics settings: display names, preset/model persistence and 14 incoming permission scenarios passed\n");
    }
    return 0;
}
EOF
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter \
    -framework Foundation -I"$project_dir/Controllers" "$test_dir/settings.m" \
    "$project_dir/Controllers/CSMessageStatisticsSettings.m" -o "$test_dir/tests"
"$test_dir/tests"
