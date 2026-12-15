#import "CSImageReference.h"
#import "CSCalendarImageStore.h"
#import "CSCalendarImageCropSource.h"
#import "CSCalendarProfile.h"
#import <objc/runtime.h>

// Redirect only this process's two Library lookups to a disposable data container.
static NSURL *container;
@implementation NSFileManager (ImageReferenceSandbox)
- (NSArray<NSURL *> *)testURLsForDirectory:(NSSearchPathDirectory)directory inDomains:(NSSearchPathDomainMask)domain {
    if (domain == NSUserDomainMask) {
        if (directory == NSLibraryDirectory) return @[[container URLByAppendingPathComponent:@"Library" isDirectory:YES]];
        if (directory == NSApplicationSupportDirectory)
            return @[[container URLByAppendingPathComponent:@"Library/Application Support" isDirectory:YES]];
    }
    return [self testURLsForDirectory:directory inDomains:domain];
}
@end

@interface TestPreferences : NSUserDefaults
@property (nonatomic, strong) NSMutableDictionary *values;
@end
@implementation TestPreferences
- (id)objectForKey:(NSString *)key { return self.values[key]; }
- (NSString *)stringForKey:(NSString *)key { return self.values[key]; }
- (NSDictionary *)dictionaryForKey:(NSString *)key { return self.values[key]; }
- (void)setObject:(id)value forKey:(NSString *)key { self.values[key] = value; }
- (void)removeObjectForKey:(NSString *)key { self.values[key] = nil; }
- (NSDictionary *)dictionaryRepresentation { return self.values.copy; }
@end

static void TestSharing(NSString *old, NSString *name, NSString *current) {
    TestPreferences *defaults = [TestPreferences new];
    defaults.values = [@{CSCalendarImagePathKey:old} mutableCopy];
    CSCalendarProfile *home = [[CSCalendarProfile alloc] initWithDefaults:defaults account:@"one" tab:CSCalendarDefaultTab];
    CSCalendarProfile *group = [[CSCalendarProfile alloc] initWithDefaults:defaults account:@"two" tab:@"group"];
    assert([[home stringForKey:CSCalendarImagePathKey] isEqual:name]);
    group.following = NO;
    [home removeObjectForKey:CSCalendarImagePathKey];
    assert([home referencesImage:name] && [home referencesImage:current]);
    [group setObject:current forKey:CSCalendarImagePathKey];
    assert([defaults.values[CSCalendarProfileKey(@"two")][@"group"][CSCalendarImagePathKey] isEqual:name]);
    assert([home referencesImage:old]);
    [group removeObjectForKey:CSCalendarImagePathKey];
    assert(![home referencesImage:old]);
    [group setBool:YES forKey:CSTimeMachineEnabledKey];
    NSDictionary *chat = @{@"account":@"two", @"conversation":@"first"};
    [group setObject:chat forKey:CSTimeMachineConfigKey];
    [group setObject:old forKey:CSCalendarImagePathKey];
    assert([home referencesImage:current]);
    [group setObject:@{@"account":@"two", @"conversation":@"second"} forKey:CSTimeMachineConfigKey];
    assert(![group stringForKey:CSCalendarImagePathKey] && [home referencesImage:old]);
    [group setObject:chat forKey:CSTimeMachineConfigKey];
    assert([[group stringForKey:CSCalendarImagePathKey] isEqual:name]);
    [group removeObjectForKey:CSCalendarImagePathKey];
    assert(![home referencesImage:name]);
}

int main(int argc, char **argv) { @autoreleasepool {
    assert(argc == 2);
    NSURL *base = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]] isDirectory:YES].URLByResolvingSymlinksInPath;
    container = [base URLByAppendingPathComponent:@"A" isDirectory:YES];
    NSFileManager *manager = NSFileManager.defaultManager;
    Method real = class_getInstanceMethod(manager.class, @selector(URLsForDirectory:inDomains:));
    Method isolated = class_getInstanceMethod(manager.class, @selector(testURLsForDirectory:inDomains:));
    method_exchangeImplementations(real, isolated);
    assert([CSImageResourceRoot().path isEqual:[base.path stringByAppendingPathComponent:@"A/Library/Preferences/WeChatImprove"]]);
    assert([CSCalendarImageCropSource.sourceDirectory.path hasPrefix:container.path]);
    NSData *png = [[NSData alloc] initWithBase64EncodedString:
        @"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=" options:0];
    NSString *old = [CSCalendarImageStore storeImageData:png error:NULL];
    NSString *panel = [CSQuickPanelBackgroundImageStore storeImageData:png error:NULL];
    assert(old.isAbsolutePath && panel.isAbsolutePath);
    NSData *stored = [CSCalendarImageStore imageDataAtPath:old];
    assert(stored.length);
    CSCalendarImageCropSource *crop = [CSCalendarImageCropSource sourceAtURL:[NSURL fileURLWithPath:old] error:NULL];
    crop.zoom = 2.5;
    assert([crop saveForBanner:old account:@"one" error:NULL]);

    NSURL *next = [base URLByAppendingPathComponent:@"B" isDirectory:YES];
    assert([manager moveItemAtURL:container toURL:next error:NULL]);
    container = next;
    NSURL *root = CSImageResourceRoot();
    NSString *name = old.lastPathComponent, *current = [root.path stringByAppendingPathComponent:name];
    assert(![manager fileExistsAtPath:old] && [manager fileExistsAtPath:current]);
    for (NSString *ref in @[old, name, current]) {
        assert([CSImageResolvedPath(ref,CSCalendarImagePathKey,nil,root) isEqual:current]);
        assert([[CSCalendarImageStore imageDataAtPath:ref] isEqual:stored]);
        assert([CSCalendarImageCropSource sourceForBanner:ref account:@"one"].zoom == 2.5);
        assert(![CSCalendarImageCropSource sourceForBanner:ref account:@"two"]);
    }
    TestSharing(old, name, current);
    for (NSString *bad in @[panel, panel.lastPathComponent, [@"../" stringByAppendingString:name],
            [NSString stringWithFormat:@"%@/a/../%@",root.path,name],
            [base.path stringByAppendingPathComponent:[@"unrelated/A/Library/Preferences/WeChatImprove" stringByAppendingPathComponent:name]],
            [old stringByAppendingString:@"/"], [@"file://" stringByAppendingString:old]]) {
        assert(![CSCalendarImageStore imageDataAtPath:bad]);
        assert(![CSCalendarImageStore removeImageAtPath:bad error:NULL]);
        [CSCalendarImageCropSource removeForBanner:bad];
    }
    assert([CSCalendarImageCropSource sourceForBanner:name account:@"one"]);
    assert(![CSQuickPanelBackgroundImageStore removeImageAtPath:old error:NULL]);
    assert([CSQuickPanelBackgroundImageStore imageDataAtPath:panel]);
    assert([CSQuickPanelBackgroundImageStore imageDataAtPath:panel.lastPathComponent]);

    NSURL *cropDir = CSCalendarImageCropSource.sourceDirectory;
    NSURL *cropFile = [cropDir URLByAppendingPathComponent:[name stringByAppendingString:@".crop"]];
    for (NSURL *target in @[cropFile, cropDir, cropDir.URLByDeletingLastPathComponent]) {
        NSURL *moved = [base URLByAppendingPathComponent:@"saved-source" isDirectory:target.hasDirectoryPath];
        assert([manager moveItemAtURL:target toURL:moved error:NULL]);
        assert([manager createSymbolicLinkAtURL:target withDestinationURL:moved error:NULL]);
        assert(![CSCalendarImageCropSource sourceForBanner:name account:@"one"]);
        assert(![crop saveForBanner:old account:@"two" error:NULL]);
        [CSCalendarImageCropSource removeForBanner:name];
        assert([manager destinationOfSymbolicLinkAtPath:target.path error:NULL]);
        assert([manager removeItemAtURL:target error:NULL]);
        assert([manager moveItemAtURL:moved toURL:target error:NULL]);
        assert([CSCalendarImageCropSource sourceForBanner:old account:@"one"].zoom == 2.5);
    }

    // Neither a symlink leaf nor a symlinked image directory can redirect a read or deletion.
    NSString *link = [CSCalendarImageStore storeImageData:png error:NULL];
    assert([CSCalendarImageStore removeImageAtPath:link.lastPathComponent error:NULL]);
    assert([manager createSymbolicLinkAtPath:link withDestinationPath:current error:NULL]);
    assert(!CSImageResolvedPath(link,CSCalendarImagePathKey,nil,root));
    assert(![CSCalendarImageStore imageDataAtPath:link.lastPathComponent]);
    assert(![CSCalendarImageStore removeImageAtPath:link error:NULL]);
    assert([manager fileExistsAtPath:current]);
    NSURL *saved = [base URLByAppendingPathComponent:@"saved" isDirectory:YES];
    assert([manager moveItemAtURL:root toURL:saved error:NULL]);
    assert([manager createSymbolicLinkAtURL:root withDestinationURL:saved error:NULL]);
    assert(!CSImageResolvedPath(old,CSCalendarImagePathKey,nil,root));
    assert(![CSCalendarImageStore imageDataAtPath:old]);
    assert(![CSCalendarImageStore removeImageAtPath:old error:NULL]);
    assert([manager removeItemAtURL:root error:NULL]);
    assert([manager moveItemAtURL:saved toURL:root error:NULL]);

    // Even if the previous container reappears, it is never the read/delete target.
    assert([manager createDirectoryAtPath:old.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:NULL]);
    assert([@"sentinel" writeToFile:old atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    assert([[CSCalendarImageStore imageDataAtPath:old] isEqual:stored]);
    [CSCalendarImageCropSource removeForBanner:old];
    assert(![CSCalendarImageCropSource sourceForBanner:name account:@"one"]);
    assert([CSCalendarImageStore removeImageAtPath:old error:NULL]);
    assert(![manager fileExistsAtPath:current]);
    assert([[NSString stringWithContentsOfFile:old encoding:NSUTF8StringEncoding error:NULL] isEqual:@"sentinel"]);
    method_exchangeImplementations(real, isolated);
    puts("PASS relocated images, isolated crops, shared group and album references, bounded reads and deletion");
    return 0;
} }
