#import <Foundation/Foundation.h>
#import <CommonCrypto/CommonDigest.h>
#include <errno.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

// Preferences use a single owned filename. Only the current application may
// supply a directory. A previous container path is a reference, never an I/O target.
NS_INLINE NSURL *CSImageResourceRoot(void) {
    NSURL *library = [NSFileManager.defaultManager URLsForDirectory:NSLibraryDirectory inDomains:NSUserDomainMask].firstObject;
    return [library URLByAppendingPathComponent:@"Preferences/WeChatImprove" isDirectory:YES];
}

NS_INLINE NSString *CSImageNormalizedPath(NSString *path) {
    if (![path isKindOfClass:NSString.class] || !path.isAbsolutePath) return nil;
    unichar zero = 0;
    if ([path rangeOfString:[NSString stringWithCharacters:&zero length:1]].location != NSNotFound) return nil;
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *part in [path componentsSeparatedByString:@"/"]) {
        if ([part isEqual:@"."] || [part isEqual:@".."]) return nil;
        if (part.length) [parts addObject:part];
    }
    NSString *normalized = [@"/" stringByAppendingString:[parts componentsJoinedByString:@"/"]];
    char systemVar[PATH_MAX];
    if ([normalized hasPrefix:@"/var/"] && realpath("/var",systemVar) && !strcmp(systemVar,"/private/var"))
        normalized = [@"/private" stringByAppendingString:normalized];
    return normalized;
}

// Matches CSBackupCodec's canonical digest for a standard-domain string.
NS_INLINE NSString *CSImageOwnedName(NSString *key, NSString *contact) {
    NSData *identity = [[NSString stringWithFormat:@"standard/%@/%@", key, contact ?: @""] dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableData *canonical = [NSMutableData dataWithBytes:"s" length:1];
    uint64_t length = CFSwapInt64HostToBig(identity.length);
    [canonical appendBytes:&length length:sizeof(length)];
    [canonical appendData:identity];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(canonical.bytes, (CC_LONG)canonical.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:64];
    for (NSUInteger index = 0; index < sizeof(digest); index++) [hex appendFormat:@"%02x", digest[index]];
    return [NSString stringWithFormat:@"backup_%@.png", hex];
}

NS_INLINE NSString *CSImageFixedName(NSString *key) {
    if ([key isEqual:@"com.wechat.tweak.touch.trail.custom.image.path"]) return @"touch_trail.png";
    if ([key isEqual:@"com.wechat.tweak.navigation.separator.image"]) return @"separator_image.png";
    return nil;
}

NS_INLINE BOOL CSImageNameBelongsToKey(NSString *name, NSString *key, NSString *contact) {
    if (!name.length || ![name hasSuffix:@".png"] || [name containsString:@"/"] ||
        [name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) return NO;
    NSString *fixed = CSImageFixedName(key);
    if (fixed) return [name isEqual:fixed];
    NSString *prefix = nil;
    if ([key isEqual:@"com.wechat.enhance.calendar_image.image_path"]) prefix = @"backup_63616c656e646172";
    else if ([key isEqual:@"com.wechat.enhance.quick_panel.background_image_path"]) prefix = @"backup_717569636b70616e656c";
    else if ([key isEqual:@"com.wechat.tweak.navigation.contact.overrides"]) {
        if (!contact.length) return NO;
        if ([name isEqual:@"separator_image.png"] || [name isEqual:[NSString stringWithFormat:@"separator_%@.png",contact]]) return YES;
    } else if ([key hasPrefix:@"com.wechat.enhance.tabbar_style.icon."]) {
        NSString *suffix = [key substringFromIndex:@"com.wechat.enhance.tabbar_style.icon.".length];
        BOOL selected = [suffix hasPrefix:@"selected."];
        NSString *item = selected ? [suffix substringFromIndex:@"selected.".length] : suffix;
        if (![@[@"chat",@"contacts",@"discover",@"me"] containsObject:item]) return NO;
        if ([name isEqual:[NSString stringWithFormat:@"tabbar_icon_%@%@.png",item,selected ? @"_selected" : @""]]) return YES;
    } else return NO;
    if (name.length != 75 || ![name hasPrefix:@"backup_"]) return NO;
    if (prefix && [name hasPrefix:prefix]) {
        NSCharacterSet *invalid = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"].invertedSet;
        return [name rangeOfCharacterFromSet:invalid options:0 range:NSMakeRange(7,64)].location == NSNotFound;
    }
    return [name isEqual:CSImageOwnedName(key,contact)];
}

NS_INLINE NSString *CSImageReferenceName(NSString *reference, NSString *key, NSString *contact, NSURL *root) {
    if (![reference isKindOfClass:NSString.class] || !reference.length || !root.isFileURL) return nil;
    NSString *name = reference;
    if (reference.isAbsolutePath) {
        NSString *old = CSImageNormalizedPath(reference);
        NSString *base = CSImageNormalizedPath(root.path);
        if (!old || !base || [reference hasSuffix:@"/"]) return nil;
        NSString *parent = old.stringByDeletingLastPathComponent;
        if (![parent isEqual:base]) {
            // Allow only the application container component to change.
            NSString *suffix = @"/Library/Preferences/WeChatImprove";
            if (![parent hasSuffix:suffix] || ![base hasSuffix:suffix]) return nil;
            NSString *previous = [parent substringToIndex:parent.length-suffix.length];
            NSString *current = [base substringToIndex:base.length-suffix.length];
            if (!previous.lastPathComponent.length || !current.lastPathComponent.length ||
                ![previous.stringByDeletingLastPathComponent isEqual:current.stringByDeletingLastPathComponent]) return nil;
        }
        name = old.lastPathComponent;
    }
    return CSImageNameBelongsToKey(name,key,contact) ? name : nil;
}

// A directory may not exist on first save. Check its nearest existing
// ancestor too, before allowing a writer to create it.
NS_INLINE BOOL CSImageDirectoryIsSafe(NSURL *root) {
    if (!root.isFileURL) return NO;
    struct stat st;
    NSString *directory = root.path;
    while (lstat(directory.fileSystemRepresentation,&st) != 0) {
        if (errno != ENOENT || directory.length < 2) return NO;
        directory = directory.stringByDeletingLastPathComponent;
    }
    return S_ISDIR(st.st_mode) &&
        [CSImageNormalizedPath(directory) isEqual:CSImageNormalizedPath(directory.stringByResolvingSymlinksInPath)];
}

// For path-based UIKit readers. Descriptor-based stores additionally use
// openat(O_NOFOLLOW) and validate the opened directory before reading or deleting.
NS_INLINE NSString *CSImageResolvedPath(NSString *reference, NSString *key, NSString *contact, NSURL *root) {
    NSString *name = CSImageReferenceName(reference,key,contact,root);
    if (!name || !CSImageDirectoryIsSafe(root)) return nil;
    NSString *path = [root URLByAppendingPathComponent:name].path;
    struct stat st;
    if (lstat(path.fileSystemRepresentation,&st) != 0) return errno == ENOENT ? path : nil;
    return S_ISREG(st.st_mode) ? path : nil;
}
