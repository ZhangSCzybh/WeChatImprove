#import "CSFriendRelationshipClassifier.h"

static NSString *CSFRText(id value) {
    if (![value isKindOfClass:NSString.class]) return @"";
    return [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static NSString *CSFRInteger(id value) {
    if ([value isKindOfClass:NSNumber.class]) {
        if (CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) return nil;
        value = [value stringValue];
    }
    NSString *text = CSFRText(value);
    if (!text.length) return nil;
    NSScanner *scanner = [NSScanner scannerWithString:text];
    long long number = 0;
    if (![scanner scanLongLong:&number] || !scanner.isAtEnd) return nil;
    return [NSString stringWithFormat:@"%lld", number];
}

static NSString *CSFRReason(NSDictionary *payload) {
    NSString *message = CSFRText(payload[@"retmsg"]);
    if (message.length && [message caseInsensitiveCompare:@"ok"] != NSOrderedSame) return message;
    message = CSFRText(payload[@"wx_error_msg"]);
    if (message.length) return message;
    NSDictionary *showMessage = payload[@"showmessage"];
    if (![showMessage isKindOfClass:NSDictionary.class]) return @"";
    message = CSFRText(showMessage[@"wording"]);
    return message.length ? message : CSFRText(showMessage[@"title"]);
}

static BOOL CSFRContainsAny(NSString *text, NSArray<NSString *> *words) {
    for (NSString *word in words) {
        if ([text rangeOfString:word options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    }
    return NO;
}

static NSDictionary *CSFRResult(CSFriendRelationshipStatus status, NSString *detail, NSString *code,
                               BOOL pause, BOOL rateLimited) {
    NSMutableDictionary *result = [@{@"status": @(status), @"detail": detail,
                                     @"pause": @(pause), @"rateLimited": @(rateLimited)} mutableCopy];
    if (code.length) result[@"code"] = code;
    return [result copy];
}

NSDictionary *CSFriendRelationshipClassify(NSDictionary *payload, BOOL transportFailed) {
    if (![payload isKindOfClass:NSDictionary.class]) payload = @{};
    NSString *code = CSFRInteger(payload[@"retcode"]);
    NSString *errorType = CSFRInteger(payload[@"wx_error_type"]);
    NSString *reason = CSFRReason(payload);

    if (transportFailed) {
        return CSFRResult(CSFriendRelationshipStatusUnknown,
                          reason.length ? reason : @"网络或微信接口异常，请稍后复查。", code, NO, NO);
    }
    if ([errorType isEqualToString:@"412"]) {
        return CSFRResult(CSFriendRelationshipStatusUnknown,
                          reason.length ? reason : @"当前账号的微信支付受限，请处理后继续。", code, YES, NO);
    }
    if ((payload[@"wx_error_type"] && !errorType) || (payload[@"retcode"] && !code)) {
        return CSFRResult(CSFriendRelationshipStatusUnknown,
                          reason.length ? reason : @"微信返回了无法识别的检测结果。", code, NO, NO);
    }
    if ([payload[@"xiaowei_local_err"] isKindOfClass:NSNumber.class] && [payload[@"xiaowei_local_err"] boolValue]) {
        return CSFRResult(CSFriendRelationshipStatusUnknown,
                          reason.length ? reason : @"微信接口暂不可用，请稍后复查。", code, NO, NO);
    }

    BOOL rateLimited = CSFRContainsAny(reason, @[@"过于频繁", @"操作频繁", @"请求频繁", @"频率限制",
                                               @"操作太频繁", @"too frequently", @"rate limit"]);
    rateLimited = rateLimited || ((!payload[@"wx_error_type"] || [errorType isEqualToString:@"0"]) &&
                                  [code isEqualToString:@"-1"]);
    if (rateLimited) {
        return CSFRResult(CSFriendRelationshipStatusUnknown,
                          reason.length ? reason : @"微信请求频繁，已暂停检测，请稍后继续。", code, YES, YES);
    }

    if ([@[@"268502017", @"268502022"] containsObject:code]) {
        return CSFRResult(CSFriendRelationshipStatusRemovedOrBlocked,
                          reason.length ? reason : @"已被对方删除或拉黑。", code, NO, NO);
    }
    if ([@[@"269589515", @"50027174", @"268496918", @"268502058", @"268442210"] containsObject:code]) {
        return CSFRResult(CSFriendRelationshipStatusAccountAbnormal,
                          reason.length ? reason : @"对方账号或支付异常，建议复查。", code, NO, NO);
    }

    BOOL explicitFailure = code && ![code isEqualToString:@"0"];
    BOOL success = [code isEqualToString:@"0"] ||
        [CSFRText(payload[@"retmsg"]) caseInsensitiveCompare:@"ok"] == NSOrderedSame ||
        (!code && CSFRText(payload[@"req_key"]).length > 0);
    BOOL successType = !payload[@"wx_error_type"] || [errorType isEqualToString:@"0"];
    if (successType && !explicitFailure && success) {
        return CSFRResult(CSFriendRelationshipStatusMutual, @"互为好友", code ?: @"0", NO, NO);
    }

    return CSFRResult(CSFriendRelationshipStatusUnknown,
                      reason.length ? reason : @"暂时无法确认好友关系，请稍后复查。", code, NO, NO);
}
