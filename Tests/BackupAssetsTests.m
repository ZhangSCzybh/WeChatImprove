#import <Foundation/Foundation.h>
#import "CSBackupAssets.h"
#import "CSImageReference.h"
#import "CSBackupCodec.h"
#import "CSBackupRegistry.h"
#import "CSQuickPanelBackgroundImageStore.h"
#import "CSCalendarImageStore.h"
#import "CSCalendarImagePreferences.h"
#import "CSCalendarProfile.h"
static NSURL *quickPanelResourceRoot;
@interface CSQuickPanelBackupTestImageStore : CSQuickPanelBackgroundImageStore
@end
@implementation CSQuickPanelBackupTestImageStore
+ (NSURL *)resourceDirectoryURL { return quickPanelResourceRoot; }
@end
@interface CSCalendarBackupTestImageStore : CSCalendarImageStore
@end
@implementation CSCalendarBackupTestImageStore
+ (NSURL *)resourceDirectoryURL { return quickPanelResourceRoot; }
@end
static NSUInteger checks;
static void Check(BOOL b,NSString *m){checks++;if(!b){fprintf(stderr,"FAIL: %s\n",m.UTF8String);exit(1);}}
static void TestCalendarProfiles(NSURL *root, NSURL *target, NSString *image, NSData *bytes) {
    NSString *owner=@"wxid_cover_fixture", *key=CSCalendarProfileKey(owner), *group=@"work";
    NSDictionary *entry=[CSBackupRegistry entryForDomain:@"standard" key:key];
    NSDictionary *config=@{@"account":owner,@"conversation":@"fixture@chatroom",@"caption":@"第一次露营",
                           @"start":@"2024-02-29",@"days":@YES,@"memory":@YES,@"previewText":@NO};
    NSDictionary *profiles=@{
        CSCalendarDefaultTab:@{CSTimeMachineEnabledKey:@YES,CSTimeMachineConfigKey:config,CSCalendarPhotoKey:image},
        group:@{CSCalendarFollowKey:@NO,CSCalendarImageEnabledKey:@YES,CSCalendarImagePathKey:image,
                 CSWeatherEnabledKey:@YES,CSWeatherSourceKey:@2,CSWeatherCountKey:@2,CSWeatherDetailCountKey:@30},
        @"friends":@{CSTimeMachineConfigKey:config,CSCalendarPhotoKey:image,CSTimeMachineEnabledKey:@YES,
            CSCalendarAlbumKey:@{@"other":@{@"caption":@"海边",CSCalendarPhotoKey:image}}}
    };
    Check([entry[@"scope"] isEqual:@"account"] && [entry[@"resource"] isEqual:@"covers"] &&
          [CSBackupRegistry validateValue:profiles entry:entry error:NULL],@"owner-scoped combined agenda and time machine");
    for (id source in @[@3,@(-1),@YES,@1.5,@"2"]) {
        Check(![CSBackupRegistry validateValue:@{group:@{CSWeatherSourceKey:source}} entry:entry error:NULL],
              @"invalid nested agenda source rejected");
    }
    Check(![CSBackupRegistry validateValue:@{group:@{CSWeatherDetailCountKey:@7}} entry:entry error:NULL],
          @"custom groups reject unsupported agenda detail counts");
    for (NSDictionary *change in @[@{@"account":@"another_account"},@{@"start":@"2026-02-29"},
                                    @{@"memory":@1},@{@"messageBody":@"not persisted"}]) {
        NSMutableDictionary *invalid=config.mutableCopy;
        [invalid addEntriesFromDictionary:change];
        Check(![CSBackupRegistry validateValue:@{group:@{CSTimeMachineConfigKey:invalid}} entry:entry error:NULL],
              @"foreign or malformed time machine configuration rejected");
    }
    Check(![CSBackupRegistry validateValue:@{group:@{CSCalendarAlbumKey:@{@"other":@{@"messageBody":@"private"}}}}
        entry:entry error:NULL],@"unrecognized content cannot enter saved conversation photos");
    Check(![CSBackupRegistry validateValue:@{group:@{CSWeatherEnabledKey:@YES,CSTimeMachineEnabledKey:@YES}}
        entry:entry error:NULL],@"reject simultaneous weather and time machine");
    Check(![CSBackupRegistry validateValue:@{group:@{CSCalendarEnabledKey:@YES,CSWeatherEnabledKey:@YES}}
        entry:entry error:NULL],@"reject simultaneous calendar and weather");
    NSDictionary *field=@{@"domain":@"standard",@"key":key,@"present":@YES,@"value":profiles};
    NSMutableDictionary *assets=[NSMutableDictionary dictionary];
    NSArray *captured=[CSBackupAssets captureFields:@[field] root:root assets:assets error:NULL];
    NSDictionary *exported=captured.firstObject[@"value"];
    Check(assets.count==1 && [exported[group][CSCalendarImagePathKey] hasPrefix:@"csbackup:"] &&
          [exported[CSCalendarDefaultTab][CSCalendarPhotoKey] hasPrefix:@"csbackup:"] &&
          [exported[@"friends"][CSCalendarPhotoKey] hasPrefix:@"csbackup:"],@"all profile images captured and deduplicated");
    Check([profiles[group][CSCalendarImagePathKey] isEqual:image] && [profiles[@"friends"][CSCalendarPhotoKey] isEqual:image],
          @"capturing nested assets leaves live profile paths untouched");
    NSDictionary *source=@{@"account":owner,@"installationID":@"unit-test",@"pluginVersion":@"3.1-6-beta01"};
    NSMutableDictionary *snapshot=[@{@"magic":@"WeChatImproveBackup",@"formatVersion":@2,@"id":NSUUID.UUID.UUIDString,
        @"name":@"Profile fixture",@"createdAt":NSDate.date,@"kind":@"manual",@"source":source,
        @"fields":captured,@"warnings":@[],@"assets":assets} mutableCopy];
    NSData *data=[CSBackupCodec encode:snapshot error:NULL];
    NSDictionary *decoded=data ? [CSBackupCodec decode:data error:NULL] : nil;
    Check([decoded[@"fields"] isEqual:captured],@"profile export survives codec round-trip");
    NSMutableDictionary *other=source.mutableCopy;
    other[@"account"]=@"wxid_other";
    snapshot[@"source"]=other;
    Check(![CSBackupCodec encode:snapshot error:NULL],@"foreign backup owner cannot include another account's photos");
    snapshot[@"source"]=source;
    for (NSString *imageKey in @[CSCalendarImagePathKey,CSCalendarPhotoKey]) {
        NSMutableDictionary *raw=field.mutableCopy;
        raw[@"value"]=@{group:@{imageKey:image}};
        snapshot[@"fields"]=@[raw];
        Check(![CSBackupCodec encode:snapshot error:NULL],@"absolute photo or banner path blocked in sealed backup");
        Check(![CSBackupAssets materializeFields:@[raw] assets:assets root:target writes:[NSMutableDictionary dictionary] error:NULL],
              @"absolute path cannot bypass image materialization");
    }
    NSMutableDictionary *writes=[NSMutableDictionary dictionary];
    NSArray *restored=[CSBackupAssets materializeFields:decoded[@"fields"] assets:decoded[@"assets"]
        root:target writes:writes error:NULL];
    NSDictionary *result=restored.firstObject[@"value"];
    Check(writes.count==4 && [result[group][CSWeatherSourceKey] isEqual:@2] &&
          [result[group][CSWeatherCountKey] isEqual:@2] && [result[group][CSWeatherDetailCountKey] isEqual:@30] &&
          [result[@"friends"][CSTimeMachineConfigKey] isEqual:config],@"each profile gets an independent restored image and settings");
    quickPanelResourceRoot=target;
    for (NSString *name in writes)
        Check([writes[name][@"data"] writeToURL:[target URLByAppendingPathComponent:name] atomically:YES],@"write profile fixture");
    for (NSString *path in @[result[group][CSCalendarImagePathKey], result[@"friends"][CSCalendarPhotoKey],
                              result[CSCalendarDefaultTab][CSCalendarPhotoKey], result[@"friends"][CSCalendarAlbumKey][@"other"][CSCalendarPhotoKey]]) {
        Check([[CSCalendarBackupTestImageStore imageDataAtPath:path] isEqual:bytes],@"calendar image store reads restored profile photos");
        Check([CSCalendarBackupTestImageStore removeImageAtPath:path error:NULL],@"one restored photo can be cleared in isolation");
    }
    quickPanelResourceRoot=root;
}
int main(void){@autoreleasepool{
    NSURL *root=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
    [NSFileManager.defaultManager createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:NULL];
    NSData *png=[[NSData alloc] initWithBase64EncodedString:@"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aWZcAAAAASUVORK5CYII=" options:0];
    [png writeToURL:[root URLByAppendingPathComponent:@"separator_image.png"] atomically:YES];
    [png writeToURL:[root URLByAppendingPathComponent:@"touch_trail.png"] atomically:YES];
    NSArray *fields=@[@{@"domain":@"standard",@"key":@"com.wechat.tweak.touch.trail.custom.image.path",@"present":@YES,@"value":[root URLByAppendingPathComponent:@"touch_trail.png"].path}];
    NSMutableDictionary *assets=[NSMutableDictionary dictionary];NSError *error=nil;
    NSArray *captured=[CSBackupAssets captureFields:fields root:root assets:assets error:&error];
    Check(captured!=nil&&assets.count==1,@"referenced image bytes captured");
    Check([captured[0][@"value"] hasPrefix:@"csbackup:"],@"snapshot removes sandbox absolute path");
    NSURL *newRoot=[root URLByAppendingPathComponent:@"new-container"];
    NSMutableDictionary *writes=[NSMutableDictionary dictionary];
    NSArray *ready=[CSBackupAssets materializeFields:captured assets:assets root:newRoot writes:writes error:&error];
    Check([ready[0][@"value"] isEqual:@"touch_trail.png"] && writes[ready[0][@"value"]] && writes.count==1,@"restore generates destination in current container");
    Check([[writes.allValues.firstObject objectForKey:@"data"] isEqual:png],@"restore retains original image bytes");
    Check(![CSBackupAssets materializeFields:captured assets:@{} root:newRoot writes:writes error:&error],@"missing referenced image blocks restoration");
    NSMutableDictionary *bad=[fields[0] mutableCopy];bad[@"value"]=@"/etc/hosts";
    Check(![CSBackupAssets captureFields:@[bad] root:root assets:assets error:&error],@"resource path outside plugin directory rejected");
    [NSFileManager.defaultManager createSymbolicLinkAtPath:[root URLByAppendingPathComponent:@"link.png"].path withDestinationPath:[root URLByAppendingPathComponent:@"separator_image.png"].path error:NULL];
    bad[@"value"]=[root URLByAppendingPathComponent:@"link.png"].path;
    Check(![CSBackupAssets captureFields:@[bad] root:root assets:assets error:&error],@"symlink cannot enter snapshot");
    Check(![CSBackupAssets validImage:[@"not an image" dataUsingEncoding:NSUTF8StringEncoding]],@"bad media rejected");
    NSArray *icons=@[@{@"domain":@"standard",@"key":@"com.wechat.enhance.tabbar_style.icon.chat",@"present":@YES,@"value":captured[0][@"value"]},@{@"domain":@"standard",@"key":@"com.wechat.enhance.tabbar_style.icon.selected.chat",@"present":@YES,@"value":captured[0][@"value"]}];
    writes=[NSMutableDictionary dictionary];NSArray *iconPaths=[CSBackupAssets materializeFields:icons assets:assets root:newRoot writes:writes error:&error];
    Check(iconPaths.count==2&&![iconPaths[0][@"value"] isEqual:iconPaths[1][@"value"]]&&writes.count==2,@"identical images have separate owned files so clearing one icon preserves others");
    NSMutableArray *unsetIcons=[NSMutableArray array];
    for(NSDictionary *entry in CSBackupRegistry.entries)if([entry[@"module"] isEqual:@"tabbar"]&&[entry[@"resource"] isEqual:@"file"])
        [unsetIcons addObject:@{@"domain":entry[@"domain"],@"key":entry[@"key"],@"present":@NO}];
    NSMutableDictionary *iconAssets=[NSMutableDictionary dictionary];error=nil;
    NSArray *unsetCaptured=[CSBackupAssets captureFields:unsetIcons root:root assets:iconAssets error:&error];
    Check(unsetCaptured.count==8&&iconAssets.count==0&&error==nil,@"all eight unset tab icons back up without requiring image files");
    NSMutableDictionary *staleIcon=[unsetIcons[0] mutableCopy];staleIcon[@"present"]=@YES;
    staleIcon[@"value"]=[root URLByAppendingPathComponent:@"removed-tabbar.png"].path;
    NSArray *staleCaptured=[CSBackupAssets captureFields:@[staleIcon] root:root assets:iconAssets error:&error];
    Check(staleCaptured.count==1&&![staleCaptured[0][@"present"] boolValue]&&!staleCaptured[0][@"value"],@"stale tab icon path exports the native fallback as unset");
    Check([staleIcon[@"present"] boolValue]&&[staleIcon[@"value"] hasSuffix:@"removed-tabbar.png"],@"capture does not rewrite live preferences");
    writes=[NSMutableDictionary dictionary];
    NSArray *staleReady=[CSBackupAssets materializeFields:staleCaptured assets:iconAssets root:newRoot writes:writes error:&error];
    Check(staleReady.count==1&&![staleReady[0][@"present"] boolValue]&&writes.count==0,@"restore clears stale icon preference without fabricating a file");
    staleIcon[@"value"]=@"";
    Check(![[CSBackupAssets captureFields:@[staleIcon] root:root assets:iconAssets error:&error][0][@"present"] boolValue],@"empty tab icon path is unset");
    NSURL *corruptIcon=[root URLByAppendingPathComponent:@"corrupt-tabbar.png"];
    [[@"broken image" dataUsingEncoding:NSUTF8StringEncoding] writeToURL:corruptIcon atomically:YES];
    staleIcon[@"value"]=corruptIcon.path;
    Check(![CSBackupAssets captureFields:@[staleIcon] root:root assets:iconAssets error:&error],@"existing corrupt tab icon still blocks incomplete backup");
    staleIcon[@"value"]=[root URLByAppendingPathComponent:@"link.png"].path;
    Check(![CSBackupAssets captureFields:@[staleIcon] root:root assets:iconAssets error:&error],@"tab icon symlink is not treated as unset");
    staleIcon[@"value"]=[root URLByAppendingPathComponent:@"separator_image.png"].path;error=nil;
    Check(![CSBackupAssets captureFields:@[staleIcon] root:root assets:iconAssets error:NULL],@"tab icons cannot export a separator owned by another module");
    [png writeToURL:[root URLByAppendingPathComponent:@"tabbar_icon_chat.png"] atomically:YES];
    staleIcon[@"key"]=@"com.wechat.enhance.tabbar_style.icon.chat";
    staleIcon[@"value"]=[root URLByAppendingPathComponent:@"tabbar_icon_chat.png"].path;
    NSArray *realIcon=[CSBackupAssets captureFields:@[staleIcon] root:root assets:iconAssets error:&error];
    Check([realIcon[0][@"present"] boolValue]&&[realIcon[0][@"value"] hasPrefix:@"csbackup:"]&&iconAssets.count==1,@"valid configured tab icon remains fully backed up");
    bad[@"value"]=[root URLByAppendingPathComponent:@"missing-non-tabbar.png"].path;
    Check([CSBackupAssets captureFields:@[bad] root:root assets:assets error:&error]!=nil,@"existing fixed touch fallback is preserved");
    Check([NSFileManager.defaultManager moveItemAtURL:[root URLByAppendingPathComponent:@"touch_trail.png"]
        toURL:[root URLByAppendingPathComponent:@"unused.png"] error:&error],@"simulate missing fixed fallback");
    Check(![CSBackupAssets captureFields:@[bad] root:root assets:assets error:&error],@"missing non-tabbar resource retains its existing protection");
    quickPanelResourceRoot=root;error=nil;
    NSString *panelPath=[CSQuickPanelBackupTestImageStore storeImageData:png error:&error];
    NSDictionary *panelField=@{@"domain":@"standard",@"key":@"com.wechat.enhance.quick_panel.background_image_path",@"present":@YES,@"value":panelPath};
    NSMutableDictionary *panelAssets=[NSMutableDictionary dictionary];
    NSArray *panelCaptured=[CSBackupAssets captureFields:@[panelField] root:root assets:panelAssets error:&error];
    Check(panelCaptured.count==1&&panelAssets.count==1&&[panelCaptured[0][@"value"] hasPrefix:@"csbackup:"],@"quick panel backup carries image bytes instead of sandbox path");
    NSMutableDictionary *panelWrites=[NSMutableDictionary dictionary];
    NSArray *panelReady=[CSBackupAssets materializeFields:panelCaptured assets:panelAssets root:newRoot writes:panelWrites error:&error];
    quickPanelResourceRoot=newRoot;
    Check(panelReady.count==1&&panelWrites.count==1&&[CSQuickPanelBackupTestImageStore isManagedImagePath:panelReady[0][@"value"]],@"quick panel image store accepts backup's canonical owned filename in new container");
    quickPanelResourceRoot=root;
    NSString *bannerPath=[CSCalendarBackupTestImageStore storeImageData:png error:&error];
    NSData *bannerBytes=[CSCalendarBackupTestImageStore imageDataAtPath:bannerPath];
    Check(bannerBytes.length && ![CSQuickPanelBackupTestImageStore isManagedImagePath:bannerPath] &&
          ![CSCalendarBackupTestImageStore isManagedImagePath:panelPath],@"calendar and panel have distinct original image ownership");
    NSDictionary *bannerField=@{@"domain":@"standard",@"key":CSCalendarImagePathKey,@"present":@YES,@"value":bannerPath};
    NSArray *both=[CSBackupAssets captureFields:@[bannerField,panelField] root:root assets:panelAssets error:&error];
    Check(both.count==2 && panelAssets.count==1 && [both[0][@"value"] hasPrefix:@"csbackup:"],@"backup deduplicates identical banner and panel bytes");
    NSArray *restored=[CSBackupAssets materializeFields:both assets:panelAssets root:newRoot writes:panelWrites error:&error];
    Check(restored.count==2 && panelWrites.count==2,@"restore emits two independent image files");
    quickPanelResourceRoot=newRoot;
    [NSFileManager.defaultManager createDirectoryAtURL:newRoot withIntermediateDirectories:YES attributes:nil error:NULL];
    for (NSString *name in panelWrites)
        Check([panelWrites[name][@"data"] writeToURL:[newRoot URLByAppendingPathComponent:name] atomically:YES],@"write restored bytes in test container");
    NSString *newBanner=restored[0][@"value"],*newPanel=restored[1][@"value"];
    Check([[CSCalendarBackupTestImageStore imageDataAtPath:newBanner] isEqual:bannerBytes],@"calendar reads restored image under new container");
    Check(![CSCalendarBackupTestImageStore removeImageAtPath:newPanel error:NULL] &&
          ![CSQuickPanelBackupTestImageStore removeImageAtPath:newBanner error:NULL],@"restored ownership cannot cross module boundaries");
    Check([CSCalendarBackupTestImageStore removeImageAtPath:newBanner error:&error] &&
          [CSQuickPanelBackupTestImageStore imageDataAtPath:newPanel].length,@"deleting a restored banner preserves the panel image");
    quickPanelResourceRoot=root;
    TestCalendarProfiles(root,newRoot,bannerPath,bannerBytes);
    Check([CSCalendarBackupTestImageStore removeImageAtPath:bannerPath error:&error],@"clear original banner");
    NSArray *missingBanner=[CSBackupAssets captureFields:@[bannerField] root:root assets:panelAssets error:&error];
    Check(missingBanner.count==1 && ![missingBanner[0][@"present"] boolValue] && !missingBanner[0][@"value"],@"missing banner is unset in export");
    Check([CSQuickPanelBackupTestImageStore removeImageAtPath:panelPath error:&error],@"quick panel selected resource can be cleared independently");
    NSArray *missingPanel=[CSBackupAssets captureFields:@[panelField] root:root assets:panelAssets error:&error];
    Check(missingPanel.count==1&&![missingPanel[0][@"present"] boolValue]&&!missingPanel[0][@"value"],@"missing quick panel image exports its effective system fallback");
    Check([panelField[@"present"] boolValue]&&[panelField[@"value"] isEqual:panelPath],@"missing image backup does not rewrite current panel settings");
    NSMutableDictionary *corruptPanel=[panelField mutableCopy];corruptPanel[@"value"]=corruptIcon.path;
    Check(![CSBackupAssets captureFields:@[corruptPanel] root:root assets:panelAssets error:&error],@"corrupt existing panel image still blocks incomplete backup");
    NSURL *before=[root URLByAppendingPathComponent:@"A/Library/Preferences/WeChatImprove"];
    NSURL *after=[root URLByAppendingPathComponent:@"B/Library/Preferences/WeChatImprove"];
    quickPanelResourceRoot=before;
    NSString *oldBanner=[CSCalendarBackupTestImageStore storeImageData:png error:&error];
    NSString *oldPanel=[CSQuickPanelBackupTestImageStore storeImageData:png error:&error];
    NSString *key=CSCalendarProfileKey(@"alice"),*contactKey=@"com.wechat.tweak.navigation.contact.overrides";
    NSString *iconKey=@"com.wechat.enhance.tabbar_style.icon.selected.chat";
    NSString *oldIcon=[before URLByAppendingPathComponent:@"tabbar_icon_chat_selected.png"].path;
    NSString *oldSeparator=[before URLByAppendingPathComponent:@"separator_alice.png"].path;
    NSString *oldTrail=[before URLByAppendingPathComponent:@"touch_trail.png"].path;
    Check([png writeToFile:oldIcon atomically:YES] && [png writeToFile:oldSeparator atomically:YES] && [png writeToFile:oldTrail atomically:YES],@"custom images before relocation");
    Check([NSFileManager.defaultManager moveItemAtURL:[root URLByAppendingPathComponent:@"A"] toURL:[root URLByAppendingPathComponent:@"B"] error:NULL],@"move entire image container");
    NSDictionary *prefs=@{CSCalendarImagePathKey:oldBanner,panelField[@"key"]:oldPanel,iconKey:oldIcon,
        fields[0][@"key"]:oldTrail,contactKey:@{@"alice":@{@"enabled":@YES,@"separatorImagePath":oldSeparator}},
        key:@{@"work":@{CSCalendarImagePathKey:oldBanner,CSCalendarPhotoKey:oldBanner,CSCalendarAlbumKey:@{@"other":@{CSCalendarPhotoKey:oldBanner}}}}};
    NSDictionary *changes=[CSBackupAssets repairedImagePreferences:prefs root:after];
    Check(changes.count==prefs.count && [changes[CSCalendarImagePathKey] isEqual:oldBanner.lastPathComponent] &&
        [changes[panelField[@"key"]] isEqual:oldPanel.lastPathComponent] && [changes[iconKey] isEqual:oldIcon.lastPathComponent] &&
        [changes[contactKey][@"alice"][@"separatorImagePath"] isEqual:oldSeparator.lastPathComponent] &&
        [changes[key][@"work"][CSCalendarAlbumKey][@"other"][CSCalendarPhotoKey] isEqual:oldBanner.lastPathComponent] &&
        [changes[key][@"work"][CSCalendarPhotoKey] isEqual:oldBanner.lastPathComponent] &&
        [changes[key][@"work"][CSCalendarImagePathKey] isEqual:oldBanner.lastPathComponent],@"only verified current images migrate including nested references");
    Check(![CSBackupAssets repairedImagePreferences:changes root:after].count,@"migration is idempotent");
    for(NSDictionary *state in @[prefs,changes]) {
        NSMutableArray *raw=[NSMutableArray array];
        for(NSString *k in state) [raw addObject:@{@"domain":@"standard",@"key":k,@"present":@YES,@"value":state[k]}];
        NSMutableDictionary *bytes=[NSMutableDictionary dictionary];
        NSArray *saved=[CSBackupAssets captureFields:raw root:after assets:bytes error:&error];
        NSMutableDictionary *pending=[NSMutableDictionary dictionary];
        NSArray *rest=[CSBackupAssets materializeFields:saved assets:bytes root:newRoot writes:pending error:&error];
        Check(rest.count==prefs.count && pending.count==8,@"relocated and migrated preferences produce the same portable images");
    }
    quickPanelResourceRoot=after;
    Check([CSCalendarBackupTestImageStore removeImageAtPath:oldBanner error:&error],@"remove relocated banner");
    NSDictionary *missingPrefs=@{CSCalendarImagePathKey:oldBanner,key:prefs[key]};
    Check(![CSBackupAssets repairedImagePreferences:missingPrefs root:after].count,@"missing images retain their original references");
    NSMutableArray *warnings=[NSMutableArray array];
    NSArray *lost=[CSBackupAssets captureFields:@[@{@"domain":@"standard",@"key":key,@"present":@YES,@"value":prefs[key]}]
        root:after assets:[NSMutableDictionary dictionary] missing:nil warnings:warnings error:&error];
    Check(warnings.count && lost.count && !lost[0][@"value"][@"work"][CSCalendarPhotoKey] && prefs[key][@"work"][CSCalendarPhotoKey],@"missing nested files warn without altering preferences");
    quickPanelResourceRoot=nil;
    NSArray *fallback=@[@{@"domain":@"standard",@"key":@"com.wechat.tweak.navigation.separator.image",@"present":@NO}];
    NSArray *fallbackCaptured=[CSBackupAssets captureFields:fallback root:root assets:assets error:&error];
    Check(![fallbackCaptured[0][@"present"] boolValue]&&fallbackCaptured[0][@"fallbackAsset"]!=nil,@"fixed fallback survives explicitly absent path key");
    writes=[NSMutableDictionary dictionary];NSArray *fallbackReady=[CSBackupAssets materializeFields:fallbackCaptured assets:assets root:newRoot writes:writes error:&error];
    Check(![fallbackReady[0][@"present"] boolValue]&&[writes[@"separator_image.png"][@"data"] isEqual:png],@"fallback restoration preserves preference absence and bytes");
    writes=[NSMutableDictionary dictionary];[CSBackupAssets materializeFields:fallback assets:@{} root:newRoot writes:writes error:&error];
    Check(![writes[@"separator_image.png"][@"present"] boolValue],@"explicit absent fallback removes stale fixed file");
    NSMutableDictionary *contactEntry=nil;for(NSDictionary *entry in [CSBackupRegistry entries])if([entry[@"resource"] isEqual:@"contacts"])contactEntry=[entry mutableCopy];
    NSDictionary *contactField=@{@"domain":contactEntry[@"domain"],@"key":contactEntry[@"key"],@"present":@YES,@"value":@{@"alice":@{@"enabled":@YES,@"separatorImagePath":[root URLByAppendingPathComponent:@"separator_image.png"].path}}};
    NSArray *contactCaptured=[CSBackupAssets captureFields:@[contactField] root:root assets:assets error:&error];writes=[NSMutableDictionary dictionary];NSArray *contactReady=[CSBackupAssets materializeFields:contactCaptured assets:assets root:newRoot writes:writes error:&error];
    Check([contactReady[0][@"value"][@"alice"][@"separatorImagePath"] isEqual:CSImageOwnedName(contactEntry[@"key"],@"alice")] && writes[CSImageOwnedName(contactEntry[@"key"],@"alice")],@"nested contact image rebased to current container");
    Check(![CSBackupAssets validImage:[png subdataWithRange:NSMakeRange(0,40)]],@"truncated image cannot pass on metadata alone");
    NSURL *alias=[NSURL fileURLWithPath:[root.path stringByAppendingString:@"-alias"]];
    [NSFileManager.defaultManager createSymbolicLinkAtURL:alias withDestinationURL:root error:NULL];
    NSURL *ownedRoot=[root URLByAppendingPathComponent:@"owned"],*aliasedRoot=[alias URLByAppendingPathComponent:@"owned"];
    [NSFileManager.defaultManager createDirectoryAtURL:ownedRoot withIntermediateDirectories:YES attributes:nil error:NULL];
    [png writeToURL:[ownedRoot URLByAppendingPathComponent:@"icon.png"] atomically:YES];
    bad[@"value"]=[aliasedRoot URLByAppendingPathComponent:@"icon.png"].path;
    Check([CSBackupAssets captureFields:@[bad] root:aliasedRoot assets:assets error:&error]!=nil,@"trusted system parent alias does not reject an ordinary owned image");
    bad[@"value"]=[ownedRoot URLByAppendingPathComponent:@"icon.png"].path;
    Check([CSBackupAssets captureFields:@[bad] root:aliasedRoot assets:assets error:&error]!=nil,@"canonical path and aliased root refer to the same owned file");
    [NSFileManager.defaultManager createSymbolicLinkAtURL:[ownedRoot URLByAppendingPathComponent:@"linked"] withDestinationURL:root error:NULL];
    bad[@"value"]=[aliasedRoot URLByAppendingPathComponent:@"linked/separator_image.png"].path;
    Check(![CSBackupAssets captureFields:@[bad] root:aliasedRoot assets:assets error:&error],@"symlink within owned directory is still rejected");
    [NSFileManager.defaultManager removeItemAtURL:alias error:NULL];
    [NSFileManager.defaultManager removeItemAtURL:root error:NULL];
    printf("Backup assets: %lu checks passed\n",(unsigned long)checks);
}return 0;}
