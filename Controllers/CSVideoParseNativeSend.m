#import "CSVideoParseNativeSend.h"
#import "CSBackupBootstrap.h"
#import "CSChatNativeBridge.h"
#import "CSMessageNativeActionAdapter.h"
#import <AVFoundation/AVFoundation.h>
#import <limits.h>
#import <math.h>

NSString *CSVideoParseConversation(UIViewController *chat) {
    if (!NSThread.isMainThread || UIApplication.sharedApplication.applicationState!=UIApplicationStateActive) return nil;
    UIWindow *window=chat.viewIfLoaded.window;
    UINavigationController *navigation=chat.navigationController;
    if (!window || window.hidden ||
        chat.isBeingDismissed || chat.isMovingFromParentViewController ||
        (navigation && (navigation.isBeingDismissed || navigation.topViewController!=chat))) return nil;
    id name=CSMessageActionNativeObject(chat,@"getCurrentChatName");
    return [name isKindOfClass:NSString.class] && [name length] ? name : nil;
}

static BOOL CSVideoSendError(NSError **error, NSString *description) {
    if (error) *error=[NSError errorWithDomain:@"CSVideoParseNativeSend" code:1
        userInfo:@{NSLocalizedDescriptionKey:description}];
    return NO;
}

static id CSVideoChatLogic(UIViewController *chat) {
    Class type=NSClassFromString(@"BaseMsgContentLogicController");
    for (NSString *getter in @[@"m_delegate",@"m_logicController",@"logicController"]) {
        id value=CSMessageActionNativeObject(chat,getter);
        if (type && [value isKindOfClass:type]) return value;
    }
    return nil;
}

static NSURL *CSVideoSendStagingDirectory(void) {
    NSFileManager *files=NSFileManager.defaultManager;
    NSURL *root=[[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
        URLByAppendingPathComponent:@"CSVideoParseNativeSend" isDirectory:YES];
    NSDate *cutoff=[NSDate dateWithTimeIntervalSinceNow:-24*60*60];
    for (NSURL *directory in [files contentsOfDirectoryAtURL:root
        includingPropertiesForKeys:@[NSURLContentModificationDateKey] options:NSDirectoryEnumerationSkipsHiddenFiles error:nil]) {
        if (![[NSUUID alloc] initWithUUIDString:directory.lastPathComponent]) continue;
        NSDate *modified=nil;
        if ([directory getResourceValue:&modified forKey:NSURLContentModificationDateKey error:nil] &&
            [modified compare:cutoff]==NSOrderedAscending) [files removeItemAtURL:directory error:nil];
    }
    NSURL *directory=[root URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    return [files createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:nil] ? directory : nil;
}

static id CSVideoMakeCapture(NSURL *source, NSURL *directory, NSString *conversation, unsigned long long size) {
    NSString *extension=source.pathExtension.lowercaseString;
    if (![@[@"mp4",@"mov",@"m4v"] containsObject:extension]) extension=@"mp4";
    NSURL *video=[[directory URLByAppendingPathComponent:@"video"] URLByAppendingPathExtension:extension];
    NSURL *thumb=[directory URLByAppendingPathComponent:@"preview.jpg"];
    NSFileManager *files=NSFileManager.defaultManager;
    if (![files linkItemAtURL:source toURL:video error:nil] &&
        ![files copyItemAtURL:source toURL:video error:nil]) return nil;

    AVURLAsset *asset=[AVURLAsset URLAssetWithURL:video options:nil];
    AVAssetImageGenerator *generator=[[AVAssetImageGenerator alloc] initWithAsset:asset];
    generator.appliesPreferredTrackTransform=YES;
    generator.maximumSize=CGSizeMake(480,480);
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    AVAssetTrack *track=[asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    double seconds=CMTimeGetSeconds(asset.duration);
    CGSize oriented=track ? CGSizeApplyAffineTransform(track.naturalSize,track.preferredTransform) : CGSizeZero;
    if (!track || !isfinite(seconds) || seconds<=0 || seconds>UINT_MAX ||
        !isfinite(oriented.width) || !isfinite(oriented.height) ||
        fabs(oriented.width)<1 || fabs(oriented.width)>UINT_MAX ||
        fabs(oriented.height)<1 || fabs(oriented.height)>UINT_MAX) return nil;
    CGImageRef frame=[generator copyCGImageAtTime:kCMTimeZero actualTime:NULL error:nil];
#pragma clang diagnostic pop
    if (!frame) return nil;
    unsigned int thumbWidth=(unsigned int)CGImageGetWidth(frame), thumbHeight=(unsigned int)CGImageGetHeight(frame);
    NSData *jpeg=UIImageJPEGRepresentation([UIImage imageWithCGImage:frame],0.78);
    CGImageRelease(frame);
    if (!jpeg.length || ![jpeg writeToURL:thumb options:NSDataWritingAtomic error:nil]) return nil;

    id capture=[[NSClassFromString(@"CaptureVideoInfo") alloc] init];
    if (!capture ||
        !CSMessageNativeSet(capture,@"setVideo_path:",video.path,YES) ||
        !CSMessageNativeSet(capture,@"setThumb_path:",thumb.path,YES) ||
        !CSMessageNativeSet(capture,@"setVideo_time:",@((unsigned int)ceil(seconds)),YES) ||
        !CSMessageNativeSet(capture,@"setVideo_size:",@((unsigned int)size),YES) ||
        !CSMessageNativeSet(capture,@"setThumb_size:",@((unsigned int)jpeg.length),YES) ||
        !CSMessageNativeSet(capture,@"setVideo_width:",@((unsigned int)fabs(oriented.width)),YES) ||
        !CSMessageNativeSet(capture,@"setVideo_height:",@((unsigned int)fabs(oriented.height)),YES) ||
        !CSMessageNativeSet(capture,@"setThumb_width:",@(thumbWidth),YES) ||
        !CSMessageNativeSet(capture,@"setThumb_height:",@(thumbHeight),YES) ||
        !CSMessageNativeSet(capture,@"setM_bForward:",@NO,NO) ||
        !CSMessageNativeSet(capture,@"setM_nsSpecifiedChatName:",conversation,NO)) return nil;
    return capture;
}

static NSString *CSVideoNativeSendSelector(id manager) {
    if (CSMessageNativeSupports(manager,@"AddVideoMsg:ToUsr:VideoInfo:MsgType:",@"@",@[@"@",@"@",@"@",@"I"]))
        return @"AddVideoMsg:ToUsr:VideoInfo:MsgType:";
    for (NSString *name in @[@"AddVideoMsg:ToUsr:VideoInfo:",@"AddShortVideoMsg:ToUsr:VideoInfo:"]) {
        if (CSMessageNativeSupports(manager,name,@"@",@[@"@",@"@",@"@"])) return name;
    }
    return nil;
}

BOOL CSVideoParseNativeSend(UIViewController *chat, NSURL *fileURL, BOOL video, NSUInteger expectedEpoch,
    BOOL *attempted, NSError **error) {
    if (attempted) *attempted=NO;
    NSString *conversation=[CSVideoParseConversation(chat) copy];
    if (!conversation.length || !CSBackupIsReady() || CSBackupAccountIsSuspended() ||
        CSBackupAccountEpoch()!=expectedEpoch)
        return CSVideoSendError(error,@"聊天已切换，请返回原聊天后重试。");
    NSString *account=[CSMessageCurrentAccount() copy];
    if (!account.length) return CSVideoSendError(error,@"当前微信账号不可用。");

    NSFileManager *files=NSFileManager.defaultManager;
    NSDictionary *attributes=fileURL.isFileURL ? [files attributesOfItemAtPath:fileURL.path error:nil] : nil;
    unsigned long long size=attributes.fileSize;
    if (![attributes.fileType isEqual:NSFileTypeRegular] || !size || size>(video?UINT_MAX:32*1024*1024))
        return CSVideoSendError(error,@"媒体文件不可用或过大。");

    NSURL *staging=nil;
    __block BOOL sent=NO, submitted=NO;
    @try {
        CSMessageNativeEnvironment *environment=[CSMessageNativeEnvironment new];
        id manager=[environment serviceNamed:@"CMessageMgr"];
        id logic=CSVideoChatLogic(chat);
        NSString *selector=video ? CSVideoNativeSendSelector(manager) : @"AddMsg:MsgWrap:";
        if (!selector || (!video && !CSMessageNativeSupports(manager,selector,@"v",@[@"@",@"@"])))
            return CSVideoSendError(error,@"当前微信版本无法发送此媒体。");

        id media=nil;
        if (video) {
            if (CSMessageNativeSupports(logic,@"CanSendVideoMsg",@"B",@[]) &&
                ![CSMessageNativeInvoke(logic,@"CanSendVideoMsg",@[]) boolValue])
                return CSVideoSendError(error,@"当前聊天无法发送视频。");
            staging=CSVideoSendStagingDirectory();
            if (staging) media=CSVideoMakeCapture(fileURL,staging,conversation,size);
        } else if (CSMessageNativeSupports(logic,@"FormImageMsg:withImage:withData:",@"@",@[@"@",@"@",@"@"])) {
            NSData *data=[NSData dataWithContentsOfURL:fileURL options:NSDataReadingMappedIfSafe error:nil];
            UIImage *image=data.length ? [UIImage imageWithData:data] : nil;
            if (image) {
                id wrap=CSMessageNativeInvoke(logic,@"FormImageMsg:withImage:withData:",@[conversation,image,data]);
                if ([wrap isKindOfClass:NSClassFromString(@"CMessageWrap")] &&
                    CSMessageNativeUnsigned(wrap,@"m_uiMessageType")==3 &&
                    [conversation isEqual:CSMessageActionNativeObject(wrap,@"m_nsToUsr")]) media=wrap;
            }
        }
        if (media) {
            CSBackupPerformAtAccountEpoch(expectedEpoch,^{
                if (CSBackupAccountIsSuspended() || ![account isEqualToString:CSMessageCurrentAccount()] ||
                    ![conversation isEqualToString:CSVideoParseConversation(chat)]) return;
                @try {
                    submitted=YES;
                    if (video) {
                        NSArray *arguments=[selector hasSuffix:@"MsgType:"] ?
                            @[account,conversation,media,@43] : @[account,conversation,media];
                        sent=CSMessageNativeInvoke(manager,selector,arguments)!=nil;
                    } else {
                        CSMessageNativeInvoke(manager,selector,@[conversation,media]);
                        sent=YES;
                    }
                } @catch (__unused NSException *exception) {}
            });
        }
    } @catch (__unused NSException *exception) {}
    // WeChat's uploader may still need both staged resources after the send method returns.
    if (staging && !submitted) [files removeItemAtURL:staging error:nil];
    if (attempted) *attempted=submitted;
    if (sent) return YES;
    if (submitted) return CSVideoSendError(error,@"微信未确认接收此媒体，请查看聊天中的发送状态。");
    return CSVideoSendError(error,@"当前无法将此媒体交给微信发送。");
}
