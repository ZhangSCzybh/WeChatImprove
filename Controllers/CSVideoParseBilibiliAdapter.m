#import "CSVideoParseBilibiliAdapter.h"

static NSDictionary *CSBilibiliDictionary(id object) {
    return [object isKindOfClass:NSDictionary.class] ? object : nil;
}

static NSURLComponents *CSBilibiliComponents(NSURL *URL) {
    NSURLComponents *parts = [NSURLComponents componentsWithURL:URL resolvingAgainstBaseURL:NO];
    NSString *host = parts.host.lowercaseString;
    if (![parts.scheme.lowercaseString isEqual:@"https"] || parts.user || parts.password ||
        (parts.port && parts.port.integerValue != 443) ||
        !([host isEqual:@"bilibili.com"] || [host hasSuffix:@".bilibili.com"])) return nil;
    return parts;
}

static NSURLQueryItem *CSBilibiliVideoID(NSURLComponents *parts) {
    NSArray<NSString *> *path = parts.URL.pathComponents;
    if (path.count != 3 || ![path[1] isEqual:@"video"]) return nil;
    NSString *videoID = path[2];
    if ([videoID hasPrefix:@"BV"] && videoID.length == 12) {
        NSCharacterSet *lettersAndNumbers = [NSCharacterSet characterSetWithCharactersInString:
            @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"];
        if ([videoID rangeOfCharacterFromSet:lettersAndNumbers.invertedSet].location == NSNotFound)
            return [NSURLQueryItem queryItemWithName:@"bvid" value:videoID];
    }
    if ([videoID hasPrefix:@"av"] && videoID.length > 2 && videoID.length <= 21) {
        NSString *aid = [videoID substringFromIndex:2];
        NSCharacterSet *digits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"];
        if (aid.longLongValue > 0 && [aid rangeOfCharacterFromSet:digits.invertedSet].location == NSNotFound)
            return [NSURLQueryItem queryItemWithName:@"aid" value:aid];
    }
    return nil;
}

static NSURL *CSBilibiliAPIURL(NSString *path, NSArray<NSURLQueryItem *> *query) {
    NSURLComponents *api = [NSURLComponents new];
    api.scheme = @"https";
    api.host = @"api.bilibili.com";
    api.path = path;
    api.queryItems = query;
    return api.URL;
}

NSURL *CSVideoParseBilibiliMetadataURL(NSURL *resolvedURL) {
    NSURLQueryItem *videoID = CSBilibiliVideoID(CSBilibiliComponents(resolvedURL));
    return videoID ? CSBilibiliAPIURL(@"/x/web-interface/view", @[videoID]) : nil;
}

static NSDictionary *CSBilibiliAPIData(NSData *bytes) {
    NSDictionary *response = CSBilibiliDictionary([NSJSONSerialization JSONObjectWithData:bytes options:0 error:NULL]);
    return [response[@"code"] isEqual:@0] ? CSBilibiliDictionary(response[@"data"]) : nil;
}

NSURL *CSVideoParseBilibiliPlaybackURL(NSData *metadata, NSURL *resolvedURL) {
    NSURLComponents *source = CSBilibiliComponents(resolvedURL);
    NSURLQueryItem *videoID = CSBilibiliVideoID(source);
    if (!videoID) return nil;
    NSDictionary *data = CSBilibiliAPIData(metadata);
    id cid = data[@"cid"];
    for (NSURLQueryItem *query in source.queryItems) {
        if (![query.name isEqual:@"p"]) continue;
        NSInteger pageIndex = query.value.integerValue;
        NSString *normalizedIndex = [NSString stringWithFormat:@"%ld", (long)pageIndex];
        if (pageIndex < 1 || ![query.value isEqual:normalizedIndex]) return nil;
        id pages = data[@"pages"];
        if (![pages isKindOfClass:NSArray.class] || (NSUInteger)pageIndex > [pages count]) return nil;
        NSDictionary *page = CSBilibiliDictionary(pages[(NSUInteger)pageIndex - 1]);
        cid = page[@"cid"];
        break;
    }
    if (![cid isKindOfClass:NSNumber.class] || [cid longLongValue] < 1) return nil;
    if ([videoID.name isEqual:@"aid"]) videoID = [NSURLQueryItem queryItemWithName:@"avid" value:videoID.value];
    // The anonymous playback endpoint returns a single self-contained MP4 at quality 16.
    return CSBilibiliAPIURL(@"/x/player/playurl", @[videoID, [NSURLQueryItem queryItemWithName:@"cid" value:[cid stringValue]],
        [NSURLQueryItem queryItemWithName:@"qn" value:@"16"], [NSURLQueryItem queryItemWithName:@"fnval" value:@"0"],
        [NSURLQueryItem queryItemWithName:@"fnver" value:@"0"], [NSURLQueryItem queryItemWithName:@"fourk" value:@"0"]]);
}

static NSData *CSBilibiliEmbeddedPlayInfo(NSData *page) {
    NSString *HTML = [[NSString alloc] initWithData:page encoding:NSUTF8StringEncoding];
    if (!HTML) return nil;
    NSRange marker = [HTML rangeOfString:@"window.__playinfo__"];
    if (marker.location == NSNotFound) return nil;
    NSScanner *scanner = [NSScanner scannerWithString:HTML];
    scanner.scanLocation = NSMaxRange(marker);
    if (![scanner scanString:@"=" intoString:NULL]) return nil;
    NSUInteger start = scanner.scanLocation;
    NSCharacterSet *spaces = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    while (start < HTML.length && [spaces characterIsMember:[HTML characterAtIndex:start]]) start++;
    if (start >= HTML.length || [HTML characterAtIndex:start] != '{') return nil;
    NSUInteger depth = 0;
    BOOL quoted = NO, escaped = NO;
    for (NSUInteger offset = start; offset < HTML.length; offset++) {
        unichar character = [HTML characterAtIndex:offset];
        if (quoted) {
            if (escaped) escaped = NO;
            else if (character == '\\') escaped = YES;
            else if (character == '"') quoted = NO;
            continue;
        }
        if (character == '"') quoted = YES;
        else if (character == '{') depth++;
        else if (character == '}' && --depth == 0) {
            return [[HTML substringWithRange:NSMakeRange(start, offset - start + 1)] dataUsingEncoding:NSUTF8StringEncoding];
        }
    }
    return nil;
}

NSArray<NSDictionary *> *CSVideoParseBilibiliItems(NSData *page, NSURL *resolvedURL) {
    if (!CSBilibiliVideoID(CSBilibiliComponents(resolvedURL)) || !page.length) return nil;
    NSDictionary *payload = CSBilibiliAPIData(page);
    if (!payload) {
        NSData *embedded = CSBilibiliEmbeddedPlayInfo(page);
        payload = embedded ? CSBilibiliAPIData(embedded) : nil;
    }
    id preview = payload[@"is_preview"];
    if ([preview respondsToSelector:@selector(boolValue)] && [preview boolValue]) return nil;
    id segments = payload[@"durl"];
    if (![segments isKindOfClass:NSArray.class] || [segments count] != 1) return nil;
    NSDictionary *segment = CSBilibiliDictionary([segments firstObject]);
    id URLString = segment[@"url"];
    if (![URLString isKindOfClass:NSString.class] || ![URLString length]) return nil;
    NSURLComponents *media = [NSURLComponents componentsWithString:URLString];
    if (![media.scheme.lowercaseString isEqual:@"https"] || !media.host.length || media.user || media.password) return nil;
    NSURL *URL = media.URL;
    return URL ? @[@{@"remote": URL, @"video": @YES}] : nil;
}
