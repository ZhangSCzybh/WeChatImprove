#import <Foundation/Foundation.h>
#import "CSVideoParseSocialAdapters.h"

static NSUInteger checks;

static void Check(BOOL condition, NSString *message) {
    checks++;
    if (condition) return;
    fprintf(stderr, "FAIL %s\n", message.UTF8String);
    exit(1);
}

static NSArray<NSDictionary *> *Parse(NSString *platform, NSString *link, NSString *page) {
    return CSVideoParseSocialItems(platform, [page dataUsingEncoding:NSUTF8StringEncoding], [NSURL URLWithString:link]);
}

int main(void) {
    @autoreleasepool {
        NSString *xiaohongshu=@"https://www.xiaohongshu.com/explore/visible";
        NSString *picker=
            @"<script>window.__INITIAL_STATE__={\"unused\":undefined,\"note\":{\"noteDetailMap\":{"
             "\"related\":{\"note\":{\"video\":{\"url\":\"https://sns-video.xhscdn.com/another.mp4\"}}},"
             "\"visible\":{\"note\":{\"title\":\"undefined { }\",\"video\":{\"media\":{\"stream\":{\"h264\":["
             "{\"masterUrl\":\"https://sns-video.xhscdn.com/low.mp4\",\"width\":320,\"height\":480},"
             "{\"masterUrl\":\"https://sns-video.xhscdn.com/high.mp4\",\"width\":720,\"height\":1080}]}}}}}}}};</script>";
        NSArray *video=Parse(@"xiaohongshu",xiaohongshu,picker);
        Check(video.count==1 && [video[0][@"video"] boolValue],@"prefers the requested XHS video note");
        Check([[(NSURL *)video[0][@"remote"] lastPathComponent] isEqualToString:@"high.mp4"],@"selects a higher-resolution representation");
        Check(!Parse(@"xiaohongshu",@"https://www.xiaohongshu.com/explore/missing",picker),@"never selects suggested media for a missing note");

        NSString *images=
            @"{\"noteData\":{\"noteId\":\"visible\",\"imageList\":["
             "{\"urlDefault\":\"https://sns-img.xhscdn.com/first.jpg\",\"livePhoto\":{\"url\":\"https://sns-video.xhscdn.com/motion.mp4\"}},"
             "{\"infoList\":[{\"url\":\"//sns-img.xhscdn.com/second.jpg\"}]},"
             "{\"urlPre\":\"https://sns-img.xhscdn.com/first.jpg\"},"
             "{\"urlDefault\":\"https://xhscdn.com.example.org/wrong.jpg\"},"
             "{\"urlDefault\":\"https://127.0.0.1/wrong.jpg\"}]}}";
        NSArray *photos=Parse(@"xiaohongshu",xiaohongshu,images);
        Check(photos.count==2 && ![photos[0][@"video"] boolValue] && ![photos[1][@"video"] boolValue],@"ordered, unique CDN images with aliases");
        Check([[(NSURL *)photos[0][@"remoteLiveVideo"] lastPathComponent] isEqualToString:@"motion.mp4"] &&
            !photos[1][@"remoteLiveVideo"],@"only the matching image gets paired motion");
        Check([[(NSURL *)photos[1][@"remote"] scheme] isEqualToString:@"https"],@"scheme-relative CDN URLs use HTTPS");

        NSString *mobileURL=@"https://www.xiaohongshu.com/discovery/item/real-note";
        NSString *mobileNote=
            @"<script>window.__INITIAL_STATE__={\"noteData\":{\"data\":{\"noteData\":{\"noteId\":\"real-note\",\"imageList\":["
             "{\"url\":\"http://sns-webpic-qc.xhscdn.com/preview.jpg\",\"infoList\":["
             "{\"imageScene\":\"H5_PRV\",\"url\":\"http://sns-webpic-qc.xhscdn.com/preview.jpg\"},"
             "{\"imageScene\":\"H5_DTL\",\"url\":\"http://sns-webpic-qc.xhscdn.com/detail!h5_1080jpg\"}]},"
             "{\"url\":\"http://sns-webpic-qc.xhscdn.com:80/second!h5_1080jpg\",\"livePhoto\":true,\"stream\":{\"h264\":["
             "{\"masterUrl\":\"http://sns-video.xhscdn.com/second.mp4\"}]}},"
             "{\"url\":\"http://sns-webpic-qc.xhscdn.com:8080/unsupported.jpg\"},"
             "{\"url\":\"http://xhscdn.com.example.org/unsafe.jpg\"},"
             "{\"url\":\"http://user@sns-webpic-qc.xhscdn.com/rejected.jpg\"}]}}}};</script>";
        NSArray *mobilePhotos=Parse(@"xiaohongshu",mobileURL,mobileNote);
        Check(mobilePhotos.count==2,@"mobile XHS note unwraps only permitted CDN images");
        Check([[(NSURL *)mobilePhotos[0][@"remote"] absoluteString] isEqual:@"https://sns-webpic-qc.xhscdn.com/detail!h5_1080jpg"],
              @"H5 detail is preferred and uses HTTPS");
        Check([[(NSURL *)mobilePhotos[1][@"remote"] absoluteString] isEqual:@"https://sns-webpic-qc.xhscdn.com/second!h5_1080jpg"],
              @"normalizes explicit default HTTP port through HTTPS");
        Check([[(NSURL *)mobilePhotos[1][@"remoteLiveVideo"] absoluteString] isEqual:@"https://sns-video.xhscdn.com/second.mp4"],
              @"mobile live photo stream pairs with the corresponding image");
        Check(!Parse(@"xiaohongshu",@"https://www.xiaohongshu.com/discovery/item/unrelated",mobileNote),
              @"mobile note ID must match the requested work");
        Check(!Parse(@"xiaohongshu",mobileURL,[mobileNote stringByReplacingOccurrencesOfString:@"\"real-note\"" withString:@"null"]),
              @"a missing mobile note ID is rejected");

        NSString *token=[@"" stringByPaddingToLength:40 withString:@"a" startingAtIndex:0];
        NSString *secondToken=[@"" stringByPaddingToLength:40 withString:@"b" startingAtIndex:0];
        NSString *uhdr=[@"note_pre_post_uhdr/" stringByAppendingString:secondToken];
        NSString *standardPhoto=[@"notes_pre_post/" stringByAppendingString:token];
        NSString *fallbackURL=@"https://sns-webpic-qc.xhscdn.com/first!h5_1080jpg";
        NSString *secondFallback=@"https://sns-webpic-qc.xhscdn.com/second!h5_1080jpg";
        NSString *standardFallback=@"https://sns-webpic-qc.xhscdn.com/standard!h5_1080jpg";
        NSArray *candidates=@[
            @{@"fileId":token, @"url":fallbackURL},
            @{@"fileId":token, @"urlPre":@"https://sns-webpic-qc.xhscdn.com/first-preview.jpg"},
            @{@"url":fallbackURL},
            @{@"fileId":uhdr, @"infoList":@[@{@"imageScene":@"H5_DTL", @"url":secondFallback}]},
            @{@"fileId":[@"../" stringByAppendingString:token], @"url":@"https://sns-webpic-qc.xhscdn.com/third.jpg"},
            @{@"fileId":[token stringByAppendingString:@"#foo"], @"url":@"https://sns-webpic-qc.xhscdn.com/fourth.jpg"},
            @{@"fileId":token, @"url":@"https://sns-webpic-qc.xhscdn.com/live.jpg", @"livePhoto":@YES,
              @"stream":@{@"h264":@[@{@"masterUrl":@"https://sns-video.xhscdn.com/live.mp4"}]}},
            @{@"fileId":uhdr, @"url":@"https://sns-webpic-qc.xhscdn.com/marked-live.jpg", @"livePhoto":@YES},
            @{@"fileId":standardPhoto, @"url":standardFallback, @"livePhoto":@NO},
            @{@"fileId":[@"notes_pre_post/../" stringByAppendingString:token],
              @"url":@"https://sns-webpic-qc.xhscdn.com/invalid-path.jpg"}
        ];
        NSDictionary *staticNote=@{@"noteData":@{@"noteId":@"visible", @"imageList":candidates}};
        NSData *body=[NSJSONSerialization dataWithJSONObject:staticNote options:0 error:NULL];
        NSArray *selected=CSVideoParseSocialItems(@"xiaohongshu", body, [NSURL URLWithString:xiaohongshu]);
        Check(selected.count==8,@"deduplicates both preferred and advertised URLs while retaining album order");
        Check([[(NSURL *)selected[0][@"remote"] absoluteString] isEqual:
            [NSString stringWithFormat:@"https://sns-na-i1.xhscdn.com/%@?imageView2/2/w/1080/format/jpg",token]] &&
            [[(NSURL *)selected[0][@"fallbackRemote"] absoluteString] isEqual:fallbackURL],
            @"selects the preferred JPEG with the advertised fallback");
        Check([[(NSURL *)selected[1][@"remote"] path] isEqual:[@"/" stringByAppendingString:uhdr]] &&
            [[(NSURL *)selected[1][@"fallbackRemote"] absoluteString] isEqual:secondFallback],
            @"the observed HDR image namespace preserves its fallback detail image");
        Check([[(NSURL *)selected[2][@"remote"] lastPathComponent] isEqual:@"third.jpg"] && !selected[2][@"fallbackRemote"] &&
            [[(NSURL *)selected[3][@"remote"] lastPathComponent] isEqual:@"fourth.jpg"] && !selected[3][@"fallbackRemote"],
            @"unrecognized paths or fragments retain the advertised image exclusively");
        Check([[(NSURL *)selected[4][@"remote"] lastPathComponent] isEqual:@"live.jpg"] &&
            [[(NSURL *)selected[4][@"remoteLiveVideo"] lastPathComponent] isEqual:@"live.mp4"] &&
            !selected[4][@"fallbackRemote"] &&
            [[(NSURL *)selected[5][@"remote"] lastPathComponent] isEqual:@"marked-live.jpg"] &&
            !selected[5][@"fallbackRemote"], @"live stills retain their advertised representations");
        Check([[(NSURL *)selected[6][@"remote"] absoluteString] isEqual:
            [NSString stringWithFormat:@"https://sns-na-i1.xhscdn.com/%@?imageView2/2/w/1080/format/jpg",standardPhoto]] &&
            [[(NSURL *)selected[6][@"fallbackRemote"] absoluteString] isEqual:standardFallback],
            @"the observed notes_pre_post namespace uses the preferred JPEG and keeps the advertised detail image");
        Check([[(NSURL *)selected[7][@"remote"] lastPathComponent] isEqual:@"invalid-path.jpg"] &&
            !selected[7][@"fallbackRemote"], @"the namespace admits only a single asset token");

        NSString *kuaishou=@"https://www.kuaishou.com/short-video/working";
        NSString *representation=
            @"<script>window.INIT_STATE = {\"data\":{\"photo\":{\"photoId\":\"working\",\"manifest\":{\"adaptationSet\":[{\"representation\":["
             "{\"url\":\"https://v2.kwaicdn.com/video.m3u8\",\"height\":2160,\"width\":3840},"
             "{\"url\":\"https://v2.kwaicdn.com/low.mp4\",\"height\":480,\"width\":320},"
             "{\"url\":\"https://attacker.example/high.mp4\",\"backupUrl\":[\"https://v2.kwaicdn.com/high.mp4\"],\"height\":720,\"width\":480}"
             "]}]}}}};</script>";
        NSArray *one=Parse(@"kuaishou",kuaishou,representation);
        Check(one.count==1 && [one[0][@"video"] boolValue] &&
            [[(NSURL *)one[0][@"remote"] lastPathComponent] isEqualToString:@"high.mp4"],@"chooses a safe progressive representation and fallback");
        Check(!Parse(@"kuaishou",@"https://www.kuaishou.com/short-video/unrelated",representation),@"a mismatched Kuaishou photo ID is rejected");
        NSArray *openGraph=Parse(@"kuaishou",kuaishou,
            @"<meta content=\"https://v2.kwaicdn.com/video.mp4?a=1&amp;b=2\" property=\"og:video:secure_url\">");
        Check([[(NSURL *)openGraph.firstObject[@"remote"] query] isEqualToString:@"a=1&b=2"],@"public Kuaishou video metadata decodes HTML query separators");
        Check(!Parse(@"kuaishou",kuaishou,@"<meta property='og:image' content='https://a.kwimgs.com/cover.jpg'>"),@"video cover is not emitted as parsed media");
        Check(!Parse(@"kuaishou",kuaishou,@"<meta property='og:video' content='http://v2.kwaicdn.com/video.mp4'>"),
              @"HTTP to HTTPS conversion is limited to XHS CDN resources");

        NSString *kuaishouShare=@"https://m.gifshow.com/fw/photo/3xpublic";
        NSString *dynamicVideo=
            @"<script>window.INIT_STATE = {"
             "\"request#startup\":{\"result\":1,\"share\":{}},"
             "\"request#unavailable\":{\"result\":223,\"photo\":{\"photoId\":\"222\",\"mainMvUrls\":[{\"url\":\"https://v2.kwaicdn.com/wrong.mp4\"}]}},"
             "\"request#photo\":{\"result\":1,\"photo\":{\"photoId\":\"5228679252559592014\","
             "\"manifest\":{\"adaptationSet\":[{\"representation\":[{\"url\":\"https://v2.kwaicdn.com/manifest.mp4\",\"width\":480,\"height\":720}]}]},"
             "\"mainMvUrls\":[{\"url\":\"https://v2.a.kwimgs.com/direct.mp4\"}]}}};</script>";
        NSArray *publicVideo=Parse(@"kuaishou",kuaishouShare,dynamicVideo);
        Check(publicVideo.count==1 && [publicVideo[0][@"video"] boolValue] &&
              [[(NSURL *)publicVideo[0][@"remote"] lastPathComponent] isEqual:@"manifest.mp4"],
              @"dynamic Kuaishou response unwraps the unique successful photo and separates route and decimal photo IDs");
        NSString *directVideo=[dynamicVideo stringByReplacingOccurrencesOfString:@"manifest.mp4" withString:@"manifest.m3u8"];
        NSArray *fallback=Parse(@"kuaishou",kuaishouShare,directVideo);
        Check([[(NSURL *)fallback.firstObject[@"remote"] lastPathComponent] isEqual:@"direct.mp4"],
              @"uses mainMvUrls if manifest provides no progressive video");
        NSString *ambiguous=[dynamicVideo stringByReplacingOccurrencesOfString:@"\"result\":223" withString:@"\"result\":1"];
        Check(!Parse(@"kuaishou",kuaishouShare,[ambiguous stringByAppendingString:
              @"<meta property='og:video' content='https://v2.kwaicdn.com/another.mp4'>"]),
              @"multiple successful photos must not fall through to a generic video");
        NSString *sameNamespace=[dynamicVideo stringByReplacingOccurrencesOfString:@"5228679252559592014" withString:@"3xother"];
        Check(!Parse(@"kuaishou",kuaishouShare,sameNamespace),@"rejects an explicit mismatched share-route photo ID");
        Check(!Parse(@"kuaishou",@"https://m.gifshow.com/fw/photo/5228679252559592015",dynamicVideo),
              @"compares when both requested and returned IDs are decimal");

        NSString *atlas=
            @"<script>window.INIT_STATE = {\"request#startup\":{\"result\":1},"
             "\"request#atlas\":{\"result\":1,\"photo\":{\"photoId\":\"5221642430788418753\"},"
             "\"atlas\":{\"cdnList\":[{\"cdn\":\"yximgs.com.example.org\"},{\"cdn\":\"p5.a.yximgs.com\"}],"
             "\"list\":[\"/ufile/atlas/first.jpg\",\"/ufile/atlas/first.jpg\",\"/ufile/atlas/second.jpg\","
             "\"/ufile/atlas/../unrelated.jpg\",\"https://yximgs.com.example.org/ufile/atlas/wrong.jpg\"]}}};</script>";
        NSArray *gallery=Parse(@"kuaishou",kuaishouShare,atlas);
        Check(gallery.count==2 && ![gallery[0][@"video"] boolValue] && ![gallery[1][@"video"] boolValue],
              @"decodes an ordered gallery and removes duplicate and unsafe entries");
        Check([[(NSURL *)gallery[0][@"remote"] absoluteString] isEqual:@"https://p5.a.yximgs.com/ufile/atlas/first.jpg"] &&
              [[(NSURL *)gallery[1][@"remote"] lastPathComponent] isEqual:@"second.jpg"],
              @"joins atlas image paths to the first valid HTTPS CDN host");
        printf("Video social parsing: %lu checks passed\n", (unsigned long)checks);
    }
    return 0;
}
