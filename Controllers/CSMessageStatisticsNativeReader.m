#import "CSMessageStatisticsNativeReader.h"
#import "CSMessageStatisticsPolicy.h"
#import "CSBackupBootstrap.h"
#import "CSGroupChatNativeAdapter.h"
#import "CSMessageNativeActionAdapter.h"
#import <objc/message.h>

static NSString *const CSStatisticsHistorySelector = @"GetMsgByCreateTime:startTime:endTime:afterCreateTime:afterLocalID:limit:hasError:";
static const unsigned int CSStatisticsHistoryPageSize = 128;

typedef NS_ENUM(NSInteger, CSStatisticsReaderError) {
    CSStatisticsReaderAccountChanged = 1,
    CSStatisticsReaderUnsupportedHost,
    CSStatisticsReaderNativeError,
    CSStatisticsReaderInvalidPage,
    CSStatisticsReaderRosterUnavailable,
};

static id CSStatisticsReaderFail(NSError **error, CSStatisticsReaderError code, NSString *description) {
    if (error) {
        *error = [NSError errorWithDomain:@"CSMessageStatisticsNativeReader" code:code
                               userInfo:@{NSLocalizedDescriptionKey: description}];
    }
    return nil;
}

static BOOL CSStatisticsHostHasKnownHistorySemantics(void) {
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    return [info[@"CFBundleShortVersionString"] isEqual:@"8.0.81"] &&
           [info[@"CFBundleVersion"] isEqual:@"8.0.81.35"];
}

static NSString *CSStatisticsNativeString(id value) {
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}

static BOOL CSStatisticsMatchesContact(id contact, NSString *userID) {
    Class contactClass = NSClassFromString(@"CContact");
    if (!contactClass || ![contact isKindOfClass:contactClass]) return NO;
    NSString *contactID = CSStatisticsNativeString(CSMessageActionNativeObject(contact, @"m_nsUsrName"));
    return [contactID isEqualToString:userID];
}

static NSString *CSStatisticsDisplayName(id value) {
    NSString *name = [CSStatisticsNativeString(value) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return name.length ? name : nil;
}

static BOOL CSStatisticsCursorAdvanced(unsigned int time, unsigned int localID,
                                       unsigned int previousTime, unsigned int previousLocalID) {
    return time > previousTime || (time == previousTime && localID > previousLocalID);
}

static CSMessageStatisticsCategory CSStatisticsCategoryForWrap(id wrap, unsigned int type, uint64_t *transferAmountFen) {
    if (type != 49) return CSMessageStatisticsCategoryForTypes(type, 0, 0);
    // These flat native fields come from the validated message-type extension.
    NSUInteger appType = (NSUInteger)CSMessageNativeUnsigned(wrap, @"m_uiAppMsgInnerType");
    NSUInteger paySubtype = 0;
    if (appType == 2000) {
        id payInfo = CSMessageActionNativeObject(wrap, @"m_oWCPayInfoItem");
        paySubtype = (NSUInteger)CSMessageNativeUnsigned(payInfo, @"m_uiPaySubType");
        // The native initial transfer card carries the offered amount. Receipts
        // and unsupported currencies do not supply an amount for this metric.
        if (paySubtype == 1) {
            NSString *description = CSStatisticsNativeString(CSMessageActionNativeObject(payInfo, @"m_nsFeeDesc"));
            NSString *totalFee = CSStatisticsNativeString(CSMessageActionNativeObject(payInfo, @"m_total_fee"));
            NSString *currency = CSStatisticsNativeString(CSMessageActionNativeObject(payInfo, @"m_fee_type"));
            *transferAmountFen = CSMessageStatisticsTransferFen(description, totalFee, currency);
        }
    }
    return CSMessageStatisticsCategoryForTypes(type, appType, paySubtype);
}

@interface CSStatisticsPatEnvelope : NSObject <NSXMLParserDelegate>
@property(nonatomic, strong) NSMutableArray<NSString *> *path;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSMutableString *> *fields;
@property(nonatomic) BOOL seenPat;
@end

@implementation CSStatisticsPatEnvelope
- (instancetype)init {
    if ((self=[super init])) {
        _path=[NSMutableArray array];
        _fields=[NSMutableDictionary dictionary];
    }
    return self;
}
- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)element namespaceURI:(NSString *)uri
    qualifiedName:(NSString *)qualified attributes:(NSDictionary<NSString *, NSString *> *)attributes {
    (void)qualified;
    if (uri.length || self.path.count>=16 ||
        (!self.path.count && (![element isEqual:@"sysmsg"] || ![attributes[@"type"] isEqual:@"pat"]))) {
        [parser abortParsing];
        return;
    }
    if (self.path.count==1 && [element isEqual:@"pat"]) {
        if (self.seenPat) { [parser abortParsing]; return; }
        self.seenPat=YES;
    }
    if ([self.path isEqualToArray:@[@"sysmsg", @"pat"]] &&
        [@[@"fromusername", @"chatusername", @"pattedusername"] containsObject:element]) {
        if (self.fields[element]) { [parser abortParsing]; return; }
        self.fields[element]=[NSMutableString string];
    }
    if (self.path.count==3 && [self.path[1] isEqual:@"pat"] && self.fields[self.path[2]]) {
        [parser abortParsing];
        return;
    }
    [self.path addObject:element];
}
- (void)parser:(NSXMLParser *)parser foundCharacters:(NSString *)text {
    if (self.path.count!=3 || ![self.path[1] isEqual:@"pat"]) return;
    NSMutableString *field=self.fields[self.path[2]];
    if (!field) return;
    if (field.length+text.length>256) { [parser abortParsing]; return; }
    [field appendString:text];
}
- (void)parser:(NSXMLParser *)parser foundCDATA:(NSData *)data {
    NSString *text=[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (text) [self parser:parser foundCharacters:text];
    else [parser abortParsing];
}
- (void)parser:(NSXMLParser *)parser didEndElement:(NSString *)element namespaceURI:(NSString *)uri qualifiedName:(NSString *)qualified {
    (void)parser;
    (void)element;
    (void)uri;
    (void)qualified;
    [self.path removeLastObject];
}
@end

static BOOL CSStatisticsPatUserID(NSString *userID) {
    if (!userID.length || [userID hasSuffix:@"@chatroom"]) return NO;
    static NSCharacterSet *invalid;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *set=[NSCharacterSet.whitespaceAndNewlineCharacterSet mutableCopy];
        [set formUnionWithCharacterSet:NSCharacterSet.controlCharacterSet];
        [set addCharactersInString:@"<>|:"];
        invalid=[set copy];
    });
    return [userID rangeOfCharacterFromSet:invalid].location==NSNotFound;
}

static NSString *CSStatisticsPatSender(id wrap, NSString *conversation, NSString *account) {
    NSString *body=CSStatisticsNativeString(CSMessageActionNativeObject(wrap, @"m_nsContent"));
    if (!body.length || body.length>65536 ||
        [body rangeOfString:@"<!DOCTYPE" options:NSCaseInsensitiveSearch].location!=NSNotFound ||
        [body rangeOfString:@"<!ENTITY" options:NSCaseInsensitiveSearch].location!=NSNotFound) return nil;

    BOOL group=[conversation hasSuffix:@"@chatroom"];
    NSString *prefix=nil;
    NSString *trimmed=[body stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (group && ![trimmed hasPrefix:@"<"] && ![trimmed hasPrefix:@"\uFEFF"]) {
        NSRange separator=[trimmed rangeOfString:@":\n" options:0 range:NSMakeRange(0,MIN(trimmed.length,258UL))];
        if (separator.location==NSNotFound) return nil;
        prefix=[trimmed substringToIndex:separator.location];
        if (!CSStatisticsPatUserID(prefix)) return nil;
        trimmed=[trimmed substringFromIndex:NSMaxRange(separator)];
    }
    NSData *data=[trimmed dataUsingEncoding:NSUTF8StringEncoding];
    if (!data.length || data.length>65536) return nil;
    CSStatisticsPatEnvelope *envelope=[CSStatisticsPatEnvelope new];
    NSXMLParser *parser=[[NSXMLParser alloc] initWithData:data];
    parser.delegate=envelope;
    parser.shouldProcessNamespaces=YES;
    parser.shouldResolveExternalEntities=NO;
    if (![parser parse] || !envelope.seenPat || envelope.path.count) return nil;

    NSString *actor=envelope.fields[@"fromusername"];
    NSString *target=envelope.fields[@"pattedusername"];
    NSString *chat=envelope.fields[@"chatusername"];
    if (!CSStatisticsPatUserID(actor) || !CSStatisticsPatUserID(target) || (prefix && ![prefix isEqual:actor])) return nil;
    NSString *from=CSMessageActionNativeObject(wrap, @"m_nsFromUsr");
    NSString *to=CSMessageActionNativeObject(wrap, @"m_nsToUsr");
    NSString *route=CSStatisticsNativeString(CSMessageActionNativeObject(wrap, @"m_nsSpecifiedChatName"));
    if (route && ![route isEqual:conversation]) return nil;
    if (group) {
        if (![chat isEqual:conversation] || (![from isEqual:conversation] && ![from isEqual:actor]) ||
            (![to isEqual:target] && ![to isEqual:account] && ![to isEqual:conversation])) return nil;
    } else {
        BOOL pair=([actor isEqual:account] && [target isEqual:conversation]) ||
                  ([actor isEqual:conversation] && [target isEqual:account]);
        if (!pair || (![chat isEqual:account] && ![chat isEqual:conversation]) ||
            ![from isEqual:actor] || ![to isEqual:target]) return nil;
    }
    return [actor copy];
}

@interface CSMessageStatisticsNativeReader ()
@property(nonatomic, strong) CSMessageNativeEnvironment *environment;
@property(nonatomic, copy) NSString *conversationID;
@property(nonatomic, copy) NSString *accountID;
@property(nonatomic) NSUInteger epoch;
@property(nonatomic) int64_t startTimestamp;
@property(nonatomic) int64_t endTimestamp;
@property(nonatomic) unsigned int afterTime;
@property(nonatomic) unsigned int afterLocalID;
@property(nonatomic, getter=isFinished) BOOL finished;
@property(nonatomic) NSUInteger unresolvedRecordCount;
@end

@implementation CSMessageStatisticsNativeReader

- (instancetype)initWithConversationID:(NSString *)conversationID accountID:(NSString *)accountID
    epoch:(NSUInteger)epoch startTimestamp:(int64_t)startTimestamp endTimestamp:(int64_t)endTimestamp {
    if ((self = [super init])) {
        _environment = [CSMessageNativeEnvironment new];
        _conversationID = [conversationID copy];
        _accountID = [accountID copy];
        _epoch = epoch;
        _startTimestamp = startTimestamp;
        _endTimestamp = endTimestamp;
    }
    return self;
}

- (BOOL)isCurrent {
    if (!NSThread.isMainThread || !self.accountID.length || !CSBackupIsReady() ||
        CSBackupAccountIsSuspended() || self.epoch != CSBackupAccountEpoch()) return NO;

    NSString *actualAccount = [self.environment currentAccountID];
    return [actualAccount isEqualToString:self.accountID] && self.epoch == CSBackupAccountEpoch() &&
           !CSBackupAccountIsSuspended() && CSBackupIsReady();
}

- (NSString *)senderForWrap:(id)wrap {
    NSString *from = CSStatisticsNativeString(CSMessageActionNativeObject(wrap, @"m_nsFromUsr"));
    NSString *to = CSStatisticsNativeString(CSMessageActionNativeObject(wrap, @"m_nsToUsr"));
    NSString *route = CSStatisticsNativeString(CSMessageActionNativeObject(wrap, @"m_nsSpecifiedChatName"));
    // An explicit chatroom route must agree with the from/to envelope and reader.
    if ([route hasSuffix:@"@chatroom"] && ![route isEqualToString:self.conversationID]) return nil;
    if ([from isEqualToString:self.accountID] && [to isEqualToString:self.conversationID]) {
        return self.accountID;
    }
    if (![from isEqualToString:self.conversationID] || ![to isEqualToString:self.accountID]) return nil;
    if (![self.conversationID hasSuffix:@"@chatroom"]) return from;

    NSString *member = CSStatisticsNativeString(CSMessageActionNativeObject(wrap, @"m_nsRealChatUsr"));
    return [member hasSuffix:@"@chatroom"] ? nil : member;
}

- (NSArray<CSMessageStatisticsRecord *> *)readNextPageWithError:(NSError **)error {
    return [self readNextPageWithTextBodies:NULL error:error];
}

- (NSArray<CSMessageStatisticsRecord *> *)readNextPageWithTextBodies:
    (NSDictionary<NSNumber *, NSString *> **)textBodies error:(NSError **)error {
    if (textBodies) *textBodies = nil;
    if (![self isCurrent]) {
        return CSStatisticsReaderFail(error, CSStatisticsReaderAccountChanged, @"当前微信账号已变化，请重新开始统计。");
    }
    if (self.finished) {
        if (textBodies) *textBodies = @{};
        return @[];
    }
    if (!CSStatisticsHostHasKnownHistorySemantics() || !self.conversationID.length ||
        self.startTimestamp <= 0 || self.endTimestamp <= self.startTimestamp || self.endTimestamp > UINT32_MAX) {
        return CSStatisticsReaderFail(error, CSStatisticsReaderUnsupportedHost, @"当前微信版本或时间范围无法使用已验证的本机消息读取接口。");
    }

    @try {
        id manager = [self.environment serviceNamed:@"CMessageMgr"];
        if (!CSMessageNativeSupports(manager, CSStatisticsHistorySelector, @"@",
                                     @[@"@", @"I", @"I", @"I", @"I", @"I", @"^B"])) {
            return CSStatisticsReaderFail(error, CSStatisticsReaderUnsupportedHost, @"当前微信缺少已验证的本机消息分页接口。");
        }

        // 8.0.81.35 CMessageMgr forwards to CMessageDB's bounded ascending
        // query ordered by (createTime, msgLocalId), with a strict tuple cursor.
        // Use one-second padding at the start and filter the exact range below.
        unsigned int start = (unsigned int)self.startTimestamp - 1;
        unsigned int end = (unsigned int)self.endTimestamp;
        unsigned int previousTime = self.afterTime;
        unsigned int previousLocalID = self.afterLocalID;
        bool hasError = false;
        // Send to the account-bound service wrapper. Its forwarding establishes
        // the native account context. The pointer is used synchronously.
        typedef id (*CSStatisticsReadPage)(id, SEL, id, unsigned int, unsigned int,
                                            unsigned int, unsigned int, unsigned int, bool *);
        id page = ((CSStatisticsReadPage)objc_msgSend)(manager, NSSelectorFromString(CSStatisticsHistorySelector),
            self.conversationID, start, end, previousTime, previousLocalID, CSStatisticsHistoryPageSize, &hasError);
        if (![self isCurrent]) {
            return CSStatisticsReaderFail(error, CSStatisticsReaderAccountChanged, @"读取期间微信账号已变化，请重新开始统计。");
        }
        if (hasError || ![page isKindOfClass:NSArray.class] || [page count] > CSStatisticsHistoryPageSize) {
            return CSStatisticsReaderFail(error, CSStatisticsReaderNativeError, @"微信未返回完整的本机消息分页，请稍后重试。");
        }

        Class wrapClass = NSClassFromString(@"CMessageWrap");
        NSMutableArray<CSMessageStatisticsRecord *> *records = [NSMutableArray arrayWithCapacity:[page count]];
        NSMutableDictionary<NSNumber *, NSString *> *bodies = textBodies ? [NSMutableDictionary dictionary] : nil;
        NSMutableSet<NSNumber *> *seenLocalIDs = textBodies ? [NSMutableSet set] : nil;
        NSUInteger unresolved = 0;
        for (id wrap in page) {
            if (!wrapClass || ![wrap isKindOfClass:wrapClass] ||
                !CSMessageNativeSupports(wrap, @"m_uiMesLocalID", @"I", @[]) ||
                !CSMessageNativeSupports(wrap, @"m_uiCreateTime", @"I", @[]) ||
                !CSMessageNativeSupports(wrap, @"m_uiMessageType", @"I", @[])) {
                return CSStatisticsReaderFail(error, CSStatisticsReaderInvalidPage, @"微信返回了无法识别的本机消息记录。");
            }
            unsigned int localID = [CSMessageNativeInvoke(wrap, @"m_uiMesLocalID", @[]) unsignedIntValue];
            unsigned int time = [CSMessageNativeInvoke(wrap, @"m_uiCreateTime", @[]) unsignedIntValue];
            if (!localID || !time || time < start || time > end ||
                !CSStatisticsCursorAdvanced(time, localID, previousTime, previousLocalID)) {
                return CSStatisticsReaderFail(error, CSStatisticsReaderInvalidPage, @"微信消息分页游标未正确前进，本次统计已停止。");
            }
            // Every native row advances the tuple, even when excluded by the
            // time/category policy. A page of system records is not the end.
            previousTime = time;
            previousLocalID = localID;
            if ((int64_t)time < self.startTimestamp || (int64_t)time >= self.endTimestamp) continue;

            unsigned int type = [CSMessageNativeInvoke(wrap, @"m_uiMessageType", @[]) unsignedIntValue];
            NSString *sender = nil;
            uint64_t transferAmountFen = 0;
            CSMessageStatisticsCategory category = CSMessageStatisticsCategoryOther;
            if (type==10002) {
                sender=CSStatisticsPatSender(wrap,self.conversationID,self.accountID);
                if (!sender) continue;
                category=CSMessageStatisticsCategoryTap;
            } else {
                if (!CSMessageStatisticsIsOrdinaryMessageType(type)) continue;
                sender=[self senderForWrap:wrap];
                if (sender) category=CSStatisticsCategoryForWrap(wrap,type,&transferAmountFen);
            }
            if (!sender) {
                unresolved++;
                continue;
            }
            CSMessageStatisticsTextSignals signals = 0;
            NSString *text = nil;
            if (type==1) {
                text=CSStatisticsNativeString(CSMessageActionNativeObject(wrap,@"m_nsContent"));
                if ([self.conversationID hasSuffix:@"@chatroom"]) {
                    NSString *prefix=[sender stringByAppendingString:@":\n"];
                    if ([text hasPrefix:prefix]) text=[text substringFromIndex:prefix.length];
                }
                signals=CSMessageStatisticsTextSignalsForText(text);
            }
            uint64_t serverID = CSMessageNativeUnsigned(wrap, @"m_n64MesSvrID");
            [records addObject:[[CSMessageStatisticsRecord alloc] initWithSenderID:sender timestamp:time localID:localID
                                        serverID:serverID category:category textSignals:signals transferAmountFen:transferAmountFen]];
            if (bodies) {
                NSNumber *key = @(localID);
                if ([seenLocalIDs containsObject:key]) {
                    [bodies removeObjectForKey:key];
                } else {
                    [seenLocalIDs addObject:key];
                    if (text.length) bodies[key] = [text copy];
                }
            }
        }

        if (![self isCurrent]) {
            return CSStatisticsReaderFail(error, CSStatisticsReaderAccountChanged, @"读取期间微信账号已变化，请重新开始统计。");
        }
        self.afterTime = previousTime;
        self.afterLocalID = previousLocalID;
        self.unresolvedRecordCount += unresolved;
        self.finished = [page count] == 0;
        if (textBodies) *textBodies = [bodies copy];
        return [records copy];
    } @catch (__unused NSException *exception) {
        return CSStatisticsReaderFail(error, CSStatisticsReaderNativeError, @"微信原生消息接口读取失败，请稍后重试。");
    }
}

- (NSString *)displayNameForUserID:(NSString *)userID prefersRemark:(BOOL)prefersRemark {
    if (!userID.length || ![self isCurrent]) return nil;
    @try {
        id manager = [self.environment serviceNamed:@"CContactMgr"];
        id contact = nil;
        if (CSMessageNativeSupports(manager, @"getContactByName:", @"@", @[@"@"])) {
            contact = CSMessageNativeInvoke(manager, @"getContactByName:", @[userID]);
        }
        BOOL isSelf = [userID isEqualToString:self.accountID];
        id selfContact = nil;
        if (isSelf && !CSStatisticsMatchesContact(contact, userID) && [self isCurrent]) {
            selfContact = CSMessageActionNativeObject(manager, @"getSelfContact");
            contact = selfContact;
        }
        if (!CSStatisticsMatchesContact(contact, userID) || ![self isCurrent]) return nil;
        if (prefersRemark && !isSelf) {
            NSString *remark = CSStatisticsDisplayName(CSMessageActionNativeObject(contact, @"m_nsRemark"));
            if (remark) return [self isCurrent] ? [remark copy] : nil;
        }

        if ([self.conversationID hasSuffix:@"@chatroom"] && ![userID hasSuffix:@"@chatroom"] && [self isCurrent]) {
            @try {
                id room = CSGroupChatRoomContact(self.conversationID);
                NSString *aliasSelector = @"getChatRoomMembrGroupNickName:";
                // The native room logic passes a member CContact to this group-only nickname getter.
                if (CSStatisticsMatchesContact(room, self.conversationID) && [self isCurrent] &&
                    CSMessageNativeSupports(room, aliasSelector, @"@", @[@"@"])) {
                    NSString *alias = CSStatisticsDisplayName(CSMessageNativeInvoke(room, aliasSelector, @[contact]));
                    if (alias) return [self isCurrent] ? [alias copy] : nil;
                }
            } @catch (__unused NSException *exception) {}
        }
        if (![self isCurrent]) return nil;
        NSString *nickname = CSStatisticsDisplayName(CSMessageActionNativeObject(contact, @"m_nsNickName"));
        if (!nickname && isSelf && !selfContact && [self isCurrent]) {
            selfContact = CSMessageActionNativeObject(manager, @"getSelfContact");
            if (CSStatisticsMatchesContact(selfContact, userID)) {
                nickname = CSStatisticsDisplayName(CSMessageActionNativeObject(selfContact, @"m_nsNickName"));
            }
        }
        return [self isCurrent] ? [nickname copy] : nil;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

- (NSString *)conversationDisplayNamePreferringRemark:(BOOL)prefersRemark {
    return [self displayNameForUserID:self.conversationID prefersRemark:prefersRemark];
}

- (NSDictionary<NSString *, NSString *> *)currentRosterWithError:(NSError **)error {
    if (![self isCurrent]) {
        return CSStatisticsReaderFail(error, CSStatisticsReaderAccountChanged, @"当前微信账号已变化，请重新开始统计。");
    }
    @try {
        id room = CSGroupChatRoomContact(self.conversationID);
        NSSet<NSString *> *members = CSGroupChatMemberIDs(self.conversationID);
        // The group manager exposes the on-device roster snapshot. Do not
        // claim a roster when the current account is absent from that snapshot.
        if (!room || ![members containsObject:self.accountID]) {
            return CSStatisticsReaderFail(error, CSStatisticsReaderRosterUnavailable, @"本机暂时无法确认该群的当前成员名单。");
        }
        NSMutableDictionary<NSString *, NSString *> *roster = [NSMutableDictionary dictionaryWithCapacity:members.count];
        for (NSString *member in members) {
            roster[member] = member;
        }
        if (![self isCurrent]) {
            return CSStatisticsReaderFail(error, CSStatisticsReaderAccountChanged, @"读取群成员期间微信账号已变化，请重新开始统计。");
        }
        return [roster copy];
    } @catch (__unused NSException *exception) {
        return CSStatisticsReaderFail(error, CSStatisticsReaderRosterUnavailable, @"微信未返回可用的本机群成员名单。");
    }
}

@end
