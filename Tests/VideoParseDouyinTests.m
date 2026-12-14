#import "CSVideoParseDouyinAdapter.h"

static NSUInteger checks;
#define CHECK(condition) do { \
    checks++; \
    if (!(condition)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #condition); exit(1); } \
} while (0)

static NSArray *Extract(NSString *content, NSString *source, NSString *quality) {
    NSData *data = [content dataUsingEncoding:NSUTF8StringEncoding];
    return CSVideoParseDouyinItems(data, [NSURL URLWithString:source], quality);
}

int main(void) {
    @autoreleasepool {
        NSString *source = @"https://www.iesdouyin.com/share/video/6914948781100338440/";
        NSString *video = @"<script>window._ROUTER_DATA = {\"item_list\":["
            "{\"aweme_id\":\"6914948781100338441\",\"video\":{\"play_addr\":{\"url_list\":[\"https://cdn.example.com/unrelated.mp4\"]}}},"
            "{\"aweme_id\":\"6914948781100338440\",\"desc\":\"quoted \\\" close } and [ bracket\","
            "\"video\":{\"play_addr\":{\"url_list\":[\"https://cdn.example.com/default.mp4\"]},\"bit_rate\":["
            "{\"width\":2160,\"height\":3840,\"bit_rate\":1000,\"play_addr\":{\"url_list\":[\"https://cdn.example.com/origin.mp4\"]}},"
            "{\"width\":1080,\"height\":1920,\"bit_rate\":900,\"play_addr\":{\"url_list\":[\"https://cdn.example.com/1080.mp4\"]}}]}}]};</script>";
        NSArray *items = Extract(video, source, @"standard");
        CHECK(items.count == 1 && [items[0][@"video"] boolValue]);
        CHECK([items[0][@"remote"] isEqual:[NSURL URLWithString:@"https://cdn.example.com/default.mp4"]]);
        CHECK([Extract(video, source, @"origin").firstObject[@"remote"] isEqual:[NSURL URLWithString:@"https://cdn.example.com/origin.mp4"]]);
        CHECK([Extract(video, source, @"1080").firstObject[@"remote"] isEqual:[NSURL URLWithString:@"https://cdn.example.com/1080.mp4"]]);
        CHECK(!Extract(video, @"https://www.douyin.com/video/6914948781100338449", @"standard"));
        CHECK(!Extract(video, @"https://www.douyin.com.example.com/video/6914948781100338440", @"standard"));
        CHECK(!Extract(video, @"https://v.douyin.com/shortURL/", @"standard"));
        CHECK(Extract(video, @"https://www.douyin.com/jingxuan?modal_id=6914948781100338440", @"standard").count == 1);

        NSString *json = @"{\"entry\":{\"itemStruct\":{\"itemId\":\"6914948781100338440\",\"imageList\":["
            "{\"download_url_list\":[\"https://cdn.example.com/still.jpg\"],\"video\":{\"playAddr\":{\"urlList\":[\"https://cdn.example.com/motion.mov\"]}}},"
            "{\"url_list\":[\"http://cdn.example.com/ignore.jpg\",\"https://cdn.example.com/second.jpg\"]}]}}}";
        NSString *encoded = [json stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
        NSString *gallery = [NSString stringWithFormat:@"<script id='RENDER_DATA' type='application/json'>%@</script>", encoded];
        NSString *note = @"https://www.douyin.com/note/6914948781100338440";
        items = Extract(gallery, note, @"origin");
        CHECK(items.count == 2 && ![items[0][@"video"] boolValue] && ![items[1][@"video"] boolValue]);
        CHECK([items[0][@"remote"] isEqual:[NSURL URLWithString:@"https://cdn.example.com/still.jpg"]]);
        CHECK([items[0][@"remoteLiveVideo"] isEqual:[NSURL URLWithString:@"https://cdn.example.com/motion.mov"]]);
        CHECK([items[1][@"remote"] isEqual:[NSURL URLWithString:@"https://cdn.example.com/second.jpg"]]);
        CHECK(!items[1][@"remoteLiveVideo"]);
        CHECK([Extract(json, note, @"standard") isEqual:items]);
        CHECK(!Extract(@"<script>window.__INITIAL_STATE__ = {malformed: true};</script>", note, @"standard"));
        CHECK(!Extract([NSString stringWithFormat:@"{\"recommend\":%@}", json], note, @"standard"));
        puts("Douyin page parsing regressions passed");
        printf("%lu checks\n", (unsigned long)checks);
    }
    return 0;
}
