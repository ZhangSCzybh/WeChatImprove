#import <Foundation/Foundation.h>
#import "CSFriendRelationshipClassifier.h"

static NSUInteger checks, failures;
static void Check(BOOL value, NSString *message) {
    checks++;
    if (!value) { failures++; fprintf(stderr, "FAIL: %s\n", message.UTF8String); }
}
static void Expect(NSDictionary *payload, BOOL failed, CSFriendRelationshipStatus status, NSString *message) {
    Check([CSFriendRelationshipClassify(payload, failed)[@"status"] integerValue] == status, message);
}

int main(void) { @autoreleasepool {
    Expect(@{@"wx_error_type": @0, @"retcode": @0}, NO, CSFriendRelationshipStatusMutual, @"typed success");
    Expect(@{@"wx_error_type": @" 0 ", @"retcode": @"000"}, NO, CSFriendRelationshipStatusMutual, @"integer normalization");
    Expect(@{@"wx_error_type": @0, @"retmsg": @"OK"}, NO, CSFriendRelationshipStatusMutual, @"explicit successful wx status and ok");
    Expect(@{@"wx_error_type": @0, @"req_key": @"fixture"}, NO, CSFriendRelationshipStatusMutual, @"request key with explicit successful wx status");
    Expect(@{@"retcode": @0}, NO, CSFriendRelationshipStatusMutual, @"structured success allows omitted wx error type");
    Expect(@{@"req_key": @"fixture"}, NO, CSFriendRelationshipStatusMutual, @"request key allows omitted wx error type");
    Expect(@{@"retmsg": @"ok"}, NO, CSFriendRelationshipStatusMutual, @"native ok reply permits omitted wx error type");
    Expect(@{@"retmsg": @" OK "}, NO, CSFriendRelationshipStatusMutual, @"native ok reply normalization without wx error type");
    Expect(@{@"retcode": @500, @"req_key": @"fixture", @"retmsg": @"ok"}, NO, CSFriendRelationshipStatusUnknown, @"contradictory failure wins with omitted wx error type");
    Expect(@{@"wx_error_type": NSNull.null, @"retcode": @0}, NO, CSFriendRelationshipStatusUnknown, @"null wx error type");
    Expect(@{@"wx_error_type": @"garbage", @"retcode": @0}, NO, CSFriendRelationshipStatusUnknown, @"malformed wx error type");
    Expect(@{@"wx_error_type": @NO, @"retcode": @0}, NO, CSFriendRelationshipStatusUnknown, @"boolean wx error type");
    Expect(@{@"wx_error_type": @0, @"retcode": @"0junk"}, NO, CSFriendRelationshipStatusUnknown, @"partial integer rejected");
    Expect(@{@"wx_error_type": @0, @"retcode": @0.5}, NO, CSFriendRelationshipStatusUnknown, @"fractional return code rejected");
    Expect(@{@"wx_error_type": @0, @"retcode": @500, @"retmsg": @"ok"}, NO, CSFriendRelationshipStatusUnknown, @"ok cannot override failing code");
    Expect(@{@"wx_error_type": @1, @"retcode": @0, @"req_key": @"fixture"}, NO, CSFriendRelationshipStatusUnknown, @"wx error defeats success signals");
    Expect(@{@"wx_error_type": @0, @"retcode": @0}, YES, CSFriendRelationshipStatusUnknown, @"transport failure defeats successful body");
    Expect(@{@"retcode": @268502017}, NO, CSFriendRelationshipStatusRemovedOrBlocked, @"first relation code");
    Expect(@{@"retcode": @"268502022", @"retmsg": @"ok"}, NO, CSFriendRelationshipStatusRemovedOrBlocked, @"second relation code defeats misleading ok");
    for (NSNumber *code in @[@269589515, @50027174, @268496918, @268502058, @268442210]) {
        Expect(@{@"retcode": code}, NO, CSFriendRelationshipStatusAccountAbnormal, @"known account anomaly code");
    }
    Expect(@{@"retcode": @123, @"retmsg": @"收款受限，需实名"}, NO, CSFriendRelationshipStatusUnknown, @"broad payment text cannot classify counterpart");
    Expect(@{@"retcode": @123, @"retmsg": @"非好友"}, NO, CSFriendRelationshipStatusUnknown, @"relationship wording needs recognized structured code");
    Expect(@{@"wx_error_type": @412, @"retcode": @268502017}, NO, CSFriendRelationshipStatusUnknown, @"sender restriction wins over counterpart code");
    Check([CSFriendRelationshipClassify(@{@"wx_error_type": @412}, NO)[@"pause"] boolValue], @"sender restriction pauses batch");
    NSDictionary *rate = CSFriendRelationshipClassify(@{@"wx_error_type": @0, @"retcode": @-1}, NO);
    Check([rate[@"pause"] boolValue] && [rate[@"rateLimited"] boolValue], @"frequency pauses batch");
    rate = CSFriendRelationshipClassify(@{@"retcode": @-1}, NO);
    Check([rate[@"pause"] boolValue] && [rate[@"rateLimited"] boolValue], @"frequency with omitted wx error type pauses batch");
    rate = CSFriendRelationshipClassify(@{@"retmsg": @"RATE LIMIT reached"}, NO);
    Check([rate[@"rateLimited"] boolValue], @"case insensitive rate limit wording");
    Expect(@{@"retcode": @268502017, @"xiaowei_local_err": @YES}, NO, CSFriendRelationshipStatusUnknown, @"local failure overrides business code");
    NSDictionary *result = CSFriendRelationshipClassify(@{@"retcode": @123, @"retmsg": @" ok ", @"wx_error_msg": @"原始错误",
                                                        @"showmessage": @{@"wording": @"次要错误"}}, NO);
    Check([result[@"detail"] isEqual:@"原始错误"], @"wx error wording after ok");
    result = CSFriendRelationshipClassify(@{@"retmsg": @"原始错误", @"wx_error_msg": @"次要错误"}, NO);
    Check([result[@"detail"] isEqual:@"原始错误"], @"retmsg wording first");
    result = CSFriendRelationshipClassify(@{@"showmessage": @{@"wording": @"正文", @"title": @"标题"}}, NO);
    Check([result[@"detail"] isEqual:@"正文"], @"showmessage wording before title");
    result = CSFriendRelationshipClassify(@{@"showmessage": @{@"wording": @[], @"title": @"标题"}}, NO);
    Check([result[@"detail"] isEqual:@"标题"], @"malformed wording falls back to title");
    Expect((id)NSNull.null, NO, CSFriendRelationshipStatusUnknown, @"malformed payload");
    Expect(@{}, NO, CSFriendRelationshipStatusUnknown, @"empty response");
    fprintf(stdout, "Friend relationship classifier: %lu checks, %lu failures\n", (unsigned long)checks, (unsigned long)failures);
    return failures ? 1 : 0;
} }
