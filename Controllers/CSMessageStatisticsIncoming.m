#import "CSMessageStatisticsIncoming.h"
#import "CSMessageStatisticsCommand.h"
#import "CSMessageStatisticsCoordinator.h"
#import "CSMessageStatisticsSettings.h"
#import "CSMessageNativeActionAdapter.h"
#import "CSAutomationOwnership.h"
#import "CSBackupBootstrap.h"
#import <math.h>

static NSTimeInterval const CSStatisticsIncomingMessageAge = 30;
static NSTimeInterval const CSStatisticsIncomingClockSkew = 5;
static NSTimeInterval const CSStatisticsIncomingClaimLifetime = 90;
static NSUInteger const CSStatisticsIncomingMaximumClaims = 512;
static NSTimeInterval CSStatisticsIncomingLaunchTime;

__attribute__((constructor)) static void CSStatisticsRecordIncomingLaunchTime(void) {
    CSStatisticsIncomingLaunchTime = floor(CFAbsoluteTimeGetCurrent() + kCFAbsoluteTimeIntervalSince1970);
}

static NSString *CSStatisticsIncomingString(id value) {
    return [value isKindOfClass:NSString.class] ? value : nil;
}

static BOOL CSStatisticsIncomingValidID(NSString *value) {
    return value.length && value.length <= 256 &&
        [value rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location == NSNotFound &&
        [value rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location == NSNotFound;
}

BOOL CSMessageStatisticsHandleIncomingMessage(id session, id wrap, NSUInteger epoch) {
    if (!NSThread.isMainThread || !wrap || epoch != CSBackupAccountEpoch() ||
        !CSBackupIsReady() || CSBackupAccountIsSuspended()) return NO;
    UIApplication *application = UIApplication.sharedApplication;
    if (application.applicationState != UIApplicationStateActive || !application.protectedDataAvailable) return NO;

    @try {
        if (CSMessageNativeUnsigned(wrap, @"m_uiMessageType") != 1 || CSAutomationHasOwnedTag(wrap)) return NO;
        NSString *text = CSStatisticsIncomingString(CSMessageActionNativeObject(wrap, @"m_nsContent"));
        if (!text.length || text.length > 300 || [text rangeOfString:@"/zybh "].location == NSNotFound) return NO;
        NSString *conversation = CSStatisticsIncomingString(CSMessageActionNativeObject(wrap, @"m_nsFromUsr"));
        if (!CSStatisticsIncomingValidID(conversation)) return NO;
        BOOL group = [conversation hasSuffix:@"@chatroom"];
        NSString *sender = group ? CSStatisticsIncomingString(CSMessageActionNativeObject(wrap, @"m_nsRealChatUsr")) : conversation;
        if (!CSStatisticsIncomingValidID(sender) || [sender hasSuffix:@"@chatroom"]) return NO;
        if (group) {
            NSString *prefix = [sender stringByAppendingString:@":\n"];
            if ([text hasPrefix:prefix]) text = [text substringFromIndex:prefix.length];
        }
        CSMessageStatisticsPreset preset = CSMessageStatisticsPresetCustomDays;
        NSUInteger days = 0;
        BOOL analyze = CSMessageStatisticsParseAICommand(text, &days);
        if (!analyze && !CSMessageStatisticsParseCommand(text, &preset, &days)) return NO;

        NSString *account = [[[CSMessageNativeEnvironment alloc] init] currentAccountID];
        NSString *recipient = CSStatisticsIncomingString(CSMessageActionNativeObject(wrap, @"m_nsToUsr"));
        if (!CSStatisticsIncomingValidID(account) || ![recipient isEqualToString:account] ||
            [sender isEqualToString:account] || [conversation isEqualToString:account]) return NO;
        if (session && ![session isKindOfClass:NSString.class]) return NO;
        if ([session length] && ![conversation isEqualToString:session]) return NO;
        NSString *route = CSStatisticsIncomingString(CSMessageActionNativeObject(wrap, @"m_nsSpecifiedChatName"));
        if ([route hasSuffix:@"@chatroom"] && ![route isEqualToString:conversation]) return NO;

        long long serverID = (long long)CSMessageNativeUnsigned(wrap, @"m_n64MesSvrID");
        NSTimeInterval created = CSMessageNativeUnsigned(wrap, @"m_uiCreateTime");
        NSTimeInterval now = NSDate.date.timeIntervalSince1970;
        if (serverID <= 0 || created < CSStatisticsIncomingLaunchTime ||
            created < now - CSStatisticsIncomingMessageAge || created > now + CSStatisticsIncomingClockSkew) return NO;

        // Account, route and server identity stay the same across the sync and UI callbacks.
        NSArray *identity = @[[account copy], [conversation copy], @(serverID)];
        NSTimeInterval elapsed = NSProcessInfo.processInfo.systemUptime;
        static NSMutableDictionary<NSArray *, NSNumber *> *claims;
        static NSMutableArray<NSArray *> *claimOrder;
        if (!claims) {
            claims = [NSMutableDictionary dictionary];
            claimOrder = [NSMutableArray array];
        }
        while (claimOrder.count && claims[claimOrder.firstObject].doubleValue <= elapsed) {
            [claims removeObjectForKey:claimOrder.firstObject];
            [claimOrder removeObjectAtIndex:0];
        }
        if (claims[identity]) return YES;
        if (epoch != CSBackupAccountEpoch() || CSBackupAccountIsSuspended() ||
            !(analyze ? CSMessageStatisticsAIIsEnabled(account) : CSMessageStatisticsIsEnabled()) ||
            !CSMessageStatisticsIncomingAllows(account, conversation, sender, analyze)) return NO;

        if (claims.count >= CSStatisticsIncomingMaximumClaims) return YES;
        claims[identity] = @(elapsed + CSStatisticsIncomingClaimLifetime);
        [claimOrder addObject:identity];
        CSMessageStatisticsRunIncomingCommand(account, conversation, sender, epoch, preset, days, analyze);
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}
