#import <Foundation/Foundation.h>
#import "CSVideoParseWeiboAdapter.h"

static NSUInteger checks;

static void Check(BOOL condition, NSString *message) {
    checks++;
    if (condition) return;
    fprintf(stderr, "FAIL: %s\n", message.UTF8String);
    exit(1);
}

static NSURL *URL(NSString *value) { return [NSURL URLWithString:value]; }
static NSData *JSON(id value) { return [NSJSONSerialization dataWithJSONObject:value options:0 error:NULL]; }
static NSData *Response(NSDictionary *post) { return JSON(@{@"ok":@1, @"data":post}); }

int main(void) {
    @autoreleasepool {
        NSURL *source = URL(@"https://weibo.com/3194672795/OuxSwgUrC?unused=1");
        NSURL *request = CSVideoParseWeiboStatusURL(source);
        Check([request.absoluteString isEqual:@"https://m.weibo.cn/statuses/show?id=OuxSwgUrC"],
              @"mobile show accepts the desktop status slug");
        Check([CSVideoParseWeiboStatusURL(URL(@"https://m.weibo.cn/detail/5374879944934491/")).absoluteString
            isEqual:@"https://m.weibo.cn/statuses/show?id=5374879944934491"], @"mobile detail accepts the numeric status ID");
        Check(!CSVideoParseWeiboStatusURL(URL(@"https://weibo.com.example.org/3194672795/OuxSwgUrC")) &&
              !CSVideoParseWeiboStatusURL(URL(@"https://m.weibo.cn/u/3194672795")), @"lookalike sites and user pages are excluded");

        NSDictionary *post = @{
            @"id":@"5072800724030224", @"bid":@"OuxSwgUrC",
            @"pics":@[
                @{@"type":@"livephoto", @"url":@"https://wx1.sinaimg.cn/thumbnail/test.jpg",
                  @"large":@{@"url":@"http://wx1.sinaimg.cn:80/large/test.jpg"},
                  @"videoSrc":@"https://video.weibo.com/media/play?livephoto=paired"},
                @{@"type":@"video", @"url":@"https://wx1.sinaimg.cn/thumbnail/video.jpg",
                  @"videoSrc":@"https://f.video.weibocdn.com/video.mp4"},
                @{@"url":@"https://wx2.sinaimg.cn/large/photo.jpeg"},
                @{@"url":@"https://wx2.sinaimg.cn/large/photo.jpeg"},
                @{@"url":@"https://sinaimg.cn.example.org/unsafe.jpg"},
                @{@"url":@"http://wx2.sinaimg.cn:8080/unsafe.jpg"}
            ]
        };
        NSArray *album = CSVideoParseWeiboItems(Response(post), request);
        Check(album.count == 3, @"keeps album order and filters duplicate or unsafe resources");
        Check([[(NSURL *)album[0][@"remote"] absoluteString] isEqual:@"https://wx1.sinaimg.cn/large/test.jpg"] &&
              [[(NSURL *)album[0][@"remoteLiveVideo"] path] isEqual:@"/media/play"] &&
              ![album[0][@"video"] boolValue], @"keeps original size image and paired live motion");
        Check([album[1][@"video"] boolValue] && !album[1][@"remoteLiveVideo"] &&
              [[(NSURL *)album[1][@"remote"] lastPathComponent] isEqual:@"video.mp4"], @"an explicit video slot produces a playable file");
        Check(!CSVideoParseWeiboItems(Response(post), URL(@"https://m.weibo.cn/detail/wrongWork")),
              @"response identity must match the link");
        Check(CSVideoParseWeiboItems(Response(post), URL(@"https://m.weibo.cn/detail/5072800724030224")).count == 3,
              @"accepted identity aliases include the numeric ID");

        NSDictionary *video = @{@"id":@"5072800724030224", @"bid":@"OuxSwgUrC", @"text":@"literal [..] inside JSON",
            @"page_info":@{@"type":@"video",
                @"urls":@{@"mp4_720p_mp4":@"https://f.video.weibocdn.com/720p.mp4",
                          @"mp4_hd_mp4":@"https://f.video.weibocdn.com/fallback.mp4"},
                @"media_info":@{@"stream_url_hd":@"https://f.video.weibocdn.com/stream.m3u8"}}};
        NSArray *movie = CSVideoParseWeiboItems(Response(video), source);
        Check(movie.count == 1 && [movie[0][@"video"] boolValue] &&
              [[(NSURL *)movie[0][@"remote"] lastPathComponent] isEqual:@"720p.mp4"],
              @"selects direct progressive video from ordinary mobile JSON");
        NSString *embedded = [[NSString alloc] initWithData:JSON(@[@{@"status":video}]) encoding:NSUTF8StringEncoding];
        NSString *html = [NSString stringWithFormat:@"<script>var $render_data = %@ [0];</script>", embedded];
        Check([CSVideoParseWeiboItems([html dataUsingEncoding:NSUTF8StringEncoding], source) isEqual:movie],
              @"parses mobile render data without truncating brackets in strings");
        Check(!CSVideoParseWeiboItems(JSON(@{@"ok":@0, @"data":video}), source),
              @"error responses cannot expose incidental media");
        Check(!CSVideoParseWeiboItems(Response(@{@"id":@"5072800724030224", @"bid":@"OuxSwgUrC",
            @"page_info":@{@"type":@"video", @"media_info":@{@"stream_url":@"https://f.video.weibocdn.com/clip.m3u8"}}}), source),
              @"playlist-only statuses cannot be sent as local media");

        NSURL *standalone = URL(@"https://video.weibo.com/show?fid=1034:5374612821704798");
        NSString *oid = @"1034:5374612821704798";
        Check([CSVideoParseWeiboVideoID(standalone) isEqual:oid] &&
              [CSVideoParseWeiboVideoID(URL(@"https://h5.video.weibo.com/show/1034:5374612821704798")).description isEqual:oid],
              @"official video links share the same component ID");
        Check(!CSVideoParseWeiboVideoID(URL(@"https://video.weibo.com.example.org/show?fid=1034:5374612821704798")) &&
              !CSVideoParseWeiboVideoID(URL(@"https://video.weibo.com/show?fid=9999:5374612821704798")),
              @"only official video links and video OIDs select the component route");
        NSDictionary *component = @{
            @"oid":oid, @"object_type":@"video", @"is_paid":@NO,
            @"urls":@{@"超清 2K":@"//f.video.weibocdn.com/high.mp4",
                      @"高清 1080P":@"//f.video.weibocdn.com/1080.mp4"},
            @"stream_url":@"http://f.video.weibocdn.com/default.mp4"
        };
        NSData *componentResponse = JSON(@{@"code":@"100000", @"data":@{@"Component_Play_Playinfo":component}});
        NSArray *clip = CSVideoParseWeiboItems(componentResponse, standalone);
        Check(clip.count == 1 && [clip[0][@"video"] boolValue] &&
              [[(NSURL *)clip[0][@"remote"] absoluteString] isEqual:@"https://f.video.weibocdn.com/high.mp4"],
              @"public video component prefers the highest available progressive quality");
        Check(!CSVideoParseWeiboItems(componentResponse, URL(@"https://video.weibo.com/show?fid=1034:9999999999")),
              @"component result must identify the requested video");
        NSMutableDictionary *paid = [component mutableCopy];
        paid[@"is_paid"] = @YES;
        Check(!CSVideoParseWeiboItems(JSON(@{@"code":@"100000", @"data":@{@"Component_Play_Playinfo":paid}}), standalone),
              @"paid content is not imported from the anonymous video component");
        printf("Weibo media parsing: %lu checks passed\n", (unsigned long)checks);
    }
    return 0;
}
