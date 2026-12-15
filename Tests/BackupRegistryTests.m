#import <Foundation/Foundation.h>
#import "CSBackupRegistry.h"
#import "CSCalendarImagePreferences.h"
#import "CSUICleanPreferences.h"
#include <math.h>
static NSUInteger assertions;
#define CHECK(condition) do { assertions++; if (!(condition)) { NSLog(@"FAIL line %d: %s", __LINE__, #condition); exit(1); } } while (0)
static NSDictionary *Entry(NSString *key) { return [CSBackupRegistry entryForDomain:@"standard" key:key]; }
static BOOL Valid(id value, NSDictionary *entry) { NSError *error=nil; BOOL ok=[CSBackupRegistry validateValue:value entry:entry error:&error]; CHECK(ok || error != nil); return ok; }

static void CheckVideoParseSettings(void) {
    NSString *key = @"com.wechat.enhance.video_parse.settings";
    NSDictionary *entry = Entry(key);
    CHECK([entry[@"module"] isEqual:@"video_parse"] && [entry[@"scope"] isEqual:@"global"] &&
          [entry[@"type"] isEqual:@"dictionary"] && entry[@"resource"] == nil);
    CHECK([CSBackupRegistry.moduleTitles[@"video_parse"] isEqual:@"视频解析"]);
    CHECK([CSBackupRegistry entryForDomain:@"legacy" key:key] == nil);
    CHECK(Entry([key stringByAppendingString:@".extra"]) == nil);

    NSDictionary *profile = @{@"id": @"custom-1", @"name": @"自定义解析",
        @"endpoint": @"https://parser.example.com/?mode=video&url=",
        @"domains": @[@"example.com", @"video.example.net"], @"quality": @"standard"};
    NSDictionary *settings = @{@"automatic": @YES, @"menu": @NO, @"profiles": @[profile],
        @"activeID": @"custom-1", @"defaultQuality": @"1080"};
    CHECK(Valid(settings, entry));
    NSMutableDictionary *legacy = [settings mutableCopy];
    legacy[@"defaultQuality"] = @"standard";
    CHECK(Valid(legacy, entry));

    for (NSDictionary *overrides in @[
        @{@"automatic": @2},
        @{@"menu": @"yes"},
        @{@"profiles": @[profile, profile]},
        @{@"profiles": @[@42]},
        @{@"activeID": @"missing"},
        @{@"defaultQuality": @"unknown"},
        @{@"pendingJobs": @[]}
    ]) {
        NSMutableDictionary *invalid = [settings mutableCopy];
        [invalid addEntriesFromDictionary:overrides];
        CHECK(!Valid(invalid, entry));
    }
    for (NSDictionary *overrides in @[
        @{@"endpoint": @"http://parser.example.com/?url="},
        @{@"endpoint": @"https://user:pass@parser.example.com/?url="},
        @{@"endpoint": @"https://parser.example.com/#url="},
        @{@"domains": @[@"https://example.com"]},
        @{@"domains": @[@42]},
        @{@"quality": @"unknown"},
        @{@"unexpected": @"value"}
    ]) {
        NSMutableDictionary *invalidProfile = [profile mutableCopy];
        [invalidProfile addEntriesFromDictionary:overrides];
        NSMutableDictionary *invalid = [settings mutableCopy];
        invalid[@"profiles"] = @[invalidProfile];
        CHECK(!Valid(invalid, entry));
    }
}

static void CheckHomeAndStatisticsSettings(void) {
    NSDictionary *position=Entry(@"com.wechat.enhance.friend_check.progress_position");
    CHECK([position[@"module"] isEqual:@"friend_check"] && [position[@"scope"] isEqual:@"global"]);
    CHECK([CSBackupRegistry.moduleTitles[@"friend_check"] isEqual:@"好友检测浮窗"]);
    CHECK(!Entry(@"com.wechat.enhance.friend_check.state.wxid_test"));
    CHECK(Valid(@{@"x":@0,@"y":@1},position) && Valid(@{@"x":@0.55,@"y":@0.42},position));
    for (id invalid in @[@{@"x":@0.5},@{@"x":@1,@"y":@0,@"text":@"no"},@{@"x":@0,@"z":@1},
                         @{@"x":@(-0.01),@"y":@0},@{@"x":@1,@"y":@1.01},@{@"x":@YES,@"y":@0},
                         @{@"x":@"0",@"y":@1},@{@"x":@(NAN),@"y":@0},@{@"x":@0,@"y":@(INFINITY)}])
        CHECK(!Valid(invalid,position));
    for (NSString *key in @[@"com.wechat.enhance.home.icon_background",@"com.wechat.enhance.home.disclosure_arrow",
                            @"com.wechat.enhance.message_statistics.enabled"]) {
        NSDictionary *entry=Entry(key);
        CHECK([entry[@"module"] isEqual:([key containsString:@".home."] ? @"home_theme" : @"message_statistics")]);
        CHECK([entry[@"scope"] isEqual:@"global"] && [entry[@"type"] isEqual:@"bool"]);
        CHECK(Valid(@YES,entry) && Valid(@NO,entry) && !Valid(@2,entry) && !Valid(@"YES",entry));
        CHECK([CSBackupRegistry statisticsAccountForKey:key]==nil);
    }
    CHECK([CSBackupRegistry.moduleTitles[@"message_statistics"] isEqual:@"消息统计"]);
    NSString *owner=@"wxid_test", *prefix=@"com.wechat.enhance.message_statistics.";
    NSArray *keys=[CSBackupRegistry statisticsKeysForAccount:owner];
    CHECK(keys.count==5 && ![CSBackupRegistry statisticsKeysForAccount:@"bad.account"].count);
    for (NSString *name in @[@"top10_remark",@"ai.enabled",@"ai.prompt",@"ai.connection",@"incoming"]) {
        NSString *key=[NSString stringWithFormat:@"%@%@.%@",prefix,name,owner];
        CHECK([keys containsObject:key] && [[CSBackupRegistry statisticsAccountForKey:key] isEqual:owner]);
        NSDictionary *entry=Entry(key);
        CHECK([entry[@"module"] isEqual:@"message_statistics"] && ![CSBackupRegistry.entries containsObject:entry]);
        CHECK([entry[@"scope"] isEqual:([name isEqual:@"incoming"] ? @"relationship" : @"account")]);
        CHECK(![CSBackupRegistry entryForDomain:@"legacy" key:key]);
        CHECK(!Entry([key stringByAppendingString:@".extra"]));
        if ([name isEqual:@"ai.prompt"] || [name isEqual:@"ai.connection"]) {
            NSUInteger limit=[name isEqual:@"ai.prompt"] ? 4000 : 200;
            NSString *text=[@"a" stringByPaddingToLength:limit withString:@"b" startingAtIndex:0];
            CHECK(Valid(text,entry) && !Valid([text stringByAppendingString:@"x"],entry));
            CHECK(!Valid(@YES,entry) && !Valid(@" ",entry));
        } else if (![name isEqual:@"incoming"]) {
            CHECK(Valid(@YES,entry) && Valid(@NO,entry) && !Valid(@2,entry) && !Valid(@"NO",entry));
        }
    }
    for (NSString *suffix in @[@"incoming.",@"ai.prompt.bad/account",@"ai.credential.wxid_test",@"cache.wxid_test"])
        CHECK(!Entry([prefix stringByAppendingString:suffix]));
    NSDictionary *incoming=Entry([prefix stringByAppendingString:@"incoming.wxid_test"]);
    NSString *group=@"room@chatroom";
    NSDictionary *privateRule=@{@"statistics":@YES,@"analyze":@NO,@"aiMembers":@[]};
    NSDictionary *groupRule=@{@"statistics":@YES,@"analyze":@YES,@"aiMembers":@[@"member"]};
    CHECK(Valid(@{group:groupRule,@"peer":privateRule},incoming));
    CHECK(!Valid(@{owner:privateRule},incoming) && !Valid(@{@"peer":groupRule},incoming));
    CHECK(!Valid(@{@"bad id":privateRule},incoming) && !Valid(@{group:@{}},incoming));
    for (NSDictionary *change in @[@{@"statistics":@2},@{@"analyze":@"YES"},@{@"text":@"payload"},
          @{@"aiMembers":@[]},@{@"aiMembers":@[owner]},@{@"aiMembers":@[group]},@{@"aiMembers":@[@"a",@"a"]},
          @{@"aiMembers":@[@2]},@{@"aiMembers":@[@"bad id"]},@{@"aiMembers":@"member"}]) {
        NSMutableDictionary *rule=[groupRule mutableCopy];
        [rule addEntriesFromDictionary:change];
        CHECK(!Valid(@{group:rule},incoming));
    }
}

int main(void) { @autoreleasepool {
    CheckHomeAndStatisticsSettings();
    CheckVideoParseSettings();
    CHECK([CSBackupRegistry entryForDomain:@"legacy" key:@"roundAvatar"] != nil);
    CHECK([CSBackupRegistry entryForDomain:@"standard" key:@"roundAvatar"] == nil);
    CHECK([CSBackupRegistry entryForDomain:@"layout" key:@"font.chat_size"] != nil);
    CHECK([CSBackupRegistry entryForDomain:@"com.wechat.enhance" key:@"font.chat_size"] == nil);
    CHECK(Entry(@"GameCheat_Enabled") != nil);
    CHECK(Entry(@"WCTimeLineMessageTailText") != nil);
    CHECK(Entry(@"kReceiveTransferAutoEnableKey") != nil);
    NSDictionary *hideHomePlus=Entry(CSHideHomePlusEnabledKey);
    CHECK([hideHomePlus[@"module"] isEqual:@"ui"] && [hideHomePlus[@"scope"] isEqual:@"global"]);
    CHECK(Valid(@YES,hideHomePlus) && Valid(@NO,hideHomePlus) && !Valid(@2,hideHomePlus));
    NSDictionary *hideContactsSearchBar=Entry(CSHideContactsSearchBarEnabledKey);
    CHECK([hideContactsSearchBar[@"module"] isEqual:@"ui"] && [hideContactsSearchBar[@"scope"] isEqual:@"global"]);
    CHECK(Valid(@YES,hideContactsSearchBar) && Valid(@NO,hideContactsSearchBar) && !Valid(@2,hideContactsSearchBar));
    NSDictionary *hideDesktopLogin = Entry(CSHideDesktopLoginEnabledKey);
    CHECK([hideDesktopLogin[@"module"] isEqual:@"ui"] && [hideDesktopLogin[@"scope"] isEqual:@"global"] &&
          [hideDesktopLogin[@"type"] isEqual:@"bool"] && hideDesktopLogin[@"resource"] == nil);
    CHECK(Valid(@YES, hideDesktopLogin) && Valid(@NO, hideDesktopLogin) && !Valid(@"YES", hideDesktopLogin) && !Valid(@2, hideDesktopLogin));
    CHECK([CSBackupRegistry entryForDomain:@"legacy" key:CSHideDesktopLoginEnabledKey] == nil);
    NSDictionary *groupPageTransition=Entry(@"com.wechat.enhance.chat_group.page_transition_enabled");
    CHECK([groupPageTransition[@"module"] isEqual:@"groups"] && [groupPageTransition[@"scope"] isEqual:@"global"] && [groupPageTransition[@"type"] isEqual:@"bool"]);
    CHECK(Valid(@YES,groupPageTransition) && Valid(@NO,groupPageTransition));
    CHECK(!Valid(@"YES",groupPageTransition) && !Valid(@2,groupPageTransition) && !Valid(@0.5,groupPageTransition));
    CHECK([CSBackupRegistry entryForDomain:@"legacy" key:@"com.wechat.enhance.chat_group.page_transition_enabled"]==nil);
    for (NSString *key in @[@"com.wechat.enhance.chat_group.region_background_color", @"com.wechat.enhance.chat_group.region_background_color_dark"]) {
        NSDictionary *entry=Entry(key);
        CHECK([entry[@"module"] isEqual:@"groups"] && [entry[@"scope"] isEqual:@"global"] && [entry[@"type"] isEqual:@"data"]);
        CHECK(Valid([@"color archive" dataUsingEncoding:NSUTF8StringEncoding],entry) && !Valid(@"invalid",entry));
    }
    NSDictionary *regionCorner=Entry(@"com.wechat.enhance.chat_group.region_corner_percent");
    CHECK([regionCorner[@"module"] isEqual:@"groups"] && [regionCorner[@"scope"] isEqual:@"global"] && [regionCorner[@"type"] isEqual:@"number"]);
    CHECK(Valid(@0,regionCorner) && Valid(@42.5,regionCorner) && Valid(@100,regionCorner));
    CHECK(!Valid(@YES,regionCorner) && !Valid(@NO,regionCorner) && !Valid(@"50",regionCorner));
    CHECK(!Valid(@(-0.01),regionCorner) && !Valid(@100.01,regionCorner) && !Valid(@(NAN),regionCorner));
    NSDictionary *regionInset=Entry(@"com.wechat.enhance.chat_group.region_horizontal_inset");
    CHECK([regionInset[@"module"] isEqual:@"groups"] && [regionInset[@"scope"] isEqual:@"global"]);
    CHECK(Valid(@0,regionInset) && Valid(@15.5,regionInset) && Valid(@30,regionInset));
    CHECK(!Valid(@NO,regionInset) && !Valid(@(-0.01),regionInset) && !Valid(@30.01,regionInset));
    NSDictionary *homeIndex=Entry(@"com.wechat.enhance.home_theme.index"),*homeRGB=Entry(@"com.wechat.enhance.home_theme.custom_rgb");
    CHECK([homeIndex[@"module"] isEqual:@"home_theme"] && [homeIndex[@"scope"] isEqual:@"global"]);
    CHECK([CSBackupRegistry.moduleTitles[@"home_theme"] isEqual:@"首页调色"]);
    CHECK(Valid(@0,homeIndex) && Valid(@4,homeIndex));
    CHECK(!Valid(@(-1),homeIndex) && !Valid(@5,homeIndex) && !Valid(@0.5,homeIndex) && !Valid(@"1",homeIndex));
    CHECK(Valid(@0,homeRGB) && Valid(@0xffffff,homeRGB));
    CHECK(!Valid(@(-1),homeRGB) && !Valid(@0x1000000,homeRGB) && !Valid(@1.5,homeRGB) && !Valid(@"ffffff",homeRGB));
    NSDictionary *momentsLayout=Entry(@"com.wechat.enhance.moments_layout.enabled");
    CHECK([momentsLayout[@"module"] isEqual:@"moments_layout"] && [momentsLayout[@"scope"] isEqual:@"global"] && [momentsLayout[@"type"] isEqual:@"bool"]);
    CHECK([CSBackupRegistry.moduleTitles[@"moments_layout"] isEqual:@"朋友圈布局"]);
    CHECK(Valid(@YES,momentsLayout) && Valid(@NO,momentsLayout));
    CHECK(!Valid(@"YES",momentsLayout) && !Valid(@2,momentsLayout));
    CHECK([CSBackupRegistry entryForDomain:@"legacy" key:@"com.wechat.enhance.moments_layout.enabled"] == nil);
    CHECK(Entry(@"com.wechat.enhance.moments_layout.unknown") == nil);
    CHECK([CSBackupRegistry.moduleTitles[@"calendar_image"] isEqual:@"日历图片"]);
    for (NSString *suffix in @[@"image_enabled", @"calendar_enabled", @"above", @"image_path", @"weather_enabled", @"weather_air", @"weather_remind"]) {
        NSString *key=[@"com.wechat.enhance.calendar_image." stringByAppendingString:suffix];
        NSDictionary *entry=Entry(key);
        CHECK([entry[@"module"] isEqual:@"calendar_image"] && [entry[@"scope"] isEqual:@"global"]);
        CHECK([CSBackupRegistry entryForDomain:@"legacy" key:key]==nil);
        if ([suffix isEqual:@"image_path"]) {
            CHECK([entry[@"type"] isEqual:@"string"] && [entry[@"resource"] isEqual:@"file"]);
            CHECK(Valid(@"/path/to/banner.png",entry) && !Valid(@YES,entry));
        } else {
            CHECK([entry[@"type"] isEqual:@"bool"] && !entry[@"resource"]);
            CHECK(Valid(@YES,entry) && Valid(@NO,entry) && !Valid(@2,entry));
        }
    }
    CHECK(Valid(@0,Entry(CSWeatherStyleKey)) && Valid(@2,Entry(CSWeatherStyleKey)) && !Valid(@3,Entry(CSWeatherStyleKey)));
    CHECK(Valid(@0,Entry(CSWeatherSourceKey)) && Valid(@1,Entry(CSWeatherSourceKey)) && Valid(@2,Entry(CSWeatherSourceKey)) && !Valid(@3,Entry(CSWeatherSourceKey)));
    CHECK(Valid(@1,Entry(CSWeatherCountKey)) && Valid(@3,Entry(CSWeatherCountKey)) && !Valid(@0,Entry(CSWeatherCountKey)));
    CHECK(!Valid(@YES,Entry(CSWeatherCountKey)) && !Valid(@1.5,Entry(CSWeatherCountKey)) && !Valid(@4,Entry(CSWeatherCountKey)));
    NSDictionary *detailCount=Entry(CSWeatherDetailCountKey);
    CHECK([detailCount[@"module"] isEqual:@"calendar_image"] && [detailCount[@"scope"] isEqual:@"global"]);
    for (id value in @[@3,@5,@10,@15,@20,@30]) CHECK(Valid(value,detailCount));
    for (id value in @[@YES,@NO,@0,@1,@2,@4,@8,@9,@11,@25,@31,@(-5),@10.5,@"10"]) CHECK(!Valid(value,detailCount));
    CHECK(Valid(@"杭州市临平区",Entry(CSWeatherCityKey)) && !Valid(@"北京\n",Entry(CSWeatherCityKey)));
    CHECK(!Valid([@"杭" stringByPaddingToLength:65 withString:@"州" startingAtIndex:0],Entry(CSWeatherCityKey)));
    CHECK(!Entry(@"com.wechat.enhance.calendar_image.weather_token"));
    NSArray *guardIdentifiers=@[@"enabled",@"scoped_queries",@"environment",@"frameworks",@"provision_path",
        @"provision_read",@"receipt",@"crash_block",@"crash_monitor",@"checks",@"images",@"safe_mode",
        @"friend_scope",@"device_checks",@"basic_data",@"cc_data",@"detection_results",
        @"experiment_reports",@"jailbreak_paths",@"url_schemes",@"security_collection",
        @"client_reports",@"crash_reports",@"extended_monitoring",@"extended_identity",@"device_summaries",@"system_vendor_id"];
    CHECK(guardIdentifiers.count==27); // 25 active choices, master and scope.
    NSArray *retiredGuardIdentifiers=@[@"bundle_info",@"vendor_id",@"device_report",@"fingerprint_data",@"risk_results",
        @"policy_completion",@"device_reports",@"safety_reports",@"behavior_reports",@"detection_reports",@"tls_trust",@"tls_pinning"];
    CHECK(retiredGuardIdentifiers.count==12);
    NSUInteger guardFields=0;
    for(NSDictionary *entry in CSBackupRegistry.entries)if([entry[@"module"] isEqual:@"client_guard"])guardFields++;
    CHECK(guardFields==guardIdentifiers.count);
    CHECK([CSBackupRegistry.moduleTitles[@"client_guard"] isEqual:@"反检测"]);
    for(NSString *identifier in guardIdentifiers){
        NSString *key=[@"com.wechat.enhance.client_guard." stringByAppendingString:identifier];
        NSDictionary *entry=Entry(key);
        CHECK([entry[@"module"] isEqual:@"client_guard"] && [entry[@"scope"] isEqual:@"global"] && [entry[@"type"] isEqual:@"bool"]);
        CHECK(Valid(@YES,entry) && Valid(@NO,entry));
        CHECK(!Valid(@"YES",entry) && !Valid(@2,entry));
        CHECK([CSBackupRegistry entryForDomain:@"legacy" key:key]==nil);
    }
    // Revoked identities do not alias an active ability, even when old backup
    // metadata claims the same module/type/scope as an active guard preference.
    for(NSString *identifier in retiredGuardIdentifiers){
        NSString *key=[@"com.wechat.enhance.client_guard." stringByAppendingString:identifier];
        CHECK(![guardIdentifiers containsObject:identifier]);
        for(NSString *domain in @[@"standard",@"legacy",@"layout"])
            CHECK([CSBackupRegistry entryForDomain:domain key:key]==nil);
        NSDictionary *oldMetadata=@{@"domain":@"standard",@"key":key,@"module":@"client_guard",@"type":@"bool",@"scope":@"global"};
        CHECK(!Valid(@YES,oldMetadata) && !Valid(@NO,oldMetadata));
        CHECK([CSBackupRegistry isRetiredClientGuardDomain:@"standard" key:key]);
        CHECK(![CSBackupRegistry isRetiredClientGuardDomain:@"legacy" key:key]);
        CHECK(([CSBackupRegistry validateRetiredClientGuardField:@{@"domain":@"standard",@"key":key,@"present":@YES,@"value":@NO} error:NULL]));
        CHECK(([CSBackupRegistry validateRetiredClientGuardField:@{@"domain":@"standard",@"key":key,@"present":@NO} error:NULL]));
        CHECK((![CSBackupRegistry validateRetiredClientGuardField:@{@"domain":@"standard",@"key":key,@"present":@YES,@"value":@2} error:NULL]));
        CHECK((![CSBackupRegistry validateRetiredClientGuardField:@{@"domain":@"standard",@"key":key,@"present":@NO,@"fallbackAsset":@"csbackup:fake"} error:NULL]));
    }
    // Only user choices travel in a backup; device-local identifiers and observations do not.
    for(NSString *identifier in @[@"vendor_uuid",@"local_vendor_uuid",@"local_advertising_uuid",@"local_device_uuid",@"image_names",@"diagnostics",@"disabled",@"unknown"])
        CHECK(Entry([@"com.wechat.enhance.client_guard." stringByAppendingString:identifier])==nil);
    NSDictionary *favoriteVoice=Entry(@"com.wechat.enhance.voice_forward.favorite_enabled");
    CHECK([favoriteVoice[@"module"] isEqual:@"message_actions"] && [favoriteVoice[@"scope"] isEqual:@"global"] && [favoriteVoice[@"type"] isEqual:@"bool"]);
    CHECK(Valid(@YES,favoriteVoice) && Valid(@NO,favoriteVoice));
    CHECK(!Valid(@"YES",favoriteVoice) && !Valid(@2,favoriteVoice));
    CHECK([CSBackupRegistry entryForDomain:@"legacy" key:@"com.wechat.enhance.voice_forward.favorite_enabled"]==nil);
    for (NSString *key in @[@"com.wechat.enhance.voice_playback.progress_enabled"]) {
        NSDictionary *playback=Entry(key);
        CHECK([playback[@"module"] isEqual:@"message_actions"] && [playback[@"scope"] isEqual:@"global"] && [playback[@"type"] isEqual:@"bool"]);
        CHECK(Valid(@YES,playback) && Valid(@NO,playback));
        CHECK(!Valid(@"YES",playback) && !Valid(@2,playback));
        CHECK([CSBackupRegistry entryForDomain:@"legacy" key:key]==nil);
    }
    for (NSString *key in @[@"com.wechat.enhance.unknown", @"AppleLanguages", @"CSAuthorizationStatus", @"CSLastAuthorizationCheckTime", @"com.wechat.enhance.redenvelop.totalCount", @"com.wechat.enhance.redenvelop.totalAmount", @"kReceiveTransferTotalCountKey", @"kReceiveTransferTotalAmountKey", @"com.wechat.enhance.chat_group.profile_backups", @"com.wechat.enhance.chat_group.legacy_backup"]) CHECK(Entry(key)==nil);
    NSString *prefix=@"com.wechat.enhance.chat_group.selection.";
    CHECK(Entry([prefix stringByAppendingString:@"wxid_abc-123"]) != nil);
    for (NSString *suffix in @[@"",@"../x",@"a/b",@"a.b",@"a b",@"<account>"]) CHECK(Entry([prefix stringByAppendingString:suffix])==nil);
    CHECK(Valid(@YES,Entry(@"GameCheat_Enabled")));
    CHECK(!Valid(@"YES",Entry(@"GameCheat_Enabled")));
    CHECK(!Valid(@2,Entry(@"GameCheat_Enabled")));
    CHECK(Valid(@0,Entry(@"GameCheat_Enabled")));
    CHECK(Valid(@1,Entry(@"GameCheat_Enabled")));
    CHECK(!Valid(@(NAN),[CSBackupRegistry entryForDomain:@"layout" key:@"font.chat_size"]));
    CHECK(!Valid(@"17",[CSBackupRegistry entryForDomain:@"layout" key:@"font.chat_size"]));
    CHECK(Valid(@[@"room@chatroom"],Entry(@"com.wechat.enhance.redenvelop.allowedGroups")));
    CHECK(!Valid(@[@12],Entry(@"com.wechat.enhance.redenvelop.allowedGroups")));
    CHECK([Entry(@"com.wechat.enhance.redenvelop.allowedGroups")[@"scope"] isEqual:@"relationship"]);
    CHECK(Entry(@"com.wechat.enhance.redenvelop.allowedGroups")[@"resource"]==nil);
    CHECK(Entry(@"com.wechat.enhance.redenvelop.blockedGroups")[@"resource"]==nil);
    CHECK([Entry(@"com.wechat.tweak.navigation.contact.overrides")[@"resource"] isEqual:@"contacts"]);
    CHECK([Entry(@"com.wechat.tweak.navigation.separator.image")[@"resource"] isEqual:@"file"]);
    CHECK([Entry(@"com.wechat.enhance.tabbar_style.icon.selected.chat")[@"resource"] isEqual:@"file"]);
    NSDictionary *clickEffect=Entry(@"com.wechat.enhance.tabbar_style.click_effect");
    CHECK([clickEffect[@"module"] isEqual:@"tabbar"] && [clickEffect[@"scope"] isEqual:@"global"]);
    CHECK(Valid(@0,clickEffect) && Valid(@1,clickEffect));
    CHECK(!Valid(@"1",clickEffect));
    NSDictionary *tabbarSwipe=Entry(@"com.wechat.enhance.tabbar_style.swipe_switch");
    CHECK([tabbarSwipe[@"module"] isEqual:@"tabbar"] && [tabbarSwipe[@"scope"] isEqual:@"global"] && [tabbarSwipe[@"type"] isEqual:@"bool"]);
    CHECK(Valid(@YES,tabbarSwipe) && Valid(@NO,tabbarSwipe) && !Valid(@"YES",tabbarSwipe) && !Valid(@2,tabbarSwipe));
    NSDictionary *centerCrystal=Entry(@"com.wechat.enhance.tabbar_style.center_crystal_enabled");
    CHECK([centerCrystal[@"module"] isEqual:@"tabbar"] && [centerCrystal[@"scope"] isEqual:@"global"] &&
          [centerCrystal[@"type"] isEqual:@"bool"]);
    CHECK(Valid(@YES,centerCrystal) && Valid(@NO,centerCrystal) && !Valid(@"YES",centerCrystal) && !Valid(@2,centerCrystal));
    for (NSString *component in @[@"red",@"green",@"blue",@"alpha"]) {
        NSString *key=[@"com.wechat.enhance.tabbar_style.selected_icon_color." stringByAppendingString:component];
        NSDictionary *entry=Entry(key);
        CHECK([entry[@"module"] isEqual:@"tabbar"] && [entry[@"scope"] isEqual:@"global"] && [entry[@"type"] isEqual:@"number"]);
        CHECK(Valid(@0,entry) && Valid(@0.5,entry) && Valid(@1,entry));
        CHECK(!Valid(@(-0.01),entry) && !Valid(@1.01,entry) && !Valid(@(NAN),entry) && !Valid(@(INFINITY),entry) && !Valid(@"0.5",entry));
        CHECK([CSBackupRegistry entryForDomain:@"legacy" key:key]==nil);
    }
    CHECK(Entry(@"com.wechat.enhance.tabbar_style.selected_icon_color.purple")==nil);
    for (NSString *color in @[@"function_background_color",@"function_icon_color",@"indicator_color"]) {
        NSString *colorPrefix=[@"com.wechat.enhance.tabbar_style." stringByAppendingString:color];
        for (NSString *component in @[@"red",@"green",@"blue",@"alpha"]) {
            NSString *key=[[colorPrefix stringByAppendingString:@"."] stringByAppendingString:component];
            NSDictionary *entry=Entry(key);
            CHECK([entry[@"module"] isEqual:@"tabbar"] && [entry[@"scope"] isEqual:@"global"] &&
                  [entry[@"type"] isEqual:@"number"] && [entry[@"domain"] isEqual:@"standard"] && entry[@"resource"]==nil);
            CHECK(Valid(@0,entry) && Valid(@0.5,entry) && Valid(@1,entry));
            for (id value in @[@(-0.01),@1.01,@(NAN),@(INFINITY),@"0.5",NSNull.null,@[],@{}]) CHECK(!Valid(value,entry));
            CHECK([CSBackupRegistry entryForDomain:@"legacy" key:key]==nil);
        }
        for (NSString *suffix in @[@"",@".purple",@".alpha.extra"])
            CHECK(Entry([colorPrefix stringByAppendingString:suffix])==nil);
    }
    NSDictionary *contentWidth=Entry(@"com.wechat.enhance.tabbar_style.content_width");
    CHECK([contentWidth[@"module"] isEqual:@"tabbar"] && [contentWidth[@"scope"] isEqual:@"global"] && [contentWidth[@"type"] isEqual:@"number"]);
    for (NSNumber *value in @[@0,@176,@300.5,@1024]) CHECK(Valid(value,contentWidth));
    for (id value in @[@(-1),@1,@175.99,@1024.01,@(NAN),@(INFINITY),@"300",@[@300]]) CHECK(!Valid(value,contentWidth));
    CHECK([CSBackupRegistry entryForDomain:@"legacy" key:@"com.wechat.enhance.tabbar_style.content_width"]==nil);
    NSDictionary *structure=Entry(@"com.wechat.enhance.tabbar_style.structure");
    CHECK([structure[@"module"] isEqual:@"tabbar"] && [structure[@"scope"] isEqual:@"global"]);
    CHECK(Valid(@0,structure) && Valid(@1,structure) && Valid(@2,structure));
    CHECK(!Valid(@(-1),structure) && !Valid(@3,structure) && !Valid(@0.5,structure) && !Valid(@"1",structure));
    NSDictionary *material=Entry(@"com.wechat.enhance.tabbar_style.material");
    CHECK([material[@"module"] isEqual:@"tabbar"] && [material[@"scope"] isEqual:@"global"] &&
        [material[@"type"] isEqual:@"number"] && material[@"resource"]==nil);
    CHECK(Valid(@0,material) && Valid(@1,material));
    for (id value in @[@(-1),@2,@0.5,@(NAN),@(INFINITY),@"1",@YES,@NO,NSNull.null,@[],@{}]) CHECK(!Valid(value,material));
    CHECK([CSBackupRegistry entryForDomain:@"legacy" key:@"com.wechat.enhance.tabbar_style.material"]==nil);
    CHECK(Entry(@"com.wechat.enhance.tabbar_style.material.extra")==nil);
    for (NSArray *range in @[@[@"function_gap",@0,@32],@[@"function_size",@44,@80],@[@"center_button_scale",@0.75,@1.8]]) {
        NSString *key=[@"com.wechat.enhance.tabbar_style." stringByAppendingString:range[0]];
        NSDictionary *entry=Entry(key);
        CHECK([entry[@"module"] isEqual:@"tabbar"] && [entry[@"scope"] isEqual:@"global"] && [entry[@"type"] isEqual:@"number"]);
        CHECK(Valid(range[1],entry) && Valid(range[2],entry));
        CHECK(!Valid(@([range[1] doubleValue]-0.01),entry) && !Valid(@([range[2] doubleValue]+0.01),entry));
        CHECK(!Valid(@(NAN),entry) && !Valid(@(INFINITY),entry) && !Valid(@"52",entry));
        CHECK([CSBackupRegistry entryForDomain:@"legacy" key:key]==nil);
    }
    NSDictionary *functionSize=Entry(@"com.wechat.enhance.tabbar_style.function_size");
    CHECK(Valid(@72,functionSize) && Valid(@80,functionSize) && !Valid(@81,functionSize));
    NSDictionary *functionBorderWidth=Entry(@"com.wechat.enhance.tabbar_style.function_border_width");
    CHECK([functionBorderWidth[@"module"] isEqual:@"tabbar"] && [functionBorderWidth[@"scope"] isEqual:@"global"] &&
          [functionBorderWidth[@"type"] isEqual:@"number"] && functionBorderWidth[@"resource"]==nil);
    for (NSNumber *value in @[@0,@0.5,@1.25,@6]) CHECK(Valid(value,functionBorderWidth));
    for (id value in @[@(-.01),@6.01,@(NAN),@(INFINITY),@"0.5",@YES,@NO,NSNull.null,@[],@{}]) CHECK(!Valid(value,functionBorderWidth));
    CHECK([CSBackupRegistry entryForDomain:@"legacy" key:@"com.wechat.enhance.tabbar_style.function_border_width"]==nil);
    CHECK(Entry(@"com.wechat.enhance.tabbar_style.function_border_width.extra")==nil);
    NSDictionary *functionAction=Entry(@"com.wechat.enhance.tabbar_style.function_action");
    CHECK([functionAction[@"module"] isEqual:@"tabbar"] && [functionAction[@"type"] isEqual:@"string"]);
    for (NSString *identifier in @[@"scan",@"wallet",@"moments",@"my_qrcode",@"favorites",@"plugin_home",@"profile",@"create_group",@"add_friend",@"emoji_store",@"panel_settings",@"payment_code",@"channels",@"file_transfer",@"chat_background",@"receive_code",@"my_moments",@"create_note",@"switch_account",@"dark_mode",@"global_search"]) CHECK(Valid(identifier,functionAction));
    CHECK(!Valid(@"unknown",functionAction) && !Valid(@"",functionAction) && !Valid(@1,functionAction) && !Valid(@[@"scan"],functionAction));
    CHECK(Valid(@"message_statistics",functionAction));
    NSDictionary *panelEnabled=Entry(@"com.wechat.enhance.quick_panel.enabled");
    NSDictionary *panelLocations=Entry(@"com.wechat.enhance.quick_panel.trigger_locations");
    NSDictionary *panelActions=Entry(@"com.wechat.enhance.quick_panel.selected_actions");
    NSDictionary *panelStyle=Entry(@"com.wechat.enhance.quick_panel.background_style");
    NSDictionary *panelColor=Entry(@"com.wechat.enhance.quick_panel.background_color_hex");
    NSDictionary *panelOpacity=Entry(@"com.wechat.enhance.quick_panel.background_opacity");
    NSDictionary *panelImage=Entry(@"com.wechat.enhance.quick_panel.background_image_path");
    NSDictionary *panelTextColor=Entry(@"com.wechat.enhance.quick_panel.text_color_hex");
    NSDictionary *panelIconColor=Entry(@"com.wechat.enhance.quick_panel.icon_color_hex");
    CHECK([CSBackupRegistry.moduleTitles[@"quick_panel"] isEqual:@"快捷面板"]);
    CHECK([panelEnabled[@"type"] isEqual:@"bool"] && [panelLocations[@"type"] isEqual:@"number"] && [panelActions[@"type"] isEqual:@"array"]);
    NSUInteger panelFields=0;
    for (NSDictionary *entry in CSBackupRegistry.entries) if ([entry[@"module"] isEqual:@"quick_panel"]) panelFields++;
    CHECK(panelFields==9);
    for (NSDictionary *entry in @[panelEnabled,panelLocations,panelActions,panelStyle,panelColor,panelOpacity,panelTextColor,panelIconColor]) {
        CHECK([entry[@"module"] isEqual:@"quick_panel"] && [entry[@"scope"] isEqual:@"global"] && [entry[@"domain"] isEqual:@"standard"] && entry[@"resource"]==nil);
        CHECK([CSBackupRegistry entryForDomain:@"legacy" key:entry[@"key"]]==nil);
    }
    CHECK(Valid(@YES,panelEnabled) && Valid(@NO,panelEnabled) && Valid(@0,panelEnabled) && Valid(@1,panelEnabled));
    CHECK(!Valid(@"YES",panelEnabled) && !Valid(@2,panelEnabled) && !Valid(@(-1),panelEnabled) && !Valid(@0.5,panelEnabled));
    CHECK(Valid(@1,panelLocations) && Valid(@2,panelLocations) && Valid(@3,panelLocations));
    CHECK(!Valid(@0,panelLocations) && !Valid(@4,panelLocations) && !Valid(@(-1),panelLocations) && !Valid(@1.5,panelLocations));
    CHECK(!Valid(@"1",panelLocations) && !Valid(@(NAN),panelLocations) && !Valid(@(INFINITY),panelLocations));
    CHECK([panelImage[@"resource"] isEqual:@"file"] && [panelImage[@"module"] isEqual:@"quick_panel"]);
    CHECK(Valid(@"default",panelStyle) && Valid(@"color",panelStyle) && Valid(@"image",panelStyle));
    CHECK(!Valid(@"blur",panelStyle) && !Valid(@1,panelStyle));
    for (NSDictionary *color in @[panelColor,panelTextColor,panelIconColor]) {
        CHECK([color[@"type"] isEqual:@"string"]);
        CHECK(Valid(@"#000000",color) && Valid(@"#ABCDEF",color) && Valid(@"#FFFFFF",color));
        CHECK(!Valid(@"#abcdef",color) && !Valid(@"#GG0000",color) && !Valid(@"ABCDEF",color) && !Valid(@"#000000FF",color));
        CHECK(!Valid(@"",color) && !Valid(@" #123456",color) && !Valid(@"#12345",color));
        CHECK(!Valid(@17,color) && !Valid(NSNull.null,color) && !Valid(@{},color));
    }
    CHECK(Valid(@0,panelOpacity) && Valid(@1,panelOpacity) && Valid(@0.35,panelOpacity));
    CHECK(!Valid(@(-0.1),panelOpacity) && !Valid(@1.1,panelOpacity) && !Valid(@(NAN),panelOpacity) && !Valid(@(INFINITY),panelOpacity) && !Valid(@"0.5",panelOpacity));
    NSArray *legacyPanelIdentifiers=@[@"scan",@"wallet",@"moments",@"my_qrcode",@"favorites",@"plugin_home",@"profile",@"create_group",@"add_friend",@"emoji_store",@"panel_settings"];
    CHECK(legacyPanelIdentifiers.count==11 && Valid(legacyPanelIdentifiers,panelActions));
    NSArray *newPanelIdentifiers=@[@"payment_code",@"channels",@"file_transfer"];
    NSArray *panelIdentifiers=[legacyPanelIdentifiers arrayByAddingObjectsFromArray:newPanelIdentifiers];
    CHECK(panelIdentifiers.count==14 && Valid(panelIdentifiers,panelActions));
    NSArray *allPanelIdentifiers=[panelIdentifiers arrayByAddingObject:@"chat_background"];
    CHECK(allPanelIdentifiers.count==15 && Valid(allPanelIdentifiers,panelActions) && Valid(@[@"chat_background"],panelActions));
    NSArray *sixteenPanelIdentifiers=[allPanelIdentifiers arrayByAddingObject:@"receive_code"];
    CHECK(sixteenPanelIdentifiers.count==16 && Valid(sixteenPanelIdentifiers,panelActions));
    CHECK(Valid(@[@"receive_code"],panelActions) && Valid(@[@"receive_code",@"payment_code"],panelActions));
    CHECK(!Valid(@[@"receive_code",@"receive_code"],panelActions) && !Valid(@[@"receive_code.extra"],panelActions));
    CHECK(!Valid(@[@"receive_code",NSNull.null],panelActions));
    NSArray *seventeenPanelIdentifiers=[sixteenPanelIdentifiers arrayByAddingObject:@"my_moments"];
    CHECK(seventeenPanelIdentifiers.count==17 && Valid(seventeenPanelIdentifiers,panelActions));
    CHECK(Valid(@[@"my_moments"],panelActions) && Valid(@[@"my_moments",@"moments"],panelActions) && Valid(@[@"moments",@"my_moments"],panelActions));
    CHECK(!Valid(@[@"my_moments",@"my_moments"],panelActions) && !Valid(@[@"my_moments.extra"],panelActions));
    CHECK(!Valid(@[@"my_moments",NSNull.null],panelActions));
    NSArray *nineteenPanelIdentifiers=[seventeenPanelIdentifiers arrayByAddingObjectsFromArray:@[@"create_note",@"switch_account"]];
    CHECK(nineteenPanelIdentifiers.count==19 && Valid(nineteenPanelIdentifiers,panelActions));
    NSArray *twentyOnePanelIdentifiers=[nineteenPanelIdentifiers arrayByAddingObjectsFromArray:@[@"dark_mode",@"global_search"]];
    CHECK(twentyOnePanelIdentifiers.count==21 && Valid(twentyOnePanelIdentifiers,panelActions));
    CHECK(Valid([twentyOnePanelIdentifiers arrayByAddingObject:@"message_statistics"],panelActions));
    CHECK(Valid(@[@"message_statistics",@"scan"],panelActions));
    CHECK(!Valid(@[@"message_statistics",@"message_statistics"],panelActions) && !Valid(@[@"message_statistics.extra"],panelActions));
    CHECK(Valid(@[@"dark_mode"],panelActions) && Valid(@[@"global_search"],panelActions));
    CHECK(Valid(@[@"global_search",@"dark_mode"],panelActions));
    CHECK(!Valid(@[@"dark_mode",@"dark_mode"],panelActions) && !Valid(@[@"global_search",@"global_search"],panelActions));
    CHECK(!Valid(@[@"dark_mode.extra"],panelActions) && !Valid(@[@"global_search.extra"],panelActions));
    CHECK(!Valid(@[@"dark_mode",NSNull.null],panelActions) && !Valid(@[@"global_search",@1],panelActions));
    CHECK(Valid(@[@"create_note"],panelActions) && Valid(@[@"switch_account"],panelActions));
    CHECK(Valid(@[@"create_note",@"switch_account"],panelActions) && Valid(@[@"switch_account",@"create_note"],panelActions));
    CHECK(!Valid(@[@"create_note",@"create_note"],panelActions) && !Valid(@[@"switch_account",@"switch_account"],panelActions));
    CHECK(!Valid(@[@"create_note.extra"],panelActions) && !Valid(@[@"switch_account.extra"],panelActions));
    CHECK(!Valid(@[@"create_note",NSNull.null],panelActions) && !Valid(@[@"switch_account",@19],panelActions));
    CHECK(!Valid(@[@"chat_background",@"chat_background"],panelActions));
    CHECK(Valid(newPanelIdentifiers,panelActions) && Valid(@[@"file_transfer",@"scan",@"payment_code",@"channels"],panelActions));
    CHECK(Valid(@[],panelActions) && Valid(@[@"panel_settings",@"scan",@"favorites"],panelActions));
    CHECK(!Valid(@[@"scan",@"scan"],panelActions) && !Valid(@[@"unknown"],panelActions) && !Valid(@[@""],panelActions));
    CHECK(!Valid(@[@"channels",@"channels"],panelActions) && !Valid(@[@"payment_code",@"payment_code"],panelActions) && !Valid(@[@"file_transfer",@"file_transfer"],panelActions));
    CHECK(!Valid(@[@1],panelActions) && !Valid(@[NSNull.null],panelActions) && !Valid(@"scan",panelActions) && !Valid(@{},panelActions));
    CHECK(!Valid([panelIdentifiers arrayByAddingObject:@"scan"],panelActions));
    for (NSString *suffix in @[@"unknown",@"account",@"avatar",@"selected_actions.extra",@"text_color_hex.extra",@"icon_color_hex.extra"])
        CHECK(Entry([@"com.wechat.enhance.quick_panel." stringByAppendingString:suffix])==nil);
    CHECK(!Valid(@YES,@{@"domain":@"standard",@"key":@"com.wechat.enhance.quick_panel.unknown",@"module":@"quick_panel",@"type":@"bool",@"scope":@"global"}));
    for (NSString *base in @[@"sender_light",@"receiver_light",@"sender_dark",@"receiver_dark"]) {
        for (NSString *component in @[@"red",@"green",@"blue",@"alpha"]) CHECK(Entry([NSString stringWithFormat:@"com.wechat.enhance.bubble_style.%@_color.%@",base,component])!=nil);
        for (NSString *component in @[@"red",@"green",@"blue"]) CHECK(Entry([NSString stringWithFormat:@"com.wechat.enhance.bubble_style.%@_text_color.%@",base,component])!=nil);
    }
    CHECK(Entry(@"com.wechat.enhance.bubble_style.sender_light_color.purple")==nil);
    CHECK(Entry(@"com.wechat.enhance.bubble_style.sender_light_text_color.alpha")==nil);
    CHECK(Valid(@[@1,@7,@12],Entry(@"com.wechat.tweak.chat.attachment.private.hidden.buttons")));
    CHECK(!Valid(@[@"1"],Entry(@"com.wechat.tweak.chat.attachment.private.hidden.buttons")));
    CHECK(!Valid(@[@1.5],Entry(@"com.wechat.tweak.chat.attachment.private.sort.order")));
    CHECK(Valid(@{@"服务":@"My service"},Entry(@"com.wechat.tweak.custom_menu_names")));
    CHECK(!Valid(@{@"服务":@[@"wrong"]},Entry(@"com.wechat.tweak.custom_menu_names")));
    CHECK(Valid(@{@"wxid_a":@{@"enabled":@YES,@"separatorImagePath":@"/tmp/image.png",@"separatorSize":@18,@"verticalOffset":@(-2)}},Entry(@"com.wechat.tweak.navigation.contact.overrides")));
    CHECK(!Valid(@{@"wxid_a":@{@"enabled":@YES,@"separatorImagePath":@1}},Entry(@"com.wechat.tweak.navigation.contact.overrides")));
    CHECK(!Valid(@{@"wxid_a":@{@"enabled":@YES,@"unexpected":@YES}},Entry(@"com.wechat.tweak.navigation.contact.overrides")));
    CHECK(!Valid(@{@"wxid_a":@[]},Entry(@"com.wechat.tweak.navigation.contact.overrides")));
    CHECK(Valid([@"opaque UIColor archive" dataUsingEncoding:NSUTF8StringEncoding],Entry(@"com.wechat.enhance.inputText.color")));
    CHECK(!Valid(NSData.data,Entry(@"com.wechat.enhance.inputText.color")));
    CHECK(!Valid(@"not data",Entry(@"com.wechat.enhance.inputText.color")));
    NSDictionary *inputGlass=Entry(@"com.wechat.enhance.inputText.liquidGlass.enabled");
    CHECK([inputGlass[@"module"] isEqual:@"input"] && [inputGlass[@"scope"] isEqual:@"global"] &&
          [inputGlass[@"type"] isEqual:@"bool"] && [inputGlass[@"domain"] isEqual:@"standard"]);
    CHECK(Valid(@YES,inputGlass) && Valid(@NO,inputGlass) && !Valid(@2,inputGlass));
    NSDictionary *inputBackground=Entry(@"com.wechat.enhance.inputText.backgroundColor");
    CHECK([inputBackground[@"module"] isEqual:@"input"] && [inputBackground[@"scope"] isEqual:@"global"] &&
          [inputBackground[@"type"] isEqual:@"data"] && [inputBackground[@"domain"] isEqual:@"standard"]);
    CHECK(Valid([@"opaque UIColor archive" dataUsingEncoding:NSUTF8StringEncoding],inputBackground));
    CHECK(!Valid(NSData.data,inputBackground) && !Valid(@"not data",inputBackground));
    NSDictionary *inputWidth=Entry(@"com.wechat.enhance.inputText.dimensions.widthPercent");
    NSDictionary *inputHeight=Entry(@"com.wechat.enhance.inputText.dimensions.baseHeight");
    CHECK(inputWidth!=nil && inputHeight!=nil);
    for (NSDictionary *entry in @[inputWidth,inputHeight]) {
        CHECK([entry[@"module"] isEqual:@"input"] && [entry[@"scope"] isEqual:@"global"] &&
              [entry[@"type"] isEqual:@"number"] && [entry[@"domain"] isEqual:@"standard"]);
        for (id invalid in @[@YES,@0,@"50",@(NAN),@(INFINITY)]) CHECK(!Valid(invalid,entry));
    }
    CHECK(Valid(@50,inputWidth) && Valid(@75.5,inputWidth) && Valid(@100,inputWidth));
    CHECK(!Valid(@49.9,inputWidth) && !Valid(@100.1,inputWidth));
    CHECK(Valid(@30,inputHeight) && Valid(@48.5,inputHeight) && Valid(@64,inputHeight));
    CHECK(!Valid(@29.9,inputHeight) && !Valid(@64.1,inputHeight));
    for (NSString *suffix in @[@"modeSize", @"microphoneSize", @"emojiSize", @"attachmentSize"]) {
        NSDictionary *entry=Entry([@"com.wechat.enhance.inputText.icons." stringByAppendingString:suffix]);
        CHECK([entry[@"module"] isEqual:@"input"] && [entry[@"scope"] isEqual:@"global"] &&
              [entry[@"type"] isEqual:@"number"] && [entry[@"domain"] isEqual:@"standard"]);
        CHECK(Valid(@16,entry) && Valid(@22.5,entry) && Valid(@36,entry));
        for (id invalid in @[@YES,@0,@15.9,@36.1,@"22",@(NAN),@(INFINITY)]) CHECK(!Valid(invalid,entry));
    }
    NSDictionary *voicePlaceholder=Entry(@"com.wechat.enhance.inputText.voicePlaceholder");
    CHECK([voicePlaceholder[@"module"] isEqual:@"input"] && [voicePlaceholder[@"scope"] isEqual:@"global"] &&
          [voicePlaceholder[@"type"] isEqual:@"string"] && [voicePlaceholder[@"domain"] isEqual:@"standard"]);
    CHECK(Valid(@"按住录音",voicePlaceholder) && Valid(@"",voicePlaceholder) && !Valid(@42,voicePlaceholder));
    NSDictionary *inputGestureEnabled=Entry(@"com.wechat.enhance.inputText.gesture.enabled");
    CHECK([inputGestureEnabled[@"module"] isEqual:@"input"] && [inputGestureEnabled[@"scope"] isEqual:@"global"] &&
          [inputGestureEnabled[@"type"] isEqual:@"bool"] && [inputGestureEnabled[@"domain"] isEqual:@"standard"]);
    CHECK(Valid(@YES,inputGestureEnabled) && Valid(@NO,inputGestureEnabled));
    CHECK(!Valid(@2,inputGestureEnabled) && !Valid(@"YES",inputGestureEnabled) && !Valid(@0.5,inputGestureEnabled));
    CHECK([CSBackupRegistry entryForDomain:@"legacy" key:inputGestureEnabled[@"key"]]==nil);
    for (NSString *key in @[@"com.wechat.enhance.inputText.gesture.leftAction", @"com.wechat.enhance.inputText.gesture.rightAction"]) {
        NSDictionary *entry=Entry(key);
        CHECK([entry[@"module"] isEqual:@"input"] && [entry[@"scope"] isEqual:@"global"] &&
              [entry[@"type"] isEqual:@"number"] && [entry[@"domain"] isEqual:@"standard"] && entry[@"resource"]==nil);
        for (NSInteger action=0;action<=5;action++) CHECK(Valid(@(action),entry));
        for (id invalid in @[@(-1),@6,@1.5,@"2",@(NAN),@(INFINITY),NSNull.null,@[],@{}]) CHECK(!Valid(invalid,entry));
        CHECK([CSBackupRegistry entryForDomain:@"legacy" key:key]==nil);
    }
    CHECK(Entry(@"com.wechat.enhance.inputText.gesture.unknown")==nil);
    CHECK(!Valid(@5,Entry(@"WCTimeLineMessageTailText")));
    NSDictionary *profile=@{@"version":@1,@"customTabs":@[@{@"id":@"custom_1",@"name":@"Work",@"members":@[@"wxid_a"],@"created":[NSDate date],@"updated":[NSDate date]}],@"presetNames":@{@"preset_0":@"All"},@"tabOrder":@[@"preset_0",@"custom_1"],@"hiddenPresetTabs":@[],@"selectedTabID":@"preset_0",@"filterDuplicates":@YES,@"legacyImported":@NO};
    NSDictionary *profilesEntry=Entry(@"com.wechat.enhance.chat_group.account_profiles");
    CHECK(Valid(@{@"wxid_a":profile},profilesEntry));
    NSMutableDictionary *bad=[profile mutableCopy]; bad[@"customTabs"]=@[@{@"id":@"custom_1",@"name":@"Work",@"members":@[@12]}];
    CHECK(!Valid(@{@"wxid_a":bad},profilesEntry));
    bad=[profile mutableCopy]; bad[@"version"]=@2; CHECK(!Valid(@{@"wxid_a":bad},profilesEntry));
    bad=[profile mutableCopy]; bad[@"customTabs"]=@[@{@"id":@"custom_1",@"name":@"Work",@"members":@[],@"created":@"today"}]; CHECK(!Valid(@{@"wxid_a":bad},profilesEntry));
    CHECK(!Valid(@{@"wxid_a":@"bad"},profilesEntry));
    bad=[profile mutableCopy]; bad[@"hiddenPresetTabs"]=@[@"custom_1"]; CHECK(!Valid(@{@"wxid_a":bad},profilesEntry));
    bad=[profile mutableCopy]; bad[@"tabOrder"]=@[@"preset_0",@"preset_0"]; CHECK(!Valid(@{@"wxid_a":bad},profilesEntry));
    bad=[profile mutableCopy]; bad[@"presetNames"]=@{@"custom_1":@"Wrong"}; CHECK(!Valid(@{@"wxid_a":bad},profilesEntry));
    bad=[profile mutableCopy]; bad[@"filterDuplicates"]=@"yes"; CHECK(!Valid(@{@"wxid_a":bad},profilesEntry));
    bad=[profile mutableCopy]; bad[@"unknown"]=@"field"; CHECK(!Valid(@{@"wxid_a":bad},profilesEntry));
    CHECK(Valid(@{@"version":@1,@"tabID":@"preset_0"},Entry([prefix stringByAppendingString:@"wxid_a"])));
    CHECK(!Valid(@{@"version":@1,@"tabID":@12},Entry([prefix stringByAppendingString:@"wxid_a"])));
    CHECK(!Valid(@{@"version":@2,@"tabID":@"preset_0"},Entry([prefix stringByAppendingString:@"wxid_a"])));
    NSMutableDictionary *spoof=[Entry(@"GameCheat_Enabled") mutableCopy]; spoof[@"type"]=@"string"; CHECK(!Valid(@"YES",spoof));
    CHECK(!Valid(@YES,(NSDictionary *)(id)@[@"malformed metadata"]));
    CHECK(!Valid(@{ @"domain":@"standard",@"key":@"AppleLanguages",@"type":@"array" },@{}));
    NSMutableSet *identities=[NSMutableSet new];
    for (NSDictionary *entry in [CSBackupRegistry entries]) {
        NSString *identity=[NSString stringWithFormat:@"%@/%@",entry[@"domain"],entry[@"key"]]; CHECK(![identities containsObject:identity]); [identities addObject:identity];
        CHECK([CSBackupRegistry moduleTitles][entry[@"module"]]!=nil);
        CHECK(([@[@"bool",@"number",@"string",@"data",@"array",@"dictionary"] containsObject:entry[@"type"]]));
        CHECK(([@[@"standard",@"legacy",@"layout"] containsObject:entry[@"domain"]]));
    }
    // Exercise the allowlist against a disposable preference domain, never live defaults.
    NSString *suite=[@"CSBackupRegistryTests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
    [defaults setBool:YES forKey:@"GameCheat_Enabled"]; CHECK(Valid([defaults objectForKey:@"GameCheat_Enabled"],Entry(@"GameCheat_Enabled")));
    for(NSString *identifier in [guardIdentifiers arrayByAddingObjectsFromArray:retiredGuardIdentifiers])
        [defaults setBool:YES forKey:[@"com.wechat.enhance.client_guard." stringByAppendingString:identifier]];
    NSDictionary *storedGuardValues=[defaults persistentDomainForName:suite];
    NSMutableDictionary *backupGuardValues=[NSMutableDictionary dictionary];
    // Capture reads exact registry entries; old on-disk values are not an
    // additional source of allowed fields and are never deleted as cleanup.
    for(NSDictionary *entry in CSBackupRegistry.entries)if([entry[@"module"] isEqual:@"client_guard"]){
        id value=storedGuardValues[entry[@"key"]];
        CHECK(value!=nil && Valid(value,entry));
        backupGuardValues[entry[@"key"]]=value;
    }
    CHECK(backupGuardValues.count==27);
    for(NSString *identifier in retiredGuardIdentifiers){
        NSString *key=[@"com.wechat.enhance.client_guard." stringByAppendingString:identifier];
        CHECK(backupGuardValues[key]==nil);
        // The restore admission lookup is also exact; no retired record can be
        // resolved to a current ability. Codec-level handling is tested apart.
        CHECK(Entry(key)==nil);
        CHECK([[defaults objectForKey:key] isEqual:@YES]);
    }
    CHECK([[defaults persistentDomainForName:suite] isEqual:storedGuardValues]);
    [defaults removePersistentDomainForName:suite];
    NSLog(@"Backup registry passed %lu assertions",(unsigned long)assertions);
} return 0; }
