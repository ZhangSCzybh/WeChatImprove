#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <string.h>
#import "CSMessageStatisticsNativeReader.h"
#import "CSMessageStatisticsPolicy.h"
#import "CSMessageNativeActionAdapter.h"
#import "CSGroupChatNativeAdapter.h"
#import "CSBackupBootstrap.h"

static NSUInteger epoch = 7;
static BOOL staleOnNextRead;
static unsigned int expectedTime, expectedID;
static NSArray *nextPage;
static NSString *conversationID = @"friend";
static NSUInteger checks;
static NSUInteger displayNameRequests;
static BOOL mismatchedSelfContact;
static BOOL mismatchedRoomContact, staleOnGroupAliasRead;
static NSUInteger groupAliasRequests;
static NSDictionary *hostMetadata;
static Class historyManagerClass;
static NSUInteger historyServiceRequests;
#define Check(predicate) do { \
    if (!(predicate)) { \
        fprintf(stderr, "Assertion failed at line %d: %s\n", __LINE__, #predicate); \
        exit(1); \
    } \
    checks++; \
} while (0)

@interface CMessageWrap : NSObject
@property unsigned int m_uiMesLocalID, m_uiCreateTime, m_uiMessageType, m_uiAppMsgInnerType;
@property long long m_n64MesSvrID;
@property(copy) NSString *m_nsFromUsr, *m_nsToUsr, *m_nsRealChatUsr;
@property(nonatomic, copy) NSString *m_nsContent, *m_nsSpecifiedChatName;
@property(nonatomic, strong) id m_oWCPayInfoItem;
@end
@implementation CMessageWrap
@end

@interface NativePayInfo : NSObject
@property(nonatomic) unsigned int m_uiPaySubType;
@property(nonatomic, copy) NSString *m_nsFeeDesc, *m_total_fee, *m_fee_type;
@end
@implementation NativePayInfo
@end

@interface NativeMessageManager : NSObject
- (id)GetMsgByCreateTime:(id)conversation startTime:(unsigned int)start endTime:(unsigned int)end afterCreateTime:(unsigned int)time afterLocalID:(unsigned int)localID limit:(unsigned int)limit hasError:(bool *)hasError;
@end
@implementation NativeMessageManager
- (id)GetMsgByCreateTime:(id)conversation startTime:(unsigned int)start endTime:(unsigned int)end afterCreateTime:(unsigned int)time afterLocalID:(unsigned int)localID limit:(unsigned int)limit hasError:(bool *)hasError {
    Check([conversation isEqual:conversationID]);
    Check(start == 99 && end == 103);
    Check(time == expectedTime && localID == expectedID);
    Check(limit == 128 && !*hasError);
    if (staleOnNextRead) epoch++;
    return nextPage;
}
@end

@interface IncompatibleNativeMessageManager : NSObject
- (id)GetMsgByCreateTime:(id)conversation startTime:(unsigned int)start endTime:(unsigned int)end afterCreateTime:(unsigned int)time afterLocalID:(unsigned int)localID limit:(unsigned int)limit hasError:(unsigned int *)hasError;
@end
@implementation IncompatibleNativeMessageManager
- (id)GetMsgByCreateTime:(id)conversation startTime:(unsigned int)start endTime:(unsigned int)end afterCreateTime:(unsigned int)time afterLocalID:(unsigned int)localID limit:(unsigned int)limit hasError:(unsigned int *)hasError {
    Check(NO);
    return nil;
}
@end

@interface CContact : NSObject
@property(nonatomic, copy) NSString *m_nsUsrName;
@property(nonatomic, copy) NSString *m_nsNickName;
@property(nonatomic, copy) NSString *m_nsRemark;
- (NSString *)getRemark;
- (NSString *)getContactDisplayName;
@end
@implementation CContact
- (NSString *)getRemark { return [@"room name " stringByAppendingString:self.m_nsUsrName]; }
- (NSString *)getContactDisplayName {
    displayNameRequests++;
    return [@"private contact name " stringByAppendingString:self.m_nsUsrName];
}
@end

@interface NativeContactManager : NSObject
- (id)getContactByName:(NSString *)userID;
- (CContact *)getSelfContact;
@end
@implementation NativeContactManager
- (id)getContactByName:(NSString *)userID {
    if ([userID isEqual:@"missing"] || [userID isEqual:@"self"]) return nil;
    if ([userID isEqual:@"invalid"]) return userID;
    CContact *contact = [CContact new];
    contact.m_nsUsrName = [userID isEqual:@"mismatched"] ? @"someone-else" : userID;
    if (![userID isEqual:@"without-nickname"]) contact.m_nsNickName = [@"nickname " stringByAppendingString:userID];
    if ([userID isEqual:@"member"] || [userID isEqual:@"mismatched"]) contact.m_nsRemark = @"  local remark  ";
    if ([userID isEqual:@"no-remark"]) contact.m_nsRemark = @" \n ";
    if ([userID isEqual:@"friend"]) contact.m_nsRemark = @"  private remark ";
    if ([userID isEqual:@"test@chatroom"]) contact.m_nsRemark = @" room remark  ";
    return contact;
}
- (CContact *)getSelfContact {
    CContact *contact = [CContact new];
    contact.m_nsUsrName = mismatchedSelfContact ? @"another-account" : @"self";
    contact.m_nsNickName = @"self public nickname";
    contact.m_nsRemark = @"self remark should not replace own name";
    return contact;
}
@end

@interface NativeRoom : CContact
- (NSString *)getChatRoomMemberDisplayName:(CContact *)member;
- (NSString *)getChatRoomMembrGroupNickName:(CContact *)member;
@end
@implementation NativeRoom
- (NSString *)getChatRoomMemberDisplayName:(CContact *)member {
    // The actual host sends getRemark to this argument before reading m_nsUsrName.
    Check([member isKindOfClass:CContact.class]);
    displayNameRequests++;
    return [member getRemark];
}
- (NSString *)getChatRoomMembrGroupNickName:(CContact *)member {
    Check([member isKindOfClass:CContact.class]);
    groupAliasRequests++;
    if (staleOnGroupAliasRead) epoch++;
    if ([member.m_nsUsrName isEqual:@"self"] && [self.m_nsUsrName isEqual:@"test@chatroom"]) return @"own group name";
    if ([member.m_nsUsrName isEqual:@"member"] || [member.m_nsUsrName isEqual:@"no-remark"]) {
        return [NSString stringWithFormat:@"group name in %@", self.m_nsUsrName];
    }
    return @" \n ";
}
@end

// The fixture supplies account and host metadata through the reader’s existing dependencies.
static NSString *const historySelector = @"GetMsgByCreateTime:startTime:endTime:afterCreateTime:afterLocalID:limit:hasError:";
static NSDictionary *NativeHostInfo(id receiver, SEL selector) {
    (void)receiver; (void)selector;
    return hostMetadata;
}
BOOL CSBackupIsReady(void) { return YES; }
BOOL CSBackupAccountIsSuspended(void) { return NO; }
NSUInteger CSBackupAccountEpoch(void) { return epoch; }
id CSGroupChatRoomContact(NSString *roomID) {
    if (![roomID hasSuffix:@"@chatroom"]) return nil;
    NativeRoom *room = [NativeRoom new];
    room.m_nsUsrName = mismatchedRoomContact ? @"other@chatroom" : roomID;
    return room;
}
NSSet<NSString *> *CSGroupChatMemberIDs(NSString *roomID) { return [roomID hasSuffix:@"@chatroom"] ? [NSSet setWithArray:@[@"self", @"member"]] : nil; }

@implementation CSMessageNativeEnvironment
- (NSString *)currentAccountID { return @"self"; }
- (id)serviceNamed:(NSString *)name {
    if ([name isEqual:@"CMessageMgr"]) {
        historyServiceRequests++;
        return [historyManagerClass new];
    }
    if ([name isEqual:@"CContactMgr"]) return [NativeContactManager new];
    return nil;
}
- (id)controllerForCell:(id)cell { (void)cell; return nil; }
@end

BOOL CSMessageNativeSupports(id target, NSString *selector, NSString *result, NSArray<NSString *> *arguments) {
    Method method = class_getInstanceMethod(object_getClass(target), NSSelectorFromString(selector));
    if (!method) return NO;
    NSMethodSignature *signature = [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    if (signature.numberOfArguments != arguments.count + 2 || strcmp(signature.methodReturnType, result.UTF8String)) return NO;
    for (NSUInteger i = 0; i < arguments.count; i++) {
        if (strcmp([signature getArgumentTypeAtIndex:i+2], arguments[i].UTF8String)) return NO;
    }
    if ([selector isEqual:historySelector]) Check([arguments.lastObject isEqual:@"^B"]);
    return YES;
}
id CSMessageNativeInvoke(id receiver, NSString *selector, NSArray *arguments) {
    if ([selector isEqual:@"getChatRoomMemberDisplayName:"]) return [receiver getChatRoomMemberDisplayName:arguments.firstObject];
    if ([selector isEqual:@"getChatRoomMembrGroupNickName:"]) return [receiver getChatRoomMembrGroupNickName:arguments.firstObject];
    if ([selector isEqual:@"getContactByName:"]) return [receiver getContactByName:arguments.firstObject];
    return [receiver valueForKey:selector];
}
id CSMessageActionNativeObject(id receiver, NSString *selector) { return [receiver valueForKey:selector]; }
unsigned long long CSMessageNativeUnsigned(id receiver, NSString *selector) { return [[receiver valueForKey:selector] unsignedLongLongValue]; }

static CMessageWrap *Wrap(unsigned int time, unsigned int localID, unsigned int type, NSString *from, NSString *to) {
    CMessageWrap *wrap = [CMessageWrap new];
    wrap.m_uiCreateTime = time;
    wrap.m_uiMesLocalID = localID;
    wrap.m_uiMessageType = type;
    wrap.m_n64MesSvrID = 1000 + localID;
    wrap.m_nsFromUsr = from;
    wrap.m_nsToUsr = to;
    return wrap;
}

static void CheckHostCompatibility(void) {
    nextPage = @[Wrap(100, 1, 1, @"friend", @"self")];
    for (NSString *version in @[@"8.0.81", @"8.0.82", @"8.0.100", @"9.0.0"]) {
        hostMetadata = @{@"CFBundleShortVersionString": version, @"CFBundleVersion": @"1234"};
        CSMessageStatisticsNativeReader *reader = [[CSMessageStatisticsNativeReader alloc] initWithConversationID:conversationID
            accountID:@"self" epoch:epoch startTimestamp:100 endTimestamp:103];
        NSError *error = nil;
        NSArray<CSMessageStatisticsRecord *> *records = [reader readNextPageWithError:&error];
        Check(error == nil && records.count == 1 && records.firstObject.localID == 1 && !reader.finished);
    }

    NSUInteger requests = historyServiceRequests;
    for (id version in @[@"8.0.80", @"8.0.81-beta", @"8.0", @81, NSNull.null]) {
        hostMetadata = version == NSNull.null ? @{} : @{@"CFBundleShortVersionString": version};
        CSMessageStatisticsNativeReader *reader = [[CSMessageStatisticsNativeReader alloc] initWithConversationID:conversationID
            accountID:@"self" epoch:epoch startTimestamp:100 endTimestamp:103];
        NSError *error = nil;
        Check([reader readNextPageWithError:&error] == nil && error != nil && !reader.finished);
    }
    Check(historyServiceRequests == requests);

    hostMetadata = @{@"CFBundleShortVersionString": @"8.0.82"};
    CSMessageStatisticsNativeReader *reader = [[CSMessageStatisticsNativeReader alloc] initWithConversationID:conversationID
        accountID:@"self" epoch:epoch startTimestamp:100 endTimestamp:103];
    for (Class managerClass in @[NSObject.class, IncompatibleNativeMessageManager.class]) {
        historyManagerClass = managerClass;
        NSError *error = nil;
        NSDictionary *bodies = @{@1: @"old value"};
        Check([reader readNextPageWithTextBodies:&bodies error:&error] == nil && error != nil && !reader.finished);
        Check(bodies == nil);
    }
    historyManagerClass = NativeMessageManager.class;
    Check([reader readNextPageWithError:NULL].count == 1 && !reader.finished);
}

int main(void) {
    @autoreleasepool {
        Method hostInfo = class_getInstanceMethod(object_getClass(NSBundle.mainBundle), @selector(infoDictionary));
        method_setImplementation(hostInfo, (IMP)NativeHostInfo);
        historyManagerClass = NativeMessageManager.class;
        CheckHostCompatibility();
        hostMetadata = @{@"CFBundleShortVersionString": @"8.0.81", @"CFBundleVersion": @"8.0.81.35"};

        CSMessageStatisticsNativeReader *reader = [[CSMessageStatisticsNativeReader alloc] initWithConversationID:conversationID accountID:@"self" epoch:epoch startTimestamp:100 endTimestamp:103];
        NSError *error = nil;
        // Boundary, system, and unresolved rows all advance the native cursor.
        nextPage = @[Wrap(99, 1, 1, @"friend", @"self"), Wrap(100, 2, 1, @"friend", @"self"), Wrap(100, 3, 10000, @"", @""), Wrap(100, 4, 1, @"unrelated", @"self")];
        NSArray<CSMessageStatisticsRecord *> *records = [reader readNextPageWithError:&error];
        Check(records.count == 1 && records.firstObject.localID == 2 && [records.firstObject.senderID isEqual:@"friend"]);
        Check(reader.unresolvedRecordCount == 1 && !reader.finished);

        // The next page can start in the same second as the previous one.
        expectedTime = 100;
        expectedID = 4;
        nextPage = @[Wrap(100, 5, 3, @"self", @"friend"), Wrap(103, 6, 1, @"friend", @"self")];
        records = [reader readNextPageWithError:&error];
        Check(records.count == 1 && records.firstObject.localID == 5 && [records.firstObject.senderID isEqual:@"self"]);
        Check(records.firstObject.category == CSMessageStatisticsCategoryImage && !reader.finished);

        // An invalid page leaves the last accepted cursor available for retry.
        expectedTime = 103;
        expectedID = 6;
        nextPage = @[Wrap(103, 6, 1, @"friend", @"self")];
        Check([reader readNextPageWithError:&error] == nil && error != nil && !reader.finished);
        nextPage = @[];
        records = [reader readNextPageWithError:&error];
        Check(records != nil && records.count == 0 && reader.finished);

        conversationID = @"test@chatroom";
        CSMessageStatisticsNativeReader *group = [[CSMessageStatisticsNativeReader alloc] initWithConversationID:conversationID accountID:@"self" epoch:epoch startTimestamp:100 endTimestamp:103];
        expectedTime = expectedID = 0;
        CMessageWrap *incoming = Wrap(101, 7, 49, conversationID, @"self");
        incoming.m_nsRealChatUsr = @"member";
        incoming.m_uiAppMsgInnerType = 6;
        CMessageWrap *text = Wrap(101, 8, 1, conversationID, @"self");
        text.m_nsRealChatUsr = @"member";
        text.m_nsContent = @"member:\n能发我链接吗？";
        CMessageWrap *transfer = Wrap(101, 9, 49, @"self", conversationID);
        transfer.m_uiAppMsgInnerType = 2000;
        NativePayInfo *pay = [NativePayInfo new];
        pay.m_uiPaySubType = 1;
        pay.m_nsFeeDesc = @"￥2.18";
        pay.m_total_fee = @"218";
        pay.m_fee_type = @"CNY";
        transfer.m_oWCPayInfoItem = pay;
        CMessageWrap *pat = Wrap(101, 10, 10002, conversationID, @"self");
        pat.m_nsContent = @"member:\n<sysmsg type='pat'><pat><fromusername>member</fromusername><chatusername>test@chatroom</chatusername><pattedusername>third</pattedusername></pat></sysmsg>";
        CMessageWrap *unrelatedPat = Wrap(101, 11, 10002, conversationID, @"self");
        unrelatedPat.m_nsContent = [pat.m_nsContent stringByReplacingOccurrencesOfString:conversationID withString:@"wrong@chatroom"];
        CMessageWrap *reusedFirst = Wrap(101, 12, 1, @"self", conversationID);
        reusedFirst.m_nsContent = @"old text using this local ID";
        CMessageWrap *reusedSecond = Wrap(102, 12, 1, conversationID, @"self");
        reusedSecond.m_nsRealChatUsr = @"member";
        reusedSecond.m_nsContent = @"different text using this local ID";
        CMessageWrap *emptyText = Wrap(102, 13, 1, @"self", conversationID);
        emptyText.m_nsContent = @"self:\n";
        CMessageWrap *quote = Wrap(102, 14, 49, @"self", conversationID);
        quote.m_uiAppMsgInnerType = 57;
        quote.m_nsContent = @"<msg>quoted private text</msg>";
        CMessageWrap *unresolved = Wrap(102, 15, 1, conversationID, @"self");
        unresolved.m_nsContent = @"text without a validated sender";
        nextPage = @[incoming, text, transfer, pat, unrelatedPat, reusedFirst, reusedSecond, emptyText, quote, unresolved];
        NSDictionary<NSNumber *, NSString *> *bodies;
        records = [group readNextPageWithTextBodies:&bodies error:&error];
        Check(records.count == 8 && [records.firstObject.senderID isEqual:@"member"]);
        Check(records.firstObject.category == CSMessageStatisticsCategoryFile);
        Check(records[1].textSignals == (CSMessageStatisticsTextSignalQuestion | CSMessageStatisticsTextSignalShareRequest));
        Check(records[2].category == CSMessageStatisticsCategoryTransfer && records[2].transferAmountFen == 218);
        Check(records[3].category == CSMessageStatisticsCategoryTap && [records[3].senderID isEqual:@"member"]);
        Check(group.unresolvedRecordCount == 1);
        Check([bodies isEqualToDictionary:@{@8: @"能发我链接吗？"}]);
        NSDictionary *roster = [group currentRosterWithError:&error];
        Check(roster.count == 2 && [roster[@"member"] isEqual:@"member"] && !displayNameRequests);
        Check([group displayNameForUserID:@"without-nickname" prefersRemark:NO] == nil);
        Check([group displayNameForUserID:@"missing" prefersRemark:NO] == nil);
        Check([group displayNameForUserID:@"invalid" prefersRemark:NO] == nil);
        Check([group displayNameForUserID:@"mismatched" prefersRemark:NO] == nil);
        Check([[reader displayNameForUserID:@"friend" prefersRemark:NO] isEqual:@"nickname friend"]);
        Check([[reader displayNameForUserID:@"friend" prefersRemark:YES] isEqual:@"private remark"]);
        Check([[reader displayNameForUserID:@"self" prefersRemark:YES] isEqual:@"self public nickname"]);
        Check([[reader conversationDisplayNamePreferringRemark:NO] isEqual:@"nickname friend"]);
        Check([[reader conversationDisplayNamePreferringRemark:YES] isEqual:@"private remark"]);
        Check([[group conversationDisplayNamePreferringRemark:NO] isEqual:@"nickname test@chatroom"]);
        Check([[group conversationDisplayNamePreferringRemark:YES] isEqual:@"room remark"]);
        Check([[group displayNameForUserID:@"self" prefersRemark:NO] isEqual:@"own group name"]);
        mismatchedSelfContact = YES;
        Check([group displayNameForUserID:@"self" prefersRemark:NO] == nil);
        Check(displayNameRequests == 0);
        Check([[group displayNameForUserID:@"member" prefersRemark:NO] isEqual:@"group name in test@chatroom"]);
        NSUInteger requestedAliases = groupAliasRequests;
        Check([[group displayNameForUserID:@"member" prefersRemark:YES] isEqual:@"local remark"]);
        Check(groupAliasRequests == requestedAliases);
        Check([[group displayNameForUserID:@"no-remark" prefersRemark:YES] isEqual:@"group name in test@chatroom"]);
        Check([[group displayNameForUserID:@"no-alias" prefersRemark:YES] isEqual:@"nickname no-alias"]);
        Check([group displayNameForUserID:@"mismatched" prefersRemark:YES] == nil);
        mismatchedSelfContact = NO;
        Check([[group displayNameForUserID:@"self" prefersRemark:YES] isEqual:@"own group name"]);
        mismatchedRoomContact = YES;
        requestedAliases = groupAliasRequests;
        Check([[group displayNameForUserID:@"member" prefersRemark:NO] isEqual:@"nickname member"]);
        Check(groupAliasRequests == requestedAliases && displayNameRequests == 0);
        mismatchedRoomContact = NO;

        NSString *previousRoom = conversationID;
        conversationID = @"next@chatroom";
        CSMessageStatisticsNativeReader *nextGroup = [[CSMessageStatisticsNativeReader alloc] initWithConversationID:conversationID accountID:@"self" epoch:epoch startTimestamp:100 endTimestamp:103];
        expectedTime = expectedID = 0;
        CMessageWrap *foreignRoom = Wrap(100, 7, 1, previousRoom, @"self");
        foreignRoom.m_nsRealChatUsr = @"member";
        foreignRoom.m_nsContent = @"正文仅属于上一群";
        CMessageWrap *conflictingRoom = Wrap(100, 8, 1, conversationID, @"self");
        conflictingRoom.m_nsRealChatUsr = @"member";
        conflictingRoom.m_nsSpecifiedChatName = previousRoom;
        conflictingRoom.m_nsContent = @"显式会话指向上一群";
        CMessageWrap *currentRoom = Wrap(101, 8, 1, conversationID, @"self");
        currentRoom.m_nsRealChatUsr = @"member";
        currentRoom.m_nsSpecifiedChatName = conversationID;
        currentRoom.m_nsContent = @"member:\n当前群的正文";
        nextPage = @[foreignRoom, conflictingRoom, currentRoom];
        records = [nextGroup readNextPageWithTextBodies:&bodies error:&error];
        Check(records.count == 1 && records.firstObject.localID == 8);
        Check([bodies isEqualToDictionary:@{@8: @"当前群的正文"}]);
        Check(nextGroup.unresolvedRecordCount == 2);
        Check([[nextGroup conversationDisplayNamePreferringRemark:YES] isEqual:@"nickname next@chatroom"]);
        Check([[nextGroup displayNameForUserID:@"member" prefersRemark:NO] isEqual:@"group name in next@chatroom"]);
        Check([[nextGroup displayNameForUserID:@"self" prefersRemark:NO] isEqual:@"self public nickname"]);

        CSMessageStatisticsNativeReader *staleGroup = [[CSMessageStatisticsNativeReader alloc] initWithConversationID:conversationID
            accountID:@"self" epoch:epoch startTimestamp:100 endTimestamp:103];
        staleOnGroupAliasRead = YES;
        Check([staleGroup displayNameForUserID:@"member" prefersRemark:NO] == nil);
        Check(!staleGroup.isCurrent);
        epoch--;
        staleOnGroupAliasRead = NO;

        conversationID = previousRoom;
        expectedTime = 102;
        expectedID = 15;
        staleOnNextRead = YES;
        nextPage = @[];
        Check([group readNextPageWithTextBodies:&bodies error:&error] == nil && !group.isCurrent && !group.finished);
        Check(bodies == nil);
        printf("Native message statistics reader: %lu checks passed.\n", (unsigned long)checks);
    }
}
