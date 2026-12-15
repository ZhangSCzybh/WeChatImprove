#import "CSCalendarImageCropSource.h"
#import "CSCalendarImageStore.h"
#import "CSImageReference.h"
#import <CommonCrypto/CommonDigest.h>
#import <ImageIO/ImageIO.h>

static const NSUInteger CSCalendarSourceLimit = 12 * 1024 * 1024;

static NSData *CSCalendarOwner(NSString *account) {
    NSData *bytes = [account dataUsingEncoding:NSUTF8StringEncoding];
    if (!bytes.length) return nil;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(bytes.bytes, (CC_LONG)bytes.length, digest);
    return [NSData dataWithBytes:digest length:sizeof(digest)];
}

@implementation CSCalendarImageCropSource {
    NSData *_savedPixels;
}

- (void)dealloc {
    if (_image) CGImageRelease(_image);
}

+ (NSURL *)sourceDirectory {
    NSURL *root = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    return [root URLByAppendingPathComponent:@"WeChatImprove/CalendarCrop" isDirectory:YES];
}

+ (NSURL *)fileForBanner:(NSString *)path {
    // Restored banners have a registry-derived name. Never match those with an
    // older source on the device, even if their exported bytes are identical.
    if (![CSCalendarImageStore isManagedImagePath:path] ||
        ![path.lastPathComponent hasPrefix:[@"backup_" stringByAppendingString:CSCalendarImageStore.imageNamePrefix]]) return nil;
    NSURL *directory = self.sourceDirectory;
    if (!CSImageDirectoryIsSafe(directory)) return nil;
    NSURL *file = [directory URLByAppendingPathComponent:[path.lastPathComponent stringByAppendingString:@".crop"]];
    struct stat st;
    if (lstat(file.path.fileSystemRepresentation,&st) != 0) return errno == ENOENT ? file : nil;
    return S_ISREG(st.st_mode) ? file : nil;
}

+ (instancetype)readImage:(CGImageSourceRef)source {
    if (!source || CGImageSourceGetCount(source) != 1) return nil;
    NSDictionary *options = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
                              (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@YES,
                              (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@2560,
                              (__bridge NSString *)kCGImageSourceShouldCacheImmediately:@YES};
    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    if (!image) return nil;
    CSCalendarImageCropSource *result = [self new];
    result->_image = image;
    result.zoom = 1;
    result.centerFraction = CGPointMake(.5, .5);
    return result;
}

+ (instancetype)sourceAtURL:(NSURL *)url error:(NSError **)error {
    NSNumber *length = nil;
    if (!url.isFileURL || ![url getResourceValue:&length forKey:NSURLFileSizeKey error:error]) return nil;
    if (!length.unsignedLongLongValue || length.unsignedLongLongValue > 64 * 1024 * 1024) {
        if (error) *error = [NSError errorWithDomain:@"CSCalendarCrop" code:1 userInfo:@{NSLocalizedDescriptionKey:@"请选择不超过 64 MiB 的静态图片。"}];
        return nil;
    }
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    id result = [self readImage:source];
    if (source) CFRelease(source);
    return result;
}

+ (instancetype)sourceForBanner:(NSString *)path account:(NSString *)account {
    NSURL *file = [self fileForBanner:path];
    NSDictionary *attributes = file ? [NSFileManager.defaultManager attributesOfItemAtPath:file.path error:nil] : nil;
    if (![attributes.fileType isEqual:NSFileTypeRegular] || attributes.fileSize > CSCalendarSourceLimit + 4096) return nil;
    NSDictionary *saved = [NSDictionary dictionaryWithContentsOfURL:file error:nil];
    if (![CSCalendarOwner(account) isEqual:saved[@"owner"]] || ![path.lastPathComponent isEqual:saved[@"banner"]]) return nil;
    NSData *data = saved[@"photo"];
    if (![data isKindOfClass:NSData.class] || !data.length || data.length > CSCalendarSourceLimit) return nil;
    for (NSString *key in @[@"turns",@"zoom",@"x",@"y"])
        if (![saved[key] isKindOfClass:NSNumber.class] || !isfinite([saved[key] doubleValue])) return nil;
    CGImageSourceRef image = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    CSCalendarImageCropSource *result = [self readImage:image];
    if (image) CFRelease(image);
    if (!result) return nil;
    result->_savedPixels = data;
    result.turns = [saved[@"turns"] unsignedIntegerValue] % 4;
    result.zoom = MAX(1, MIN(8, [saved[@"zoom"] doubleValue]));
    result.centerFraction = CGPointMake(MAX(0, MIN(1, [saved[@"x"] doubleValue])), MAX(0, MIN(1, [saved[@"y"] doubleValue])));
    return result;
}

- (BOOL)saveForBanner:(NSString *)path account:(NSString *)account error:(NSError **)error {
    NSURL *file = [self.class fileForBanner:path];
    NSData *owner = CSCalendarOwner(account);
    if (!file || !owner || !_image) return NO;
    NSURL *directory = self.class.sourceDirectory;
    if (![NSFileManager.defaultManager createDirectoryAtURL:directory withIntermediateDirectories:YES
                                                attributes:@{NSFilePosixPermissions:@0700} error:error]) return NO;
    if (![[NSFileManager.defaultManager attributesOfItemAtPath:directory.path error:error].fileType isEqual:NSFileTypeDirectory]) return NO;
    if (![directory setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:error]) return NO;
    // Preserve the original encoded copy across later adjustments, avoiding
    // generation loss. PNG keeps transparency when the source fits the bound.
    NSData *photo = _savedPixels;
    if (!photo) {
        CGImageAlphaInfo alpha = CGImageGetAlphaInfo(_image);
        BOOL transparent = alpha != kCGImageAlphaNone && alpha != kCGImageAlphaNoneSkipFirst && alpha != kCGImageAlphaNoneSkipLast;
        for (NSString *type in (transparent ? @[@"public.png",@"public.jpeg"] : @[@"public.jpeg"])) {
            NSMutableData *buffer = [NSMutableData data];
            CGImageDestinationRef destination = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)buffer, (__bridge CFStringRef)type, 1, NULL);
            if (!destination) continue;
            NSDictionary *options = @{(__bridge NSString *)kCGImageDestinationLossyCompressionQuality:@.96};
            CGImageDestinationAddImage(destination, _image, (__bridge CFDictionaryRef)options);
            BOOL success = CGImageDestinationFinalize(destination);
            CFRelease(destination);
            if (success && buffer.length <= CSCalendarSourceLimit) { photo = buffer; break; }
        }
        if (!photo) return NO;
    }
    NSDictionary *metadata = @{@"owner":owner, @"banner":path.lastPathComponent, @"photo":photo, @"turns":@(self.turns),
                               @"zoom":@(self.zoom), @"x":@(self.centerFraction.x), @"y":@(self.centerFraction.y)};
    NSData *bytes = [NSPropertyListSerialization dataWithPropertyList:metadata format:NSPropertyListBinaryFormat_v1_0 options:0 error:error];
    return [bytes writeToURL:file options:NSDataWritingAtomic error:error];
}

+ (void)removeForBanner:(NSString *)path {
    NSURL *file = [self fileForBanner:path];
    if (file) [NSFileManager.defaultManager removeItemAtURL:file error:nil];
}
@end
