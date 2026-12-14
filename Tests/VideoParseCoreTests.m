#import "CSVideoParseCore.m"

static NSUInteger checks;
#define CHECK(condition) do { \
    checks++; \
    if (!(condition)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #condition); exit(1); } \
} while (0)

static NSURL *URL(NSString *text) { return [NSURL URLWithString:text]; }

static NSArray *Items(NSDictionary *payload) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:@{@"code": @200, @"data": payload} options:0 error:NULL];
    return CSParseMediaItems(json, NULL);
}

static void TestSettingsAndLinks(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    id original = [defaults objectForKey:CSVideoParseSettingsKey];
    [defaults removeObjectForKey:CSVideoParseSettingsKey];
    CHECK(!CSVideoParseAutomaticEnabled() && !CSVideoParseMenuEnabled());
    CHECK([CSVideoParseActiveProfile()[@"id"] isEqual:@"default"]);
    CHECK([CSVideoParseActiveProfile()[@"quality"] isEqual:@"origin"]);
    [defaults setObject:@{@"defaultQuality": @"standard"} forKey:CSVideoParseSettingsKey];
    CHECK([CSVideoParseDefaultProfile()[@"quality"] isEqual:@"origin"]);
    CHECK(CSVideoParseSaveSettings(@{@"defaultQuality": @"1080"}, NULL));
    CHECK([CSVideoParseDefaultProfile()[@"quality"] isEqual:@"1080"]);

    NSDictionary *custom = @{@"id": @"local", @"name": @"自定义", @"endpoint": @"https://api.example.com/parse?fixed=a%2Bb&url=unused",
        @"domains": @[@" Example.ORG ", @"example.org"], @"quality": @"1080"};
    NSDictionary *state = @{@"automatic": @YES, @"menu": @NO, @"profiles": @[custom], @"activeID": @"local", @"defaultQuality": @"origin"};
    CHECK(CSVideoParseSaveSettings(state, NULL));
    CHECK(CSVideoParseAutomaticEnabled() && !CSVideoParseMenuEnabled());
    NSDictionary *active = CSVideoParseActiveProfile();
    CHECK([active[@"id"] isEqual:@"local"] && [active[@"domains"] isEqual:@[@"example.org"]]);
    CHECK([CSVideoParseDefaultProfile()[@"quality"] isEqual:@"origin"]);
    NSError *error;
    CHECK(!CSVideoParseSaveSettings(@{@"profiles": @[custom, custom]}, &error) && error != nil);
    CHECK([CSVideoParseActiveProfile()[@"id"] isEqual:@"local"]);
    CHECK(CSVideoParseSaveSettings(@{@"activeID": @"removed"}, NULL));
    CHECK([CSVideoParseActiveProfile()[@"id"] isEqual:@"default"]);
    if (original) [defaults setObject:original forKey:CSVideoParseSettingsKey];
    else [defaults removeObjectForKey:CSVideoParseSettingsKey];

    NSArray<NSURL *> *links = CSVideoParseLinks(@"复制（https://v.douyin.com/demo/），另见 HTTPS://clips.example.org/a?b=2+c#frag。 https://v.douyin.com/demo/");
    CHECK(links.count == 2 && [links[0].host isEqual:@"v.douyin.com"] && !links[1].fragment);
    CHECK(CSVideoParseProfileSupportsLink(active, links[1]));
    CHECK(!CSVideoParseProfileSupportsLink(active, URL(@"https://maliciousexample.org/demo")));
    CHECK(!CSVideoParseProfileSupportsLink(active, URL(@"https://example.org.invalid/demo")));
    CHECK(!CSVideoParseProfileSupportsLink(active, URL(@"https://example.org@invalid.com/demo")));
    NSArray<NSURL *> *legacyLinks = CSVideoParseLinks(@"http://example.org/clip ftp://example.org/audio");
    CHECK(legacyLinks.count == 1 && [legacyLinks[0].scheme isEqualToString:@"http"]);
    CHECK(CSVideoParseProfileSupportsLink(active, legacyLinks[0]));
    CHECK([CSParseRequestURL(active, legacyLinks[0]).scheme isEqualToString:@"https"]);

    NSURL *source = URL(@"https://clips.example.org/a?token=1+2%20&item=3#fragment");
    NSURL *request = CSParseRequestURL(active, source);
    NSURLComponents *parts = [NSURLComponents componentsWithURL:request resolvingAgainstBaseURL:NO];
    CHECK([parts.host isEqual:@"api.example.com"] && parts.queryItems.count == 3);
    CHECK([parts.queryItems[0].value isEqual:@"a+b"]);
    CHECK([parts.queryItems[1].value isEqual:@"https://clips.example.org/a?token=1+2%20&item=3"]);
    CHECK([parts.queryItems[2].value isEqual:@"1080"] && [parts.percentEncodedQuery containsString:@"1%2B2%2520"]);
    request = CSParseRequestURL(CSParseBuiltinProfile(CSVideoParseDefaultQuality), links[0]);
    CHECK([request.host isEqual:@"parse.lxin.us.ci"] && [request.query containsString:@"quality=origin"]);
    NSMutableDictionary *customDefaultQuality = [active mutableCopy];
    [customDefaultQuality removeObjectForKey:@"quality"];
    NSDictionary *normalizedCustom = CSParseNormalizeProfile(customDefaultQuality);
    request = CSParseRequestURL(normalizedCustom, links[1]);
    CHECK([normalizedCustom[@"quality"] isEqual:@"standard"] && ![request.query containsString:@"quality"]);

    NSDictionary *builtin = CSParseBuiltinProfile(@"origin");
    NSURL *share = URL(@"https://www.iesdouyin.com/share/video/7717951684853881188/");
    CHECK(CSVideoParseProfileSupportsLink(builtin, share));
    NSURL *alternate = URL(@"https://share.DouYin-video.example.net/video/7717951684853881188/");
    CHECK(CSVideoParseProfileSupportsLink(builtin, alternate));
    CHECK(!CSVideoParseProfileSupportsLink(active, alternate));
    CHECK(!CSVideoParseProfileSupportsLink(builtin, URL(@"https://example.org/douyin/?source=douyin.com")));
    CHECK(!CSVideoParseProfileSupportsLink(builtin, URL(@"https://douyin.com@example.org/video/")));
    CHECK(!CSVideoParseProfileSupportsLink(builtin, URL(@"ftp://www.douyin.com/video/")));
    CHECK(CSVideoParseProfileSupportsLink(builtin, URL(@"https://www.xiaohongshu.com/explore/note-id")));
    CHECK(CSVideoParseProfileSupportsLink(builtin, URL(@"https://xhslink.com/a/abc")));
    CHECK(CSVideoParseProfileSupportsLink(builtin, URL(@"https://v.kuaishou.com/abc")));
    CHECK(CSVideoParseProfileSupportsLink(builtin, URL(@"https://www.bilibili.com/video/BV1xx411c7mD")));
    CHECK(CSVideoParseProfileSupportsLink(builtin, URL(@"https://b23.tv/abc")));
    CHECK(CSVideoParseProfileSupportsLink(builtin, URL(@"https://weibo.com/3194672795/OuxSwgUrC")));
    CHECK(CSVideoParseProfileSupportsLink(builtin, URL(@"https://m.weibo.cn/status/4189191225395228")));
    CHECK(CSVideoParseProfileSupportsLink(builtin, URL(@"https://t.cn/example")));
    CHECK(!CSVideoParseProfileSupportsLink(builtin, URL(@"https://weibo.com.example.org/3194672795/OuxSwgUrC")));
    CHECK(!CSVideoParseProfileSupportsLink(builtin, URL(@"https://weibo.com/login/example")));
    CHECK(!CSVideoParseProfileSupportsLink(builtin, URL(@"https://www.xiaohongshu.com/")));
    CHECK(!CSVideoParseProfileSupportsLink(builtin, URL(@"https://xiaohongshu.com.example.org/explore/note-id")));
    CHECK(!CSVideoParseProfileSupportsLink(active, URL(@"https://v.kuaishou.com/abc")));
    CHECK(!CSParseRequestURL(builtin, URL(@"https://www.bilibili.com/video/BV1xx411c7mD")));
    NSArray<NSURLQueryItem *> *shareQuery = [NSURLComponents componentsWithURL:CSParseRequestURL(builtin, share)
        resolvingAgainstBaseURL:NO].queryItems;
    CHECK(shareQuery.count == 2 && [shareQuery[0].name isEqual:@"url"] && [shareQuery[0].value isEqual:share.absoluteString]);
    CHECK([shareQuery[1].name isEqual:@"quality"] && [shareQuery[1].value isEqual:@"origin"]);
}

static void TestResponse(void) {
    NSString *video = @"https://cdn.example.com/video/tos/clip-token";
    NSString *image1 = @"https://cdn.example.com/1.jpg";
    NSString *image2 = @"https://cdn.example.com/2.jpg";
    NSString *motion = @"https://cdn.example.com/2.mov";
    NSArray *items = Items(@{@"author": @"Author", @"video": @{}, @"url": video, @"images": @[], @"music": @{@"url": @"unused"}});
    CHECK(items.count == 1 && [items[0][@"video"] boolValue] && [items[0][@"remote"] isEqual:URL(video)]);

    items = Items(@{@"url": video, @"images": @[image1, @{@"image": image2, @"video_url": motion}, NSNull.null,
        @"file:///Users/local/private.jpg"]});
    CHECK(items.count == 2 && ![items[0][@"video"] boolValue] && ![items[1][@"video"] boolValue]);
    CHECK([items[0][@"remote"] isEqual:URL(image1)] && !items[0][@"remoteLiveVideo"]);
    CHECK([items[1][@"remote"] isEqual:URL(image2)] && [items[1][@"remoteLiveVideo"] isEqual:URL(motion)]);
    CHECK(!Items(@{@"url": @"not a media url", @"cover": image1}));
    CHECK(!Items(@{@"url": @"http://cdn.example.com/unsecured.mp4"}));
    NSMutableArray *oversizedGallery = [NSMutableArray array];
    for (NSUInteger i = 0; i <= CSParseGalleryLimit; i++) [oversizedGallery addObject:image1];
    CHECK(!Items(@{@"images": oversizedGallery}));
    NSError *error;
    NSData *status = [@"{\"code\":200,\"msg\":\"凉心的API服务运行正常\"}" dataUsingEncoding:NSUTF8StringEncoding];
    CHECK(!CSParseMediaItems(status, &error) && error != nil);
    NSData *failure = [@"{\"code\":400,\"msg\":\"作品不可用\"}" dataUsingEncoding:NSUTF8StringEncoding];
    CHECK(!CSParseMediaItems(failure, &error) && error != nil);
}

static void TestBilibiliResponse(void) {
    NSURL *source = URL(@"https://www.bilibili.com/video/BV1xx411c7mD?p=2");
    CSVideoParseOperation *operation = [CSVideoParseOperation new];
    NSData *emptyPage = [@"<html></html>" dataUsingEncoding:NSUTF8StringEncoding];
    [operation readBilibiliResponse:emptyPage resolvedURL:source];
    CHECK([operation.nextParserURL.host isEqual:@"api.bilibili.com"] &&
          [operation.nextParserURL.path isEqual:@"/x/web-interface/view"]);
    CHECK([operation.pageURL isEqual:source]);

    operation.bilibiliStage = CSParseBilibiliMetadata;
    NSData *metadata = [@"{\"code\":0,\"data\":{\"cid\":10,\"pages\":[{\"cid\":10},{\"cid\":11}]}}" dataUsingEncoding:NSUTF8StringEncoding];
    [operation readBilibiliResponse:metadata resolvedURL:operation.nextParserURL];
    CHECK([operation.nextParserURL.path isEqual:@"/x/player/playurl"] &&
          [operation.nextParserURL.query containsString:@"cid=11"]);
    CHECK([operation.nextParserURL.query containsString:@"bvid=BV1xx411c7mD"]);

    NSURL *legacySource = URL(@"https://www.bilibili.com/video/av55558421?p=2");
    NSURL *legacyMetadata = CSVideoParseBilibiliMetadataURL(legacySource);
    NSURL *legacyPlayback = CSVideoParseBilibiliPlaybackURL(metadata, legacySource);
    CHECK([legacyMetadata.query isEqual:@"aid=55558421"]);
    CHECK([legacyPlayback.query containsString:@"avid=55558421"] && [legacyPlayback.query containsString:@"cid=11"]);

    operation.bilibiliStage = CSParseBilibiliPlayback;
    NSString *media = @"https://cdn.bilivideo.com/public-video.mp4";
    NSData *playback = [NSJSONSerialization dataWithJSONObject:@{@"code": @0, @"data": @{@"durl": @[@{@"url": media}]}}
        options:0 error:NULL];
    [operation readBilibiliResponse:playback resolvedURL:operation.nextParserURL];
    CHECK(operation.items.count == 1 && [operation.items[0][@"remote"] isEqual:URL(media)]);
    NSData *dash = [@"{\"code\":0,\"data\":{\"dash\":{\"video\":[{}]}}}" dataUsingEncoding:NSUTF8StringEncoding];
    [operation readBilibiliResponse:dash resolvedURL:operation.nextParserURL];
    CHECK(!operation.items.count);
}

static void TestWeiboRequest(void) {
    NSURL *source = URL(@"https://weibo.com/3194672795/OuxSwgUrC?tracking=1");
    NSURLRequest *request = CSParseWeiboRequest(source);
    CHECK([request.URL.host isEqual:@"m.weibo.cn"] && [request.URL.path isEqual:@"/statuses/show"]);
    CHECK([request.URL.query isEqual:@"id=OuxSwgUrC"]);
    CHECK([[request valueForHTTPHeaderField:@"Referer"] isEqual:@"https://m.weibo.cn/"]);
    CHECK(!CSParseWeiboRequest(URL(@"https://t.cn/example")));
    NSURL *standalone = URL(@"https://video.weibo.com/show?fid=1034:5374612821704798");
    CHECK(CSVideoParseProfileSupportsLink(CSParseBuiltinProfile(@"origin"), standalone));
    request = CSParseWeiboRequest(standalone);
    CHECK([request.HTTPMethod isEqual:@"POST"] && [request.URL.host isEqual:@"h5.video.weibo.com"] &&
          [request.URL.path isEqual:@"/api/component"]);
    NSString *body = [[[NSString alloc] initWithData:request.HTTPBody encoding:NSUTF8StringEncoding] stringByRemovingPercentEncoding];
    CHECK([body hasPrefix:@"data="] && [body containsString:@"1034:5374612821704798"]);
}

@interface CSParseTaskSpy : NSObject
@property(nonatomic, copy) NSURLRequest *request;
@property(nonatomic, strong) NSHTTPURLResponse *response;
@property(nonatomic) BOOL resumed;
- (void)resume;
@end

@implementation CSParseTaskSpy
- (void)resume { self.resumed = YES; }
@end

@interface CSParseSessionSpy : NSObject
@property(nonatomic) NSUInteger cancellations;
@property(nonatomic, strong) NSMutableArray<CSParseTaskSpy *> *tasks;
- (CSParseTaskSpy *)downloadTaskWithRequest:(NSURLRequest *)request;
- (void)invalidateAndCancel;
- (void)finishTasksAndInvalidate;
@end

@implementation CSParseSessionSpy
- (CSParseTaskSpy *)downloadTaskWithRequest:(NSURLRequest *)request {
    if (!self.tasks) self.tasks = [NSMutableArray array];
    CSParseTaskSpy *task = [CSParseTaskSpy new];
    task.request = request;
    [self.tasks addObject:task];
    return task;
}
- (void)invalidateAndCancel { self.cancellations++; }
- (void)finishTasksAndInvalidate {}
@end

static void CompletePhoto(CSVideoParseOperation *operation, CSParseSessionSpy *session, NSURL *expectedURL,
    NSInteger statusCode, NSData *data, NSURL *directory) {
    CSParseTaskSpy *task = session.tasks.lastObject;
    CHECK(task.resumed && [task.request.URL isEqual:expectedURL]);
    task.response = [[NSHTTPURLResponse alloc] initWithURL:expectedURL statusCode:statusCode HTTPVersion:@"HTTP/1.1" headerFields:nil];
    NSURL *location = [directory URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
    CHECK([data writeToURL:location atomically:YES]);
    NSURLSession *transport = (NSURLSession *)(id)session;
    [operation URLSession:transport downloadTask:(NSURLSessionDownloadTask *)(id)task didFinishDownloadingToURL:location];
    [operation URLSession:transport task:(NSURLSessionTask *)(id)task didCompleteWithError:nil];
}

static void TestPhotoFallback(BOOL fallbackSucceeds) {
    NSFileManager *files = NSFileManager.defaultManager;
    NSURL *directory = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
        URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    CHECK([files createDirectoryAtURL:directory withIntermediateDirectories:NO attributes:nil error:NULL]);
    NSURL *firstOriginal = URL(@"https://photos.example.org/one?quality=original");
    NSURL *firstFallback = URL(@"https://photos.example.org/one?quality=preview");
    NSURL *secondOriginal = URL(@"https://photos.example.org/two?quality=original");
    NSURL *secondFallback = URL(@"https://photos.example.org/two?quality=preview");
    CSParseSessionSpy *session = [CSParseSessionSpy new];
    CSVideoParseOperation *operation = [CSVideoParseOperation new];
    operation.items = @[
        @{@"remote": firstOriginal, @"fallbackRemote": firstFallback, @"video": @NO},
        @{@"remote": secondOriginal, @"fallbackRemote": secondFallback, @"video": @NO}
    ];
    operation.downloaded = [NSMutableArray array];
    operation.session = (NSURLSession *)(id)session;
    NSData *html = [@"<html>not an image</html>" dataUsingEncoding:NSUTF8StringEncoding];
    const unsigned char firstBytes[] = {0xff, 0xd8, 0xff, 0xe0, 0, 0, 0, 0, 0, 0, 0, 1};
    const unsigned char secondBytes[] = {0xff, 0xd8, 0xff, 0xe0, 0, 0, 0, 0, 0, 0, 0, 2};
    NSData *firstPhoto = [NSData dataWithBytes:firstBytes length:sizeof(firstBytes)];
    NSData *secondPhoto = [NSData dataWithBytes:secondBytes length:sizeof(secondBytes)];
    __block NSUInteger completions = 0;
    operation.completion = ^(NSArray<NSDictionary *> *items, NSError *error) {
        CHECK(NSThread.isMainThread);
        if (fallbackSucceeds) {
            CHECK(!error && items.count == 2);
            CHECK([[NSData dataWithContentsOfURL:items[0][@"file"]] isEqual:firstPhoto]);
            CHECK([[NSData dataWithContentsOfURL:items[1][@"file"]] isEqual:secondPhoto]);
            CSParseDeleteDownloadedItems(items);
        } else {
            CHECK(error != nil && items == nil);
        }
        completions++;
    };
    [operation downloadCurrentItemUsingFallback:NO];
    CompletePhoto(operation, session, firstOriginal, 404, html, directory);
    CHECK(session.tasks.count == 2 && !operation.transferError && operation.downloaded.count == 0);
    CompletePhoto(operation, session, firstFallback, 200, firstPhoto, directory);
    NSURL *retainedFirst = operation.downloaded.firstObject[@"file"];
    CHECK(session.tasks.count == 3 && [files fileExistsAtPath:retainedFirst.path]);
    CompletePhoto(operation, session, secondOriginal, 200, html, directory);
    CHECK(session.tasks.count == 4 && !operation.transferError && operation.downloaded.count == 1);
    CompletePhoto(operation, session, secondFallback, fallbackSucceeds ? 200 : 404,
        fallbackSucceeds ? secondPhoto : html, directory);
    CHECK(session.tasks.count == 4);
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1];
    while (!completions && deadline.timeIntervalSinceNow > 0)
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    CHECK(completions == 1 && ![files fileExistsAtPath:retainedFirst.path]);
    CHECK([files removeItemAtURL:directory error:NULL]);
}

static void TestPhotoFallbackGuards(BOOL motion) {
    NSURL *original = URL(@"https://photos.example.org/live.jpeg");
    NSURL *fallback = URL(@"https://photos.example.org/live-preview.jpeg");
    NSURL *liveVideo = URL(@"https://photos.example.org/live.mp4");
    CSParseSessionSpy *session = [CSParseSessionSpy new];
    CSVideoParseOperation *operation = [CSVideoParseOperation new];
    operation.session = (NSURLSession *)(id)session;
    operation.items = @[@{@"remote": original, @"fallbackRemote": fallback, @"remoteLiveVideo": liveVideo, @"video": @NO}];
    operation.downloaded = [NSMutableArray array];
    operation.downloadingMotion = motion;
    operation.delegateQueue = [NSOperationQueue new];
    operation.delegateQueue.suspended = YES;
    __block NSUInteger completions = 0;
    operation.completion = ^(NSArray<NSDictionary *> *items, NSError *error) {
        CHECK(!items && error != nil);
        if (!motion) CHECK([error.domain isEqual:NSURLErrorDomain] && error.code == NSURLErrorCancelled);
        completions++;
    };
    [operation downloadCurrentItemUsingFallback:NO];
    CSParseTaskSpy *task = session.tasks.lastObject;
    CHECK([task.request.URL isEqual:motion ? liveVideo : original]);
    if (!motion) [operation cancel];
    NSError *timeout = [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorTimedOut userInfo:nil];
    [operation URLSession:(NSURLSession *)(id)session task:(NSURLSessionTask *)(id)task didCompleteWithError:timeout];
    CHECK(session.tasks.count == 1);
    operation.delegateQueue.suspended = NO;
    [operation.delegateQueue waitUntilAllOperationsAreFinished];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1];
    while (!completions && deadline.timeIntervalSinceNow > 0)
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    CHECK(completions == 1 && session.cancellations == (motion ? 0 : 1));
}

static void TestCancellation(BOOL completionQueued) {
    NSFileManager *files = NSFileManager.defaultManager;
    NSURL *directory = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
        URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    CHECK([files createDirectoryAtURL:directory withIntermediateDirectories:NO attributes:nil error:NULL]);
    NSURL *file = [directory URLByAppendingPathComponent:@"complete.jpg"];
    NSURL *motion = [directory URLByAppendingPathComponent:@"motion.mov"];
    NSURL *still = [directory URLByAppendingPathComponent:@"still.jpg"];
    NSURL *partial = [directory URLByAppendingPathComponent:@"incoming.mp4"];
    CHECK([NSData.data writeToURL:file atomically:YES] && [NSData.data writeToURL:motion atomically:YES]);
    CSParseSessionSpy *session = [CSParseSessionSpy new];
    CSVideoParseOperation *operation = [CSVideoParseOperation new];
    operation.session = (NSURLSession *)(id)session;
    operation.delegateQueue = [NSOperationQueue new];
    operation.delegateQueue.maxConcurrentOperationCount = 1;
    operation.downloaded = [NSMutableArray arrayWithObject:@{@"file": file, @"liveVideo": motion}];
    if (!completionQueued) {
        CHECK([NSData.data writeToURL:still atomically:YES] && [NSData.data writeToURL:partial atomically:YES]);
        operation.stillFile = still;
        operation.currentFile = partial;
    }
    __block NSUInteger completions = 0, progress = 0;
    operation.progress = ^(NSString *status, double fraction) { progress++; };
    operation.completion = ^(NSArray<NSDictionary *> *items, NSError *error) {
        CHECK(NSThread.isMainThread && !items && [error.domain isEqual:NSURLErrorDomain] && error.code == NSURLErrorCancelled);
        completions++;
    };
    [operation reportStatus:@"正在下载" fraction:.5];
    if (completionQueued) [operation finishWithError:nil];
    [operation cancel];
    [operation cancel];
    [operation.delegateQueue waitUntilAllOperationsAreFinished];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1];
    while (!completions && deadline.timeIntervalSinceNow > 0)
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    CHECK(completions == 1 && !progress);
    CHECK(session.cancellations == (completionQueued ? 0 : 1));
    CHECK([[files contentsOfDirectoryAtPath:directory.path error:NULL] isEqual:@[]]);
    CHECK([files removeItemAtURL:directory error:NULL]);
}

static void TestPublicDownload(NSString *source) {
    __block NSUInteger progressUpdates = 0;
    __block BOOL finished = NO;
    CSVideoParseDownload(CSParseBuiltinProfile(CSVideoParseDefaultQuality), URL(source), ^(NSString *status, double fraction) {
        CHECK(NSThread.isMainThread && status.length > 0 && fraction >= -1 && fraction <= 1);
        progressUpdates++;
    }, ^(NSArray<NSDictionary *> *items, NSError *error) {
        CHECK(NSThread.isMainThread);
        if (error) fprintf(stderr, "Public download failed: %s\n", error.localizedDescription.UTF8String);
        CHECK(!error && items.count > 0 && progressUpdates >= 2);
        for (NSDictionary *item in items) {
            NSURL *file = item[@"file"];
            NSNumber *size;
            CHECK(file.isFileURL && [file getResourceValue:&size forKey:NSURLFileSizeKey error:NULL] && size.unsignedLongLongValue > 0);
            [NSFileManager.defaultManager removeItemAtURL:file error:NULL];
            if (item[@"liveVideo"]) [NSFileManager.defaultManager removeItemAtURL:item[@"liveVideo"] error:NULL];
        }
        printf("Public download: %lu items, %lu progress updates\n", (unsigned long)items.count, (unsigned long)progressUpdates);
        finished = YES;
    });
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:45];
    while (!finished && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    }
    CHECK(finished);
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        TestSettingsAndLinks();
        TestResponse();
        TestBilibiliResponse();
        TestWeiboRequest();
        TestPhotoFallback(YES);
        TestPhotoFallback(NO);
        TestPhotoFallbackGuards(YES);
        TestPhotoFallbackGuards(NO);
        TestCancellation(NO);
        TestCancellation(YES);
        printf("Video parser: %lu checks passed\n", (unsigned long)checks);
        if (argc == 2) TestPublicDownload([NSString stringWithUTF8String:argv[1]]);
    }
    return 0;
}
