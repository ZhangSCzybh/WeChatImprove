#import "CSVideoParseDouyinAdapter.h"
#include <math.h>

static NSDictionary *CSDouyinDictionary(id value) {
    return [value isKindOfClass:NSDictionary.class] ? value : nil;
}

static NSArray *CSDouyinArray(id value) {
    return [value isKindOfClass:NSArray.class] ? value : nil;
}

static NSString *CSDouyinWorkID(id value) {
    if ([value isKindOfClass:NSNumber.class]) value = [value stringValue];
    if (![value isKindOfClass:NSString.class]) return nil;
    NSString *identifier = value;
    if (identifier.length < 8 || identifier.length > 22) return nil;
    NSCharacterSet *digits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"];
    return [identifier rangeOfCharacterFromSet:digits.invertedSet].location == NSNotFound ? identifier : nil;
}

static NSString *CSDouyinURLWorkID(NSURL *url) {
    NSURLComponents *components = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    NSString *host = components.host.lowercaseString;
    if (![components.scheme.lowercaseString isEqualToString:@"https"] || components.user || components.password ||
        (![@[@"douyin.com", @"iesdouyin.com"] containsObject:host ?: @""] &&
        ![host hasSuffix:@".douyin.com"] && ![host hasSuffix:@".iesdouyin.com"])) return nil;
    NSArray<NSString *> *path = url.pathComponents;
    for (NSUInteger index = 0; index + 1 < path.count; index++) {
        if ([path[index] isEqualToString:@"video"] || [path[index] isEqualToString:@"note"]) {
            NSString *identifier = CSDouyinWorkID(path[index + 1]);
            if (identifier) return identifier;
        }
    }
    for (NSURLQueryItem *item in components.queryItems) {
        if ([@[@"modal_id", @"aweme_id", @"item_id"] containsObject:item.name]) {
            NSString *identifier = CSDouyinWorkID(item.value);
            if (identifier) return identifier;
        }
    }
    return nil;
}

static NSURL *CSDouyinMediaURL(id value) {
    if ([value isKindOfClass:NSString.class]) {
        NSString *address = [value stringByReplacingOccurrencesOfString:@"&amp;" withString:@"&"];
        NSURLComponents *parts = [NSURLComponents componentsWithString:address];
        if (![parts.scheme.lowercaseString isEqualToString:@"https"] || !parts.host.length || parts.user || parts.password) return nil;
        return parts.URL;
    }
    for (id candidate in CSDouyinArray(value)) {
        NSURL *url = [candidate isKindOfClass:NSString.class] ? CSDouyinMediaURL(candidate) : nil;
        if (url) return url;
    }
    NSDictionary *object = CSDouyinDictionary(value);
    for (NSString *key in @[@"url_list", @"urlList", @"download_url_list", @"url"]) {
        id candidate = object[key];
        NSURL *url = [candidate isKindOfClass:NSString.class] || CSDouyinArray(candidate) ? CSDouyinMediaURL(candidate) : nil;
        if (url) return url;
    }
    return nil;
}

static NSURL *CSDouyinVideoAddress(NSDictionary *video) {
    for (NSString *key in @[@"play_addr_h264", @"play_addr", @"playAddr", @"play_addr_265", @"download_addr", @"downloadAddr", @"video_url"]) {
        NSURL *url = CSDouyinMediaURL(video[key]);
        if (url) return url;
    }
    return CSDouyinMediaURL(video);
}

static double CSDouyinNumber(id value) {
    if (![value isKindOfClass:NSNumber.class] && ![value isKindOfClass:NSString.class]) return 0;
    double number = [value doubleValue];
    return isfinite(number) && number > 0 ? number : 0;
}

static NSURL *CSDouyinSelectVideo(id value, NSString *quality) {
    NSDictionary *video = CSDouyinDictionary(value);
    NSURL *defaultURL = CSDouyinVideoAddress(video) ?: CSDouyinMediaURL(value);
    BOOL origin = [quality isEqualToString:@"origin"];
    BOOL fullHD = [quality isEqualToString:@"1080"];
    if (!origin && !fullHD && defaultURL) return defaultURL;
    NSURL *best;
    double bestDistance = INFINITY;
    double bestBitrate = -1;
    NSArray *variants = CSDouyinArray(video[@"bit_rate"] ?: video[@"bitRate"] ?: video[@"bitRateList"]);
    for (id variant in variants) {
        NSDictionary *entry = CSDouyinDictionary(variant);
        NSURL *url = CSDouyinVideoAddress(entry);
        if (!url) continue;
        NSDictionary *address = CSDouyinDictionary(entry[@"play_addr"] ?: entry[@"playAddr"]);
        double width = CSDouyinNumber(entry[@"width"] ?: address[@"width"]);
        double height = CSDouyinNumber(entry[@"height"] ?: address[@"height"]);
        double resolution = width && height ? MIN(width, height) : MAX(width, height);
        double distance = origin ? -resolution : (fullHD ? (resolution ? fabs(resolution - 1080) : INFINITY) : 0);
        double bitrate = CSDouyinNumber(entry[@"bit_rate"] ?: entry[@"bitRate"]);
        if (!best || distance < bestDistance || (distance == bestDistance && bitrate > bestBitrate)) {
            best = url;
            bestDistance = distance;
            bestBitrate = bitrate;
        }
    }
    return best ?: defaultURL;
}

static NSArray<NSDictionary *> *CSDouyinWorkItems(NSDictionary *work, NSString *quality) {
    NSArray *images = CSDouyinArray(work[@"images"] ?: work[@"image_list"] ?: work[@"imageList"]);
    if (images.count > 100) return nil;
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    for (id value in images) {
        NSDictionary *image = CSDouyinDictionary(value);
        NSURL *still = CSDouyinMediaURL(image[@"image"] ?: image[@"display_image"] ?: image[@"displayImage"] ?: value);
        if (!still) continue;
        NSURL *motion = CSDouyinSelectVideo(image[@"video"] ?: image[@"video_info"] ?: image[@"video_url"] ?: image[@"livePhoto"], quality);
        [items addObject:motion ? @{@"remote": still, @"video": @NO, @"remoteLiveVideo": motion} : @{@"remote": still, @"video": @NO}];
    }
    if (items.count) return [items copy];
    NSURL *video = CSDouyinSelectVideo(work[@"video"] ?: work[@"video_url"], quality);
    return video ? @[@{@"remote": video, @"video": @YES}] : nil;
}

static NSArray<NSDictionary *> *CSDouyinFindWork(id root, NSString *expectedID, NSString *quality) {
    NSMutableArray *queue = root ? [NSMutableArray arrayWithObject:root] : [NSMutableArray array];
    NSSet *ignored = [NSSet setWithArray:@[@"filter_list", @"recommend", @"related", @"comments", @"comment_list"]];
    const NSUInteger maximumNodes = 20000;
    for (NSUInteger index = 0; index < queue.count; index++) {
        id value = queue[index];
        NSDictionary *object = CSDouyinDictionary(value);
        NSString *identifier = CSDouyinWorkID(object[@"aweme_id"] ?: object[@"awemeId"] ?: object[@"itemId"] ?: object[@"group_id"] ?: object[@"id"]);
        if ([identifier isEqualToString:expectedID]) {
            NSArray *items = CSDouyinWorkItems(object, quality);
            if (items.count) return items;
        }
        for (NSString *key in object) {
            id child = object[key];
            if (![ignored containsObject:key] && (CSDouyinDictionary(child) || CSDouyinArray(child)) && queue.count < maximumNodes) {
                [queue addObject:child];
            }
        }
        for (id child in CSDouyinArray(value)) {
            if (queue.count == maximumNodes) break;
            if (CSDouyinDictionary(child) || CSDouyinArray(child)) [queue addObject:child];
        }
    }
    return nil;
}

static id CSDouyinDecodeJSON(NSString *text) {
    NSString *clean = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([clean hasPrefix:@"%7B"] || [clean hasPrefix:@"%7b"] || [clean hasPrefix:@"%5B"] || [clean hasPrefix:@"%5b"]) {
        clean = [clean stringByRemovingPercentEncoding];
    }
    if (![clean hasPrefix:@"{"] && ![clean hasPrefix:@"["]) return nil;
    NSData *data = [clean dataUsingEncoding:NSUTF8StringEncoding];
    return data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
}

static NSString *CSDouyinAssignedJSON(NSString *page, NSUInteger start) {
    BOOL insideString = NO;
    BOOL escaped = NO;
    NSInteger depth = 0;
    for (NSUInteger index = start; index < page.length; index++) {
        unichar character = [page characterAtIndex:index];
        if (insideString) {
            if (escaped) escaped = NO;
            else if (character == '\\') escaped = YES;
            else if (character == '"') insideString = NO;
        } else if (character == '"') {
            insideString = YES;
        } else if (character == '{' || character == '[') {
            depth++;
        } else if (character == '}' || character == ']') {
            if (--depth == 0) return [page substringWithRange:NSMakeRange(start, index + 1 - start)];
        }
    }
    return nil;
}

NSArray<NSDictionary *> *CSVideoParseDouyinItems(NSData *page, NSURL *resolvedURL, NSString *quality) {
    NSString *identifier = CSDouyinURLWorkID(resolvedURL);
    if (!identifier || !page.length || page.length > 8 * 1024 * 1024) return nil;
    NSString *content = [[NSString alloc] initWithData:page encoding:NSUTF8StringEncoding];
    if (!content.length) return nil;

    NSArray *items = CSDouyinFindWork(CSDouyinDecodeJSON(content), identifier, quality);
    if (items.count) return items;

    static NSRegularExpression *scripts;
    static NSRegularExpression *assignments;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        scripts = [NSRegularExpression regularExpressionWithPattern:
            @"<script\\b[^>]*\\bid\\s*=\\s*[\"'](?:RENDER_DATA|__NEXT_DATA__|__UNIVERSAL_DATA_FOR_REHYDRATION__)[\"'][^>]*>(.*?)</script\\s*>"
            options:NSRegularExpressionCaseInsensitive | NSRegularExpressionDotMatchesLineSeparators error:NULL];
        assignments = [NSRegularExpression regularExpressionWithPattern:
            @"\\bwindow\\.(?:_ROUTER_DATA|__UNIVERSAL_DATA_FOR_REHYDRATION__|__INITIAL_STATE__)\\s*=\\s*([\\[{])" options:0 error:NULL];
    });
    NSRange full = NSMakeRange(0, content.length);
    for (NSTextCheckingResult *match in [scripts matchesInString:content options:0 range:full]) {
        NSString *json = [content substringWithRange:[match rangeAtIndex:1]];
        items = CSDouyinFindWork(CSDouyinDecodeJSON(json), identifier, quality);
        if (items.count) return items;
    }
    for (NSTextCheckingResult *match in [assignments matchesInString:content options:0 range:full]) {
        NSString *json = CSDouyinAssignedJSON(content, [match rangeAtIndex:1].location);
        items = CSDouyinFindWork(CSDouyinDecodeJSON(json), identifier, quality);
        if (items.count) return items;
    }
    return nil;
}
