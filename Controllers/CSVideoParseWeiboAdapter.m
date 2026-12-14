#import "CSVideoParseWeiboAdapter.h"

static NSDictionary *CSWeiboDictionary(id value) {
    return [value isKindOfClass:NSDictionary.class] ? value : nil;
}

static NSString *CSWeiboIdentifier(id value) {
    if ([value isKindOfClass:NSNumber.class]) value = [value stringValue];
    if (![value isKindOfClass:NSString.class] || [value length] < 3 || [value length] > 22) return nil;
    NSCharacterSet *characters = [NSCharacterSet characterSetWithCharactersInString:
        @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"];
    return [value rangeOfCharacterFromSet:characters.invertedSet].location == NSNotFound ? value : nil;
}

static BOOL CSWeiboHostMatches(NSString *host, NSString *domain) {
    return [host isEqualToString:domain] || [host hasSuffix:[@"." stringByAppendingString:domain]];
}

static NSString *CSWeiboSourceID(NSURL *source) {
    NSURLComponents *parts = [NSURLComponents componentsWithURL:source resolvingAgainstBaseURL:NO];
    NSString *scheme = parts.scheme.lowercaseString;
    NSString *host = parts.host.lowercaseString;
    if (!([scheme isEqual:@"https"] || [scheme isEqual:@"http"]) || parts.user || parts.password ||
        (parts.port && ![parts.port isEqual:[scheme isEqual:@"https"] ? @443 : @80]) ||
        !(CSWeiboHostMatches(host, @"weibo.com") || CSWeiboHostMatches(host, @"weibo.cn"))) return nil;
    NSArray<NSString *> *path = parts.URL.pathComponents;
    if (path.count != 3) return nil;
    if ([path[1] isEqual:@"statuses"] && [path[2] isEqual:@"show"]) {
        for (NSURLQueryItem *item in parts.queryItems)
            if ([item.name isEqual:@"id"]) return CSWeiboIdentifier(item.value);
        return nil;
    }
    if ([path[1] isEqual:@"detail"] || [path[1] isEqual:@"status"]) return CSWeiboIdentifier(path[2]);
    NSCharacterSet *digits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"];
    if ([path[1] rangeOfCharacterFromSet:digits.invertedSet].location != NSNotFound) return nil;
    return CSWeiboIdentifier(path[2]);
}

NSURL *CSVideoParseWeiboStatusURL(NSURL *source) {
    NSString *identifier = CSWeiboSourceID(source);
    if (!identifier) return nil;
    NSURLComponents *request = [NSURLComponents componentsWithString:@"https://m.weibo.cn/statuses/show"];
    request.queryItems = @[[NSURLQueryItem queryItemWithName:@"id" value:identifier]];
    return request.URL;
}

static NSString *CSWeiboOID(NSString *value) {
    if (![value hasPrefix:@"1034:"] || value.length < 6 || value.length > 27) return nil;
    NSString *number = [value substringFromIndex:5];
    NSCharacterSet *digits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"];
    return [number rangeOfCharacterFromSet:digits.invertedSet].location == NSNotFound ? value : nil;
}

NSString *CSVideoParseWeiboVideoID(NSURL *source) {
    NSURLComponents *parts = [NSURLComponents componentsWithURL:source resolvingAgainstBaseURL:NO];
    NSString *scheme = parts.scheme.lowercaseString;
    NSString *host = parts.host.lowercaseString;
    if (!([scheme isEqual:@"https"] || [scheme isEqual:@"http"]) || parts.user || parts.password ||
        (parts.port && ![parts.port isEqual:[scheme isEqual:@"https"] ? @443 : @80])) return nil;
    if ([host isEqual:@"video.weibo.com"] && [parts.path isEqual:@"/show"]) {
        for (NSURLQueryItem *item in parts.queryItems)
            if ([item.name isEqual:@"fid"]) return CSWeiboOID(item.value);
    }
    if ([host isEqual:@"h5.video.weibo.com"]) {
        if ([parts.path hasPrefix:@"/show/"]) return CSWeiboOID(parts.URL.lastPathComponent);
        if ([parts.path isEqual:@"/api/component"]) {
            for (NSURLQueryItem *item in parts.queryItems)
                if ([item.name isEqual:@"page"] && [item.value hasPrefix:@"/show/"])
                    return CSWeiboOID([item.value substringFromIndex:6]);
        }
    }
    if (([host isEqual:@"weibo.com"] || [host isEqual:@"www.weibo.com"]) && [parts.path hasPrefix:@"/tv/show/"])
        return CSWeiboOID(parts.URL.lastPathComponent);
    return nil;
}

static NSURL *CSWeiboMediaURL(id value) {
    if (![value isKindOfClass:NSString.class] || ![value length] || [value length] > 8192) return nil;
    NSString *address = [value hasPrefix:@"//"] ? [@"https:" stringByAppendingString:value] : value;
    NSURLComponents *parts = [NSURLComponents componentsWithString:address];
    NSString *host = parts.host.lowercaseString;
    if (parts.user || parts.password ||
        !(CSWeiboHostMatches(host, @"sinaimg.cn") || CSWeiboHostMatches(host, @"sinaimg.com") ||
          CSWeiboHostMatches(host, @"weibocdn.com"))) return nil;
    if ([parts.scheme.lowercaseString isEqual:@"http"] && (!parts.port || [parts.port isEqual:@80])) {
        parts.scheme = @"https";
        parts.port = nil;
    }
    if (![parts.scheme.lowercaseString isEqual:@"https"] || (parts.port && ![parts.port isEqual:@443])) return nil;
    if ([@[@"m3u8", @"mpd"] containsObject:parts.path.pathExtension.lowercaseString]) return nil;
    parts.fragment = nil;
    return parts.URL;
}

static NSURL *CSWeiboLivePhotoURL(id value) {
    NSURL *direct = CSWeiboMediaURL(value);
    if (direct) return direct;
    if (![value isKindOfClass:NSString.class] || ![value length] || [value length] > 8192) return nil;
    NSURLComponents *parts = [NSURLComponents componentsWithString:value];
    if (![parts.scheme.lowercaseString isEqual:@"https"] || ![parts.host.lowercaseString isEqual:@"video.weibo.com"] ||
        ![parts.path isEqual:@"/media/play"] || parts.user || parts.password ||
        (parts.port && ![parts.port isEqual:@443])) return nil;
    for (NSURLQueryItem *item in parts.queryItems)
        if ([item.name isEqual:@"livephoto"] && item.value.length) return parts.URL;
    return nil;
}

static NSDictionary *CSWeiboRenderStatus(NSData *page) {
    NSString *html = [[NSString alloc] initWithData:page encoding:NSUTF8StringEncoding];
    NSRange marker = [html rangeOfString:@"$render_data"];
    if (!html.length || marker.location == NSNotFound) return nil;
    NSScanner *scanner = [NSScanner scannerWithString:html];
    scanner.scanLocation = NSMaxRange(marker);
    if (![scanner scanString:@"=" intoString:NULL]) return nil;
    NSCharacterSet *whitespace = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSUInteger start = scanner.scanLocation;
    while (start < html.length && [whitespace characterIsMember:[html characterAtIndex:start]]) start++;
    if (start >= html.length || [html characterAtIndex:start] != '[') return nil;
    NSUInteger depth = 0;
    BOOL quoted = NO, escaped = NO;
    for (NSUInteger position = start; position < html.length; position++) {
        unichar character = [html characterAtIndex:position];
        if (quoted) {
            if (escaped) escaped = NO;
            else if (character == '\\') escaped = YES;
            else if (character == '"') quoted = NO;
        } else if (character == '"') {
            quoted = YES;
        } else if (character == '[') {
            depth++;
        } else if (character == ']' && --depth == 0) {
            NSString *json = [html substringWithRange:NSMakeRange(start, position - start + 1)];
            id entries = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
            if (![entries isKindOfClass:NSArray.class] || [entries count] != 1) return nil;
            return CSWeiboDictionary(CSWeiboDictionary([entries firstObject])[@"status"]);
        }
    }
    return nil;
}

static NSURL *CSWeiboPostVideo(NSDictionary *post) {
    NSDictionary *page = CSWeiboDictionary(post[@"page_info"]);
    if (![page[@"type"] isEqual:@"video"] && ![page[@"object_type"] isEqual:@"video"]) return nil;
    NSDictionary *urls = CSWeiboDictionary(page[@"urls"]);
    NSDictionary *media = CSWeiboDictionary(page[@"media_info"]);
    return CSWeiboMediaURL(urls[@"mp4_720p_mp4"]) ?: CSWeiboMediaURL(media[@"stream_url_hd"]) ?:
        CSWeiboMediaURL(urls[@"mp4_hd_mp4"]) ?: CSWeiboMediaURL(media[@"stream_url"]) ?:
        CSWeiboMediaURL(urls[@"mp4_ld_mp4"]);
}

static NSURL *CSWeiboComponentVideo(NSDictionary *response, NSString *expectedID) {
    if (!([response[@"code"] isEqual:@"100000"] || [response[@"code"] isEqual:@100000])) return nil;
    NSDictionary *component = CSWeiboDictionary(CSWeiboDictionary(response[@"data"])[@"Component_Play_Playinfo"]);
    if (![component[@"oid"] isEqual:expectedID] || ![component[@"object_type"] isEqual:@"video"]) return nil;
    id paid = component[@"is_paid"];
    if ([paid respondsToSelector:@selector(boolValue)] && [paid boolValue]) return nil;
    NSDictionary *urls = CSWeiboDictionary(component[@"urls"]);
    for (NSString *label in @[@"超清 2K", @"高清 1080P", @"高清 720P", @"标清 480P"]) {
        NSURL *candidate = CSWeiboMediaURL(urls[label]);
        if (candidate) return candidate;
    }
    return CSWeiboMediaURL(component[@"stream_url"]);
}

NSArray<NSDictionary *> *CSVideoParseWeiboItems(NSData *page, NSURL *resolvedURL) {
    NSString *componentID = CSVideoParseWeiboVideoID(resolvedURL);
    NSString *expectedID = componentID ?: CSWeiboSourceID(resolvedURL);
    if (!expectedID || !page.length || page.length > 8 * 1024 * 1024) return nil;
    NSDictionary *response = CSWeiboDictionary([NSJSONSerialization JSONObjectWithData:page options:0 error:NULL]);
    if (componentID) {
        NSURL *video = CSWeiboComponentVideo(response, componentID);
        return video ? @[@{@"remote":video, @"video":@YES}] : nil;
    }
    NSDictionary *post = response ? ([response[@"ok"] isEqual:@1] ? CSWeiboDictionary(response[@"data"]) : nil) :
        CSWeiboRenderStatus(page);
    BOOL matches = NO;
    for (NSString *field in @[@"id", @"mid", @"idstr", @"bid", @"mblogid"])
        if ([CSWeiboIdentifier(post[field]) isEqualToString:expectedID]) { matches = YES; break; }
    if (!matches) return nil;

    id photos = post[@"pics"];
    if ([photos isKindOfClass:NSArray.class] && [photos count] > 100) return nil;
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    NSMutableSet<NSURL *> *seen = [NSMutableSet set];
    for (id entry in [photos isKindOfClass:NSArray.class] ? photos : @[]) {
        NSDictionary *image = CSWeiboDictionary(entry);
        BOOL video = [image[@"type"] isEqual:@"video"];
        BOOL live = [image[@"type"] isEqual:@"livephoto"];
        NSURL *motion = live ? CSWeiboLivePhotoURL(image[@"videoSrc"]) : CSWeiboMediaURL(image[@"videoSrc"]);
        NSURL *still = CSWeiboMediaURL(CSWeiboDictionary(image[@"large"])[@"url"]) ?: CSWeiboMediaURL(image[@"url"]);
        NSURL *file = video ? motion : still;
        if (!file || [seen containsObject:file]) continue;
        [seen addObject:file];
        NSMutableDictionary *item = [@{@"remote":file, @"video":@(video)} mutableCopy];
        if (live && motion) item[@"remoteLiveVideo"] = motion;
        [items addObject:[item copy]];
    }
    if (items.count) return [items copy];
    NSURL *video = CSWeiboPostVideo(post);
    return video ? @[@{@"remote":video, @"video":@YES}] : nil;
}
