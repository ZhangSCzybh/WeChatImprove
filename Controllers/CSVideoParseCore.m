#import "CSVideoParseCore.h"
#import "CSVideoParsePreferences.h"
#import "CSVideoParseBilibiliAdapter.h"
#import "CSVideoParseDouyinAdapter.h"
#import "CSVideoParseSocialAdapters.h"
#import "CSVideoParseWeiboAdapter.h"
#include <string.h>

NSString *const CSVideoParseSettingsKey = CSVideoParseSettingsPreferenceKey;
static NSString *const CSVideoParseDouyinFallback = @"https://parse.lxin.us.ci/?url=";
static const int64_t CSParseReplyLimit = 4 * 1024 * 1024;
static const int64_t CSParseImageLimit = 32 * 1024 * 1024;
static const int64_t CSParseTotalLimit = 512 * 1024 * 1024;
static const NSUInteger CSParseGalleryLimit = 100;

static NSError *CSParseError(NSString *message) {
    return [NSError errorWithDomain:@"CSVideoParse" code:1 userInfo:@{NSLocalizedDescriptionKey: message}];
}

NSDictionary *CSVideoParseSettings(void) {
    return CSParseNormalizeSettings([NSUserDefaults.standardUserDefaults dictionaryForKey:CSVideoParseSettingsKey], NO);
}

BOOL CSVideoParseSaveSettings(NSDictionary *settings, NSError **error) {
    NSDictionary *normalized = CSParseNormalizeSettings(CSParseDictionary(settings), YES);
    if (!normalized && error) *error = CSParseError(@"请检查接口名称、HTTPS 地址和支持域名");
    if (!normalized) return NO;
    [NSUserDefaults.standardUserDefaults setObject:normalized forKey:CSVideoParseSettingsKey];
    return YES;
}

static NSDictionary *CSParseBuiltinProfile(NSString *quality) {
    return @{@"id": CSVideoParseDefaultID, @"name": @"多平台解析（内置）", @"quality": quality};
}

NSDictionary *CSVideoParseDefaultProfile(void) {
    return CSParseBuiltinProfile(CSVideoParseSettings()[@"defaultQuality"]);
}

NSDictionary *CSVideoParseActiveProfile(void) {
    NSDictionary *settings = CSVideoParseSettings();
    for (NSDictionary *profile in settings[@"profiles"]) {
        if ([profile[@"id"] isEqual:settings[@"activeID"]]) return profile;
    }
    return CSParseBuiltinProfile(settings[@"defaultQuality"]);
}

BOOL CSVideoParseAutomaticEnabled(void) { return [CSVideoParseSettings()[@"automatic"] boolValue]; }
BOOL CSVideoParseMenuEnabled(void) { return [CSVideoParseSettings()[@"menu"] boolValue]; }

static BOOL CSParseMatchesHost(NSString *host, NSString *domain) {
    return [host isEqualToString:domain] || [host hasSuffix:[@"." stringByAppendingString:domain]];
}

static NSMutableURLRequest *CSParseWeiboRequest(NSURL *source) {
    NSURL *statusURL = CSVideoParseWeiboStatusURL(source);
    NSString *videoID = statusURL ? nil : CSVideoParseWeiboVideoID(source);
    if (!statusURL && !videoID) return nil;
    NSURL *api = statusURL;
    NSString *referer = @"https://m.weibo.cn/";
    if (videoID) {
        NSString *page = [@"/show/" stringByAppendingString:videoID];
        NSURLComponents *components = [NSURLComponents componentsWithString:@"https://h5.video.weibo.com/api/component"];
        components.queryItems = @[[NSURLQueryItem queryItemWithName:@"page" value:page]];
        api = components.URL;
        referer = [@"https://h5.video.weibo.com" stringByAppendingString:page];
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:api];
    [request setValue:@"application/json, text/plain, */*" forHTTPHeaderField:@"Accept"];
    [request setValue:referer forHTTPHeaderField:@"Referer"];
    [request setValue:@"XMLHttpRequest" forHTTPHeaderField:@"X-Requested-With"];
    if (videoID) {
        NSData *json = [NSJSONSerialization dataWithJSONObject:@{@"Component_Play_Playinfo": @{@"oid": videoID}}
                                                        options:0 error:NULL];
        NSString *value = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
        NSCharacterSet *unreserved = [NSCharacterSet characterSetWithCharactersInString:
            @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"];
        NSString *encoded = [value stringByAddingPercentEncodingWithAllowedCharacters:unreserved];
        request.HTTPMethod = @"POST";
        request.HTTPBody = [[@"data=" stringByAppendingString:encoded] dataUsingEncoding:NSUTF8StringEncoding];
        [request setValue:@"https://h5.video.weibo.com" forHTTPHeaderField:@"Origin"];
        [request setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
    }
    return request;
}

static NSString *CSParsePlatform(NSURLComponents *parts) {
    if (!parts) return nil;
    NSString *host = parts.host.lowercaseString;
    NSString *path = parts.path.lowercaseString;
    if ([host hasSuffix:@"."]) host = [host substringToIndex:host.length - 1];
    if (([host isEqual:@"t.cn"] && path.length > 1) || CSVideoParseWeiboStatusURL(parts.URL) ||
        CSVideoParseWeiboVideoID(parts.URL)) return @"weibo";
    if ([host containsString:@"douyin"]) return @"douyin";
    for (NSString *domain in @[@"xhslink.com", @"xhslink.cn", @"xhs.cn"])
        if (path.length > 1 && CSParseMatchesHost(host, domain)) return @"xiaohongshu";
    for (NSString *domain in @[@"xiaohongshu.com", @"rednote.com"])
        if (CSParseMatchesHost(host, domain) && ([path containsString:@"/explore/"] || [path containsString:@"/item/"] ||
            [path containsString:@"/note/"] || [path containsString:@"/notes/"])) return @"xiaohongshu";
    for (NSString *domain in @[@"kuaishou.com", @"gifshow.com", @"chenzhongtech.com"])
        if (path.length > 1 && CSParseMatchesHost(host, domain)) return @"kuaishou";
    if (CSParseMatchesHost(host, @"bilibili.com") && [path containsString:@"/video/"]) return @"bilibili";
    for (NSString *domain in @[@"b23.tv", @"bili2233.cn"])
        if (path.length > 1 && CSParseMatchesHost(host, domain)) return @"bilibili";
    return nil;
}

BOOL CSVideoParseUsesBuiltinProfile(NSDictionary *profile) {
    return [profile[@"id"] isEqual:CSVideoParseDefaultID];
}

BOOL CSVideoParseProfileSupportsLink(NSDictionary *profile, NSURL *source) {
    NSURLComponents *parts = CSParseURLComponents(source.absoluteString, NO);
    NSString *host = parts.host.lowercaseString;
    if (!host.length) return NO;
    if (CSVideoParseUsesBuiltinProfile(profile)) return CSParsePlatform(parts) != nil;
    for (id entry in CSParseArray(profile[@"domains"])) {
        NSString *domain = CSParseString(entry).lowercaseString;
        if (domain.length && CSParseMatchesHost(host, domain)) return YES;
    }
    return NO;
}

NSArray<NSURL *> *CSVideoParseLinks(NSString *text) {
    if (!text.length) return @[];
    static NSRegularExpression *pattern;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        pattern = [NSRegularExpression regularExpressionWithPattern:@"https?://[^\\s<>\"“”‘’《》。，、；！？（）【】]+"
            options:NSRegularExpressionCaseInsensitive error:NULL];
    });
    NSCharacterSet *punctuation = [NSCharacterSet characterSetWithCharactersInString:@".,;:!)]}'"];
    NSMutableOrderedSet<NSURL *> *links = [NSMutableOrderedSet orderedSet];
    for (NSTextCheckingResult *match in [pattern matchesInString:text options:0 range:NSMakeRange(0, text.length)]) {
        NSString *link = [[text substringWithRange:match.range] stringByTrimmingCharactersInSet:punctuation];
        NSURLComponents *parts = CSParseURLComponents(link, NO);
        parts.fragment = nil;
        if (parts.URL) [links addObject:parts.URL];
    }
    return links.array;
}

static NSURL *CSParseRequestURL(NSDictionary *profile, NSURL *source) {
    if (!CSVideoParseProfileSupportsLink(profile, source)) return nil;
    BOOL builtin = CSVideoParseUsesBuiltinProfile(profile);
    if (builtin && ![CSParsePlatform(CSParseURLComponents(source.absoluteString, NO)) isEqualToString:@"douyin"]) return nil;
    NSString *endpoint = builtin ? CSVideoParseDouyinFallback : CSParseTrim(profile[@"endpoint"]);
    NSURLComponents *parts = CSParseURLComponents(endpoint, YES);
    if (!parts || parts.fragment) return nil;
    NSString *quality = CSParseString(profile[@"quality"]);
    BOOL overrideQuality = [quality isEqualToString:@"origin"] || [quality isEqualToString:@"1080"];
    NSMutableArray<NSURLQueryItem *> *query = [NSMutableArray array];
    for (NSURLQueryItem *item in parts.percentEncodedQueryItems) {
        NSString *name = [item.name stringByRemovingPercentEncoding];
        if ([name isEqualToString:@"url"] || ([name isEqualToString:@"quality"] && overrideQuality)) continue;
        [query addObject:item];
    }
    NSCharacterSet *unreserved = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"];
    NSURLComponents *sourceParts = CSParseURLComponents(source.absoluteString, NO);
    sourceParts.fragment = nil;
    NSString *encodedURL = [sourceParts.URL.absoluteString stringByAddingPercentEncodingWithAllowedCharacters:unreserved];
    [query addObject:[NSURLQueryItem queryItemWithName:@"url" value:encodedURL]];
    if (overrideQuality) {
        [query addObject:[NSURLQueryItem queryItemWithName:@"quality" value:quality]];
    }
    parts.percentEncodedQueryItems = query;
    return parts.URL;
}

static NSURL *CSParseMediaURL(id value) {
    if ([value isKindOfClass:NSDictionary.class]) {
        NSDictionary *media = value;
        value = media[@"url"] ?: CSParseArray(media[@"url_list"]).firstObject;
    }
    return CSParseURLComponents(CSParseTrim(value), YES).URL;
}

static NSArray<NSDictionary *> *CSParseMediaItems(NSData *bytes, NSError **error) {
    NSDictionary *root = CSParseDictionary([NSJSONSerialization JSONObjectWithData:bytes options:0 error:NULL]);
    id code = root[@"code"];
    BOOL success = [code isEqual:@200] || [code isEqual:@"200"];
    NSDictionary *payload = success ? CSParseDictionary(root[@"data"]) : nil;
    if (!payload) {
        if (error) *error = CSParseError(root && !success ? @"解析接口未能处理该作品" : @"解析接口没有返回有效作品");
        return nil;
    }

    NSArray *images = CSParseArray(payload[@"images"]);
    if (images.count > CSParseGalleryLimit) {
        if (error) *error = CSParseError(@"作品图片数量过多");
        return nil;
    }
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    for (id value in images) {
        NSDictionary *image = CSParseDictionary(value);
        NSURL *photo = CSParseMediaURL(image[@"image"] ?: image[@"image_url"] ?: image[@"img"] ?: value);
        NSURL *motion = CSParseMediaURL(image[@"liveVideo"] ?: image[@"video"] ?: image[@"video_url"] ?: image[@"live_photo_video_url"]);
        if (!photo) continue;
        NSMutableDictionary *item = [@{@"remote": photo, @"video": @NO} mutableCopy];
        if (motion) item[@"remoteLiveVideo"] = motion;
        [items addObject:[item copy]];
    }
    NSURL *video = CSParseMediaURL(payload[@"url"] ?: payload[@"video_url"]);
    if (!items.count && video) [items addObject:@{@"remote": video, @"video": @YES}];
    if (!items.count && error) *error = CSParseError(@"作品中没有可下载的视频或图片");
    return items.count ? [items copy] : nil;
}

static NSString *CSParseMediaExtension(NSURL *file, BOOL video) {
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:file error:NULL];
    NSData *prefix = [handle readDataUpToLength:32 error:NULL];
    [handle closeFile];
    const unsigned char *bytes = prefix.bytes;
    if (prefix.length < 12) return nil;
    if (!memcmp(bytes + 4, "ftyp", 4)) {
        if (!memcmp(bytes + 8, "avif", 4) || !memcmp(bytes + 8, "avis", 4)) return video ? nil : @"avif";
        if (!memcmp(bytes + 8, "hei", 3) || !memcmp(bytes + 8, "hev", 3) || !memcmp(bytes + 8, "mif1", 4)) return video ? nil : @"heic";
        if (!memcmp(bytes + 8, "qt  ", 4)) return video ? @"mov" : nil;
        return video ? @"mp4" : nil;
    }
    if (video) return nil;
    if (bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff) return @"jpg";
    if (!memcmp(bytes, "\x89PNG\r\n\x1a\n", 8)) return @"png";
    if (!memcmp(bytes, "GIF87a", 6) || !memcmp(bytes, "GIF89a", 6)) return @"gif";
    if (!memcmp(bytes, "RIFF", 4) && !memcmp(bytes + 8, "WEBP", 4)) return @"webp";
    return nil;
}

// Parser responses and media use the same streamed download path, avoiding
// transient allocations proportional to the size of a remote response.
typedef NS_ENUM(NSUInteger, CSParseBilibiliStage) {
    CSParseBilibiliPage, CSParseBilibiliMetadata, CSParseBilibiliPlayback
};

@interface CSVideoParseOperation : NSObject <NSURLSessionDownloadDelegate>
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSOperationQueue *delegateQueue;
@property (atomic) BOOL cancelled;
@property (nonatomic, copy) NSArray<NSDictionary *> *items;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *downloaded;
@property (nonatomic, strong) NSURL *stillFile;
@property (nonatomic, strong) NSURL *currentFile;
@property (nonatomic, copy) NSDictionary *profile;
@property (nonatomic, strong) NSURL *source;
@property (nonatomic, strong) NSURL *pageURL;
@property (nonatomic, strong) NSURL *nextParserURL;
@property (nonatomic, copy) NSString *platform;
@property (nonatomic) CSParseBilibiliStage bilibiliStage;
@property (nonatomic, strong) NSError *transferError;
@property (nonatomic, copy) void (^progress)(NSString *, double);
@property (nonatomic, copy) void (^completion)(NSArray<NSDictionary *> *, NSError *);
@property (nonatomic) BOOL parsing;
@property (nonatomic) BOOL fetchingPlatformPage;
@property (nonatomic) BOOL fetchingWeiboStatus;
@property (nonatomic) BOOL downloadingMotion;
@property (nonatomic) BOOL downloadingFallback;
@property (nonatomic) int64_t retainedBytes;
- (void)start;
- (void)cancel;
@end

static NSError *CSParseCancellationError(void) {
    return [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCancelled userInfo:nil];
}

static void CSParseDeleteDownloadedItems(NSArray<NSDictionary *> *items) {
    NSFileManager *files = NSFileManager.defaultManager;
    for (NSDictionary *item in items) {
        [files removeItemAtURL:item[@"file"] error:NULL];
        if (item[@"liveVideo"]) [files removeItemAtURL:item[@"liveVideo"] error:NULL];
    }
}

@implementation CSVideoParseOperation

- (void)reportStatus:(NSString *)status fraction:(double)fraction {
    void (^callback)(NSString *, double) = self.progress;
    if (callback) dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.cancelled) callback(status, fraction);
    });
}

- (void)start {
    NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    configuration.URLCache = nil;
    configuration.HTTPCookieStorage = nil;
    configuration.URLCredentialStorage = nil;
    configuration.HTTPShouldSetCookies = NO;
    configuration.timeoutIntervalForRequest = 30;
    configuration.timeoutIntervalForResource = 180;
    self.delegateQueue = [NSOperationQueue new];
    self.delegateQueue.maxConcurrentOperationCount = 1;
    self.session = [NSURLSession sessionWithConfiguration:configuration delegate:self delegateQueue:self.delegateQueue];
    self.downloaded = [NSMutableArray array];
    self.parsing = YES;
    NSURLComponents *source = CSParseURLComponents(self.source.absoluteString, NO);
    self.platform = CSVideoParseUsesBuiltinProfile(self.profile) ? CSParsePlatform(source) : nil;
    self.fetchingPlatformPage = self.platform != nil;
    if (self.fetchingPlatformPage) {
        source.scheme = @"https";
        if ([source.port isEqual:@80]) source.port = nil;
        source.fragment = nil;
        if ([self.platform isEqualToString:@"weibo"]) {
            NSURLRequest *status = CSParseWeiboRequest(source.URL);
            if (status) {
                self.pageURL = source.URL;
                self.fetchingWeiboStatus = YES;
                [self reportStatus:@"正在读取微博作品" fraction:-1];
                [[self.session downloadTaskWithRequest:status] resume];
                return;
            }
        }
        if ([self.platform isEqualToString:@"bilibili"]) {
            NSURL *metadata = CSVideoParseBilibiliMetadataURL(source.URL);
            if (metadata) {
                self.pageURL = source.URL;
                self.bilibiliStage = CSParseBilibiliMetadata;
                [self fetchBilibiliAPI:metadata];
                return;
            }
        }
        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:source.URL];
        [request setValue:@"text/html,application/json;q=0.9" forHTTPHeaderField:@"Accept"];
        [request setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"
            forHTTPHeaderField:@"User-Agent"];
        [self reportStatus:@"正在读取平台分享页" fraction:-1];
        [[self.session downloadTaskWithRequest:request] resume];
        return;
    }
    [self fetchParserResponse];
}

- (void)fetchBilibiliAPI:(NSURL *)url {
    [self reportStatus:@"正在读取哔哩哔哩媒体信息" fraction:-1];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [request setValue:@"https://www.bilibili.com/" forHTTPHeaderField:@"Referer"];
    [[self.session downloadTaskWithRequest:request] resume];
}

- (void)fetchParserResponse {
    self.fetchingPlatformPage = NO;
    self.transferError = nil;
    self.pageURL = nil;
    NSURL *url = CSParseRequestURL(self.profile, self.source);
    if (!url) {
        [self finishWithError:CSParseError(@"当前解析接口不支持这个链接")];
        return;
    }
    [self reportStatus:@"正在解析" fraction:-1];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [[self.session downloadTaskWithRequest:request] resume];
}

- (void)finishWithError:(NSError *)error {
    void (^callback)(NSArray<NSDictionary *> *, NSError *) = self.completion;
    if (!callback) return;
    if (self.cancelled) error = CSParseCancellationError();
    NSArray *items = nil;
    if (error) {
        NSFileManager *files = NSFileManager.defaultManager;
        CSParseDeleteDownloadedItems(self.downloaded);
        if (self.stillFile) [files removeItemAtURL:self.stillFile error:NULL];
        if (self.currentFile) [files removeItemAtURL:self.currentFile error:NULL];
    } else {
        items = [self.downloaded copy];
        [self reportStatus:@"下载完成" fraction:1];
    }
    self.completion = nil;
    self.progress = nil;
    if (self.cancelled) [self.session invalidateAndCancel];
    else [self.session finishTasksAndInvalidate];
    self.session = nil;
    dispatch_async(dispatch_get_main_queue(), ^{
        // Cancellation can arrive after files have moved but before main receives them.
        if (self.cancelled) {
            CSParseDeleteDownloadedItems(items);
            callback(nil, CSParseCancellationError());
        } else {
            callback(items, error);
        }
    });
}

- (void)cancel {
    if (self.cancelled) return;
    self.cancelled = YES;
    [self.delegateQueue addOperationWithBlock:^{ [self finishWithError:CSParseCancellationError()]; }];
}

- (NSDictionary *)currentItem {
    return self.downloaded.count < self.items.count ? self.items[self.downloaded.count] : nil;
}

- (void)reportDownloadFraction:(double)fraction {
    NSString *status = [NSString stringWithFormat:@"正在下载 %lu / %lu", (unsigned long)(self.downloaded.count + 1),
        (unsigned long)self.items.count];
    double itemFraction = [self currentItem][@"remoteLiveVideo"] ? ((self.downloadingMotion ? 1 : 0) + fraction) / 2 : fraction;
    [self reportStatus:status fraction:(self.downloaded.count + itemFraction) / self.items.count];
}

- (void)downloadCurrentItemUsingFallback:(BOOL)useFallback {
    NSDictionary *item = [self currentItem];
    NSString *urlKey = self.downloadingMotion ? @"remoteLiveVideo" : @"remote";
    if (useFallback) urlKey = @"fallbackRemote";
    NSURL *url = item[urlKey];
    if (!url) {
        [self finishWithError:nil];
        return;
    }
    self.downloadingFallback = useFallback;
    self.transferError = nil;
    [self reportDownloadFraction:0];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    if (self.pageURL.host.length) {
        NSString *referer = [self.platform isEqualToString:@"bilibili"] ? @"https://www.bilibili.com/" :
            [NSString stringWithFormat:@"https://%@/", self.pageURL.host];
        if ([self.platform isEqualToString:@"weibo"]) referer = @"https://m.weibo.cn/";
        [request setValue:referer forHTTPHeaderField:@"Referer"];
    }
    [[self.session downloadTaskWithRequest:request] resume];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response
    newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))completionHandler {
    NSURLComponents *destination = CSParseURLComponents(request.URL.absoluteString, YES);
    BOOL valid = destination != nil;
    if (self.cancelled || self.fetchingWeiboStatus) { completionHandler(nil); return; }
    if (valid && self.fetchingPlatformPage && self.bilibiliStage == CSParseBilibiliPage) {
        valid = [CSParsePlatform(destination) isEqualToString:self.platform];
        if (valid && [self.platform isEqualToString:@"weibo"]) {
            NSURLRequest *status = CSParseWeiboRequest(destination.URL);
            if (status) {
                self.pageURL = destination.URL;
                self.fetchingWeiboStatus = YES;
                completionHandler(status);
                return;
            }
        }
    } else if (valid && self.parsing) {
        valid = [request.URL.host.lowercaseString isEqualToString:task.originalRequest.URL.host.lowercaseString] &&
            [(request.URL.port ?: @443) isEqual:(task.originalRequest.URL.port ?: @443)];
    }
    completionHandler(valid ? request : nil);
}

- (BOOL)downloadsVideo {
    return self.downloadingMotion || [[self currentItem][@"video"] boolValue];
}

- (int64_t)transferLimit {
    if (self.parsing) return CSParseReplyLimit;
    int64_t remaining = CSParseTotalLimit - self.retainedBytes;
    return [self downloadsVideo] ? remaining : MIN(remaining, CSParseImageLimit);
}

- (NSError *)transferLimitError {
    return CSParseError(self.parsing ? @"解析接口响应过大" : @"作品超出可下载的文件大小");
}

- (void)readBilibiliResponse:(NSData *)data resolvedURL:(NSURL *)url {
    switch (self.bilibiliStage) {
        case CSParseBilibiliPage:
            self.pageURL = url;
            self.items = CSVideoParseBilibiliItems(data, url);
            if (!self.items.count) self.nextParserURL = CSVideoParseBilibiliMetadataURL(url);
            break;
        case CSParseBilibiliMetadata:
            self.nextParserURL = CSVideoParseBilibiliPlaybackURL(data, self.pageURL);
            break;
        case CSParseBilibiliPlayback:
            self.items = CSVideoParseBilibiliItems(data, self.pageURL);
            break;
    }
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task didWriteData:(int64_t)bytesWritten
    totalBytesWritten:(int64_t)received totalBytesExpectedToWrite:(int64_t)expected {
    if (self.cancelled) return;
    int64_t limit = [self transferLimit];
    if (received > limit || expected > limit) {
        self.transferError = [self transferLimitError];
        [task cancel];
        return;
    }
    if (!self.parsing && expected > 0) [self reportDownloadFraction:MIN(1.0, (double)received / expected)];
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task didFinishDownloadingToURL:(NSURL *)location {
    if (self.cancelled) return;
    NSHTTPURLResponse *http = [task.response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)task.response : nil;
    if (http.statusCode < 200 || http.statusCode >= 300) {
        self.transferError = CSParseError(self.parsing ? @"解析接口暂不可用" : @"作品下载失败");
        return;
    }
    NSNumber *size;
    [location getResourceValue:&size forKey:NSURLFileSizeKey error:NULL];
    if (size.unsignedLongLongValue > (uint64_t)[self transferLimit]) {
        self.transferError = [self transferLimitError];
        return;
    }
    if (self.parsing) {
        NSData *data = size.unsignedLongLongValue > 0 ? [NSData dataWithContentsOfURL:location options:0 error:NULL] : nil;
        NSError *error = nil;
        if (data && self.fetchingPlatformPage) {
            if ([self.platform isEqualToString:@"bilibili"]) {
                [self readBilibiliResponse:data resolvedURL:http.URL];
            } else if ([self.platform isEqualToString:@"douyin"]) {
                self.pageURL = http.URL;
                self.items = CSVideoParseDouyinItems(data, self.pageURL, self.profile[@"quality"]);
            } else if ([self.platform isEqualToString:@"weibo"]) {
                self.items = CSVideoParseWeiboItems(data, self.pageURL ?: http.URL);
            } else {
                self.pageURL = http.URL;
                self.items = CSVideoParseSocialItems(self.platform, data, self.pageURL);
            }
            if (!self.items.count && !self.nextParserURL) error = CSParseError(@"平台分享页未提供可下载的媒体");
            else if (self.items.count > CSParseGalleryLimit) {
                self.items = nil;
                error = CSParseError(@"作品图片数量过多");
            }
        } else self.items = data ? CSParseMediaItems(data, &error) : nil;
        if (!self.items.count && !self.nextParserURL) self.transferError = error ?: CSParseError(@"解析接口没有返回有效作品");
        return;
    }

    NSString *extension = CSParseMediaExtension(location, [self downloadsVideo]);
    if (!extension) {
        self.transferError = CSParseError(@"下载结果不是可发送的媒体文件");
        return;
    }
    NSString *name = [NSString stringWithFormat:@"wechat-parse-%@.%@", NSUUID.UUID.UUIDString, extension];
    NSURL *destination = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:name];
    if (![NSFileManager.defaultManager moveItemAtURL:location toURL:destination error:NULL]) {
        self.transferError = CSParseError(@"无法保存下载文件");
        return;
    }
    self.currentFile = destination;
    self.retainedBytes += size.longLongValue;
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (self.cancelled) return;
    if (!self.parsing && !self.currentFile && !self.downloadingMotion && !self.downloadingFallback &&
        [self currentItem][@"fallbackRemote"]) {
        [self downloadCurrentItemUsingFallback:YES];
        return;
    }
    if (error || self.transferError) {
        if (self.fetchingPlatformPage && [self.platform isEqualToString:@"douyin"]) {
            [self fetchParserResponse];
            return;
        }
        [self finishWithError:self.transferError ?: CSParseError(self.parsing ? @"无法连接解析接口，请稍后重试" : @"作品下载中断，请稍后重试")];
        return;
    }
    if (self.parsing) {
        if (self.nextParserURL) {
            NSURL *url = self.nextParserURL;
            self.nextParserURL = nil;
            self.bilibiliStage = self.bilibiliStage == CSParseBilibiliPage ? CSParseBilibiliMetadata : CSParseBilibiliPlayback;
            [self fetchBilibiliAPI:url];
            return;
        }
        self.parsing = NO;
        self.fetchingPlatformPage = NO;
        self.fetchingWeiboStatus = NO;
        [self downloadCurrentItemUsingFallback:NO];
        return;
    }

    NSURL *file = self.currentFile;
    if (!file) {
        [self finishWithError:CSParseError(@"作品下载未完成")];
        return;
    }
    self.currentFile = nil;
    NSDictionary *item = [self currentItem];
    if (self.downloadingMotion) {
        [self.downloaded addObject:@{@"file": self.stillFile, @"video": @NO, @"liveVideo": file}];
        self.stillFile = nil;
        self.downloadingMotion = NO;
    } else if (item[@"remoteLiveVideo"]) {
        self.stillFile = file;
        self.downloadingMotion = YES;
    } else {
        [self.downloaded addObject:@{@"file": file, @"video": item[@"video"]}];
    }
    [self downloadCurrentItemUsingFallback:NO];
}
@end

dispatch_block_t CSVideoParseDownload(NSDictionary *profile, NSURL *source, void (^progress)(NSString *, double),
    void (^completion)(NSArray<NSDictionary *> *, NSError *)) {
    if (!CSVideoParseProfileSupportsLink(profile, source)) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, CSParseError(@"当前解析接口不支持这个链接")); });
        return nil;
    }
    CSVideoParseOperation *operation = [CSVideoParseOperation new];
    operation.profile = profile;
    operation.source = source;
    operation.progress = progress;
    operation.completion = completion;
    [operation start];
    __weak CSVideoParseOperation *weakOperation = operation;
    return ^{ [weakOperation cancel]; };
}
