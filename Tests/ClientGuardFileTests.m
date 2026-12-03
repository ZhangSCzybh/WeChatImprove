#import <Foundation/Foundation.h>
#import <objc/message.h>
#import "CSClientGuard.h"
#import "CSClientGuardInterfaceRegistry.h"
#import "CSClientGuardPathPolicy.h"

static NSUInteger Assertions;
#define CHECK(...) do { Assertions++; if (!(__VA_ARGS__)) { fprintf(stderr,"ClientGuardFileTests FAIL %d: %s\n%s\n",__LINE__,#__VA_ARGS__,CSClientGuardDiagnosticSummary().UTF8String); exit(1); } } while (0)

static id DirectorySource, ReadSource, EnumeratorSource, LastInput, LastKeys;
static NSUInteger Calls, LastOptions;
static NSError *PredecessorError;
static BOOL ThrowOriginal;

void CSClientGuardTestHookMessage(Class cls, SEL selector, IMP replacement, IMP *original) {
    Method method = class_getInstanceMethod(cls, selector);
    *original = method_getImplementation(method);
    method_setImplementation(method, replacement);
}
static void Touch(id input, NSError *__autoreleasing *error) {
    Calls++; LastInput = input;
    if (error) *error = PredecessorError;
    if (ThrowOriginal) [NSException raise:@"FileOriginalFixture" format:@"preserved"];
}
static BOOL Exists(__unused id object, __unused SEL cmd, id path) { Touch(path,NULL); return YES; }
static BOOL ExistsDirectory(__unused id object, __unused SEL cmd, id path, BOOL *directory) {
    Touch(path,NULL); if (directory) *directory = YES; return YES;
}
static BOOL OpenURL(__unused id object, __unused SEL cmd, id url) { Touch(url,NULL); return YES; }
static bool OpenURLBool(__unused id object, __unused SEL cmd, id url) { Touch(url,NULL); return true; }
static id List(__unused id object, __unused SEL cmd, id path, NSError *__autoreleasing *error) { Touch(path,error); return DirectorySource; }
static id ListURL(__unused id object, __unused SEL cmd, id url, id keys, NSUInteger options, NSError *__autoreleasing *error) {
    LastKeys = keys; LastOptions = options; Touch(url,error); return DirectorySource;
}
static id Subpaths(__unused id object, __unused SEL cmd, id path) { Touch(path,NULL); return DirectorySource; }
static id Enumerate(__unused id object, __unused SEL cmd, id path) { Touch(path,NULL); return EnumeratorSource; }
static id EnumerateURL(__unused id object, __unused SEL cmd, id url, id keys, NSUInteger options, id handler) {
    (void)handler; LastKeys = keys; LastOptions = options; Touch(url,NULL); return EnumeratorSource;
}
static id Read(__unused id object, __unused SEL cmd, id path) {
    Touch(path,NULL);
    return ReadSource;
}
static id ReadError(__unused id object, __unused SEL cmd, id path, NSError *__autoreleasing *error) { Touch(path,error); return ReadSource; }
static id ReadOptions(__unused id object, __unused SEL cmd, id path, NSUInteger options, NSError *__autoreleasing *error) {
    LastOptions = options; Touch(path,error); return ReadSource;
}
static id Resource2(__unused id object, __unused SEL cmd, id name, __unused id extension) { Touch(name,NULL); return ReadSource; }
static id Resource3(__unused id object, __unused SEL cmd, id name, __unused id extension, __unused id directory) { Touch(name,NULL); return ReadSource; }
static id Resource4(__unused id object, __unused SEL cmd, id name, __unused id extension, __unused id directory, __unused id extra) { Touch(name,NULL); return ReadSource; }

@interface FileEnumeratorFixture : NSDirectoryEnumerator
@property(nonatomic, copy) NSArray *items;
@property(nonatomic) NSUInteger index, nextCalls, skips;
@property(nonatomic) BOOL throwsOnNext;
@end
@implementation FileEnumeratorFixture
- (id)nextObject {
    self.nextCalls++;
    if (self.throwsOnNext) [NSException raise:@"FileEnumeratorOriginal" format:@"preserved"];
    return self.index < self.items.count ? self.items[self.index++] : nil;
}
- (void)skipDescendants { self.skips++; }
- (NSUInteger)level { return 7; }
- (NSDictionary *)fileAttributes { return @{@"file":@1}; }
- (NSDictionary *)directoryAttributes { return @{@"directory":@1}; }
- (BOOL)isEnumeratingDirectoryPostOrder { return NO; }
@end

static void Replace(Class cls, SEL selector, IMP implementation) {
    Method method = class_getInstanceMethod(cls,selector); CHECK(method != NULL);
    method_setImplementation(method,implementation);
}
static void Configure(NSUserDefaults *defaults, NSArray *identifiers) {
    [defaults setBool:YES forKey:CSClientGuardEnabledKey];
    [defaults setBool:YES forKey:CSClientGuardScopedKey];
    for (NSDictionary *row in CSClientGuardOptions())
        [defaults setBool:[identifiers containsObject:row[@"identifier"]] forKey:CSClientGuardPreferenceKey(row[@"identifier"])];
    CSClientGuardRefresh();
}
static id Send1(id object, SEL selector, id value) { return ((id (*)(id,SEL,id))objc_msgSend)(object,selector,value); }
static BOOL CanOpen(id object, NSURL *url, BOOL boolABI) {
    return boolABI ? ((bool (*)(id,SEL,id))objc_msgSend)(object,NSSelectorFromString(@"canOpenURL:"),url) :
        ((BOOL (*)(id,SEL,id))objc_msgSend)(object,NSSelectorFromString(@"canOpenURL:"),url);
}
static FileEnumeratorFixture *NewEnumerator(NSArray *items) {
    FileEnumeratorFixture *source = [FileEnumeratorFixture new]; source.items = items; EnumeratorSource = source; return source;
}

static void CheckRestrictedURLRoot(NSFileManager *manager, NSUserDefaults *defaults) {
    NSURL *root = [NSURL fileURLWithPath:@"/private/var/jb" isDirectory:YES];
    NSURL *first = [root URLByAppendingPathComponent:@"first"], *second = [root URLByAppendingPathComponent:@"second"];
    NSArray *keys = @[NSURLIsDirectoryKey];
    // A missing root has no next entry for either error-handler decision.
    for (NSNumber *decision in @[@NO,@YES]) {
        __block NSUInteger callbacks = 0;
        __block NSURL *receivedURL;
        __block NSError *receivedError;
        FileEnumeratorFixture *source = NewEnumerator(@[first]);
        CSClientGuardWithCheckScope(^{
            NSUInteger before = Calls;
            NSDirectoryEnumerator *enumerator = [manager enumeratorAtURL:root includingPropertiesForKeys:keys options:17
                errorHandler:^BOOL(NSURL *url, NSError *error) {
                    callbacks++; receivedURL = url; receivedError = error; return decision.boolValue;
                }];
            CHECK(enumerator != nil && enumerator != source);
            CHECK(Calls == before + 1 && LastInput == root && LastKeys == keys && LastOptions == 17);
            CHECK(callbacks == 0 && source.nextCalls == 0);
            CHECK([enumerator nextObject] == nil);
            CHECK(callbacks == 1 && source.nextCalls == 0 && receivedURL == root);
            CHECK([receivedError.domain isEqual:NSCocoaErrorDomain] && receivedError.code == NSFileReadNoSuchFileError);
            CHECK([receivedError.userInfo[NSURLErrorKey] isEqual:root]);
            CHECK([receivedError.userInfo[NSFilePathErrorKey] isEqual:root.path]);
            CHECK([enumerator nextObject] == nil && callbacks == 1 && source.nextCalls == 0);
        });
    }
    CSClientGuardWithCheckScope(^{
        FileEnumeratorFixture *source = NewEnumerator(@[first]);
        NSDirectoryEnumerator *enumerator = [manager enumeratorAtURL:root includingPropertiesForKeys:nil options:0 errorHandler:nil];
        CHECK(enumerator != nil && source.nextCalls == 0);
        CHECK([enumerator nextObject] == nil && [enumerator nextObject] == nil && source.nextCalls == 0);
    });
    CSClientGuardWithCheckScope(^{
        __block NSUInteger callbacks = 0;
        FileEnumeratorFixture *source = NewEnumerator(@[first]);
        NSException *expected = [NSException exceptionWithName:@"RootHandlerFixture" reason:@"preserved" userInfo:nil];
        NSDirectoryEnumerator *enumerator = [manager enumeratorAtURL:root includingPropertiesForKeys:nil options:0
            errorHandler:^BOOL(__unused NSURL *url, __unused NSError *error) { callbacks++; @throw expected; }];
        BOOL caught = NO;
        @try { [enumerator nextObject]; } @catch (NSException *exception) { caught = exception == expected; }
        CHECK(caught && callbacks == 1 && source.nextCalls == 0);
        CHECK([enumerator nextObject] == nil && callbacks == 1 && source.nextCalls == 0);
    });
    // Creation, unknown predecessor values and predecessor exceptions retain
    // their own contract; the wrapper never eagerly asks for a first object.
    CSClientGuardWithCheckScope(^{
        __block NSUInteger callbacks = 0;
        EnumeratorSource = @42;
        id unknown = [manager enumeratorAtURL:root includingPropertiesForKeys:nil options:0
            errorHandler:^BOOL(__unused NSURL *url, __unused NSError *error) { callbacks++; return NO; }];
        CHECK(unknown == EnumeratorSource && callbacks == 0);
        NewEnumerator(@[first]); ThrowOriginal = YES;
        BOOL caught = NO;
        @try {
            [manager enumeratorAtURL:root includingPropertiesForKeys:nil options:0
                errorHandler:^BOOL(__unused NSURL *url, __unused NSError *error) { callbacks++; return NO; }];
        } @catch (NSException *exception) { caught = [exception.name isEqual:@"FileOriginalFixture"]; }
        ThrowOriginal = NO; CHECK(caught && callbacks == 0);
    });
    __block NSDirectoryEnumerator *retained;
    __block NSUInteger callbacks = 0;
    FileEnumeratorFixture *source = NewEnumerator(@[first,second]);
    CSClientGuardWithCheckScope(^{
        retained = [manager enumeratorAtURL:root includingPropertiesForKeys:nil options:0
            errorHandler:^BOOL(__unused NSURL *url, __unused NSError *error) { callbacks++; return YES; }];
    });
    CHECK([retained nextObject] == first && callbacks == 0 && source.nextCalls == 1);
    CSClientGuardWithCheckScope(^{ CHECK([retained nextObject] == nil && callbacks == 1 && source.nextCalls == 1); });
    CHECK([retained nextObject] == second && callbacks == 1 && source.nextCalls == 2);
    source.throwsOnNext = YES;
    BOOL caught = NO;
    @try { [retained nextObject]; } @catch (NSException *exception) { caught = [exception.name isEqual:@"FileEnumeratorOriginal"]; }
    CHECK(caught);
    CSClientGuardWithCheckScope(^{
        __block NSUInteger bypassCallbacks = 0;
        FileEnumeratorFixture *predecessor = NewEnumerator(@[first,second]);
        NSDirectoryEnumerator *enumerator = [manager enumeratorAtURL:root includingPropertiesForKeys:nil options:0
            errorHandler:^BOOL(__unused NSURL *url, __unused NSError *error) { bypassCallbacks++; return NO; }];
        CSClientGuardWithoutOverrides(^{ CHECK([enumerator nextObject] == first && bypassCallbacks == 0); });
        CHECK([enumerator nextObject] == nil && bypassCallbacks == 1 && predecessor.nextCalls == 1);
        CSClientGuardWithoutOverrides(^{ CHECK([enumerator nextObject] == second && bypassCallbacks == 1); });
    });
    for (NSString *key in @[CSClientGuardEnabledKey,CSClientGuardPreferenceKey(@"jailbreak_paths")]) {
        Configure(defaults,@[@"jailbreak_paths",@"url_schemes"]);
        CSClientGuardWithCheckScope(^{
            __block NSUInteger changedCallbacks = 0;
            FileEnumeratorFixture *predecessor = NewEnumerator(@[first,second]);
            NSDirectoryEnumerator *enumerator = [manager enumeratorAtURL:root includingPropertiesForKeys:nil options:0
                errorHandler:^BOOL(__unused NSURL *url, __unused NSError *error) { changedCallbacks++; return NO; }];
            CSClientGuardSetSetting(key,NO);
            CHECK([enumerator nextObject] == first && changedCallbacks == 0 && predecessor.nextCalls == 1);
            CSClientGuardSetSetting(key,YES); CSClientGuardRefresh();
            CHECK([enumerator nextObject] == nil && changedCallbacks == 1 && predecessor.nextCalls == 1);
            CHECK([enumerator nextObject] == nil && changedCallbacks == 1);
            CSClientGuardSetSetting(key,NO);
            CHECK([enumerator nextObject] == second && changedCallbacks == 1 && predecessor.nextCalls == 2);
        });
    }
    Configure(defaults,@[@"jailbreak_paths",@"url_schemes"]);
    // A callback may revoke the policy itself without a retry or lost delegate.
    CSClientGuardWithCheckScope(^{
        __block NSUInteger changedCallbacks = 0;
        FileEnumeratorFixture *predecessor = NewEnumerator(@[first]);
        NSDirectoryEnumerator *enumerator = [manager enumeratorAtURL:root includingPropertiesForKeys:nil options:0
            errorHandler:^BOOL(__unused NSURL *url, __unused NSError *error) {
                changedCallbacks++; CSClientGuardSetSetting(CSClientGuardEnabledKey,NO); return YES;
            }];
        CHECK([enumerator nextObject] == nil && changedCallbacks == 1 && predecessor.nextCalls == 0);
        CHECK([enumerator nextObject] == first && changedCallbacks == 1 && predecessor.nextCalls == 1);
    });
    Configure(defaults,@[@"jailbreak_paths",@"url_schemes"]);
}

int main(int argc, const char **argv) { @autoreleasepool {
    BOOL boolABI = argc > 1 && strcmp(argv[1],"--bool") == 0;
    CHECK(CSClientGuardRestrictedPathRules().count == 25);
    CHECK(CSClientGuardRestrictedSchemes().count == 14);
    for (NSDictionary *rule in CSClientGuardRestrictedPathRules()) {
        NSString *path = rule[@"path"];
        CHECK(CSClientGuardIsRestrictedPath(path));
        CHECK(!CSClientGuardIsRestrictedPath([path stringByAppendingString:@"-safe"]));
        CHECK(CSClientGuardIsRestrictedPath([path stringByAppendingPathComponent:@"child"]) == [rule[@"directory"] boolValue]);
    }
    CHECK(CSClientGuardIsRestrictedPath(@"/var/jb"));
    CHECK(CSClientGuardIsRestrictedPath(@"/private/var//jb/./x/../y"));
    CHECK(CSClientGuardIsRestrictedPath(@"/private/etc/apt/sources.list"));
    CHECK(!CSClientGuardIsRestrictedPath(@"/tmp/usr/sbin/frida-server"));
    CHECK(!CSClientGuardIsRestrictedPath(@"relative/var/jb"));
    CHECK(!CSClientGuardIsRestrictedPath(@42));
    CHECK(!CSClientGuardIsRestrictedPath(@"/var/jb/../../safe"));
    CHECK(!CSClientGuardIsRestrictedChild(@"/var",@"../usr/bin/ssh",NO));
    CHECK(CSClientGuardFileURLPath([NSURL URLWithString:@"https://example.invalid/var/jb"]) == nil);
    CHECK(CSClientGuardFileURLPath([NSURL URLWithString:@"file://remote.invalid/var/jb"]) == nil);
    for (NSString *scheme in CSClientGuardRestrictedSchemes())
        CHECK(CSClientGuardIsRestrictedScheme([NSURL URLWithString:[[scheme uppercaseString] stringByAppendingString:@"://fixture"]]));
    CHECK(!CSClientGuardIsRestrictedScheme([NSURL URLWithString:@"https://cydia.example.invalid"]));

    NSString *suite = [@"com.wechatimprove.file-tests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:[@"client-guard-files-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    NSString *hostPath = [root stringByAppendingPathComponent:@"Host.app"];
    NSString *otherPath = [root stringByAppendingPathComponent:@"Other.app"];
    NSFileManager *manager = [NSFileManager new];
    for (NSString *path in @[hostPath,otherPath]) {
        CHECK([manager createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:NULL]);
        CHECK([@{@"CFBundleIdentifier":[@"fixture." stringByAppendingString:path.lastPathComponent],@"CFBundlePackageType":@"APPL"}
            writeToFile:[path stringByAppendingPathComponent:@"Info.plist"] atomically:YES]);
    }
    // Prepare real resources before replacing any read endpoint.
    NSDictionary *replacementInfo = @{@"fixture":@"replacement"};
    CHECK([replacementInfo writeToFile:[hostPath stringByAppendingPathComponent:@"siri.plist"] atomically:YES]);
    NSBundle *host = [NSBundle bundleWithPath:hostPath], *other = [NSBundle bundleWithPath:otherPath];
    CHECK(host != nil && other != nil);
    CSClientGuardUseTestDefaults(defaults,hostPath,[NSURL fileURLWithPath:[root stringByAppendingPathComponent:@"Library"]]);
    CSClientGuardStart(); CSClientGuardRefresh();
    CHECK(!CSClientGuardShouldApply(CSClientGuardJailbreakPaths,NO));
    CHECK(!CSClientGuardShouldApply(CSClientGuardURLSchemes,NO));

    Class application = objc_allocateClassPair(NSObject.class,"UIApplication",0); CHECK(application != Nil);
    CHECK(class_addMethod(application,NSSelectorFromString(@"canOpenURL:"),boolABI ? (IMP)OpenURLBool : (IMP)OpenURL,boolABI ? "B@:@" : "c@:@"));
    objc_registerClassPair(application);
    id app = [application new];
    Replace(NSFileManager.class,@selector(fileExistsAtPath:),(IMP)Exists);
    Replace(NSFileManager.class,@selector(fileExistsAtPath:isDirectory:),(IMP)ExistsDirectory);
    Replace(NSFileManager.class,@selector(contentsOfDirectoryAtPath:error:),(IMP)List);
    Replace(NSFileManager.class,@selector(contentsOfDirectoryAtURL:includingPropertiesForKeys:options:error:),(IMP)ListURL);
    Replace(NSFileManager.class,@selector(subpathsAtPath:),(IMP)Subpaths);
    Replace(NSFileManager.class,@selector(subpathsOfDirectoryAtPath:error:),(IMP)List);
    Replace(NSFileManager.class,@selector(enumeratorAtPath:),(IMP)Enumerate);
    Replace(NSFileManager.class,@selector(enumeratorAtURL:includingPropertiesForKeys:options:errorHandler:),(IMP)EnumerateURL);
    Replace(object_getClass(NSString.class),@selector(stringWithContentsOfFile:encoding:error:),(IMP)ReadOptions);
    Replace(object_getClass(NSString.class),@selector(stringWithContentsOfURL:encoding:error:),(IMP)ReadOptions);
    Replace(object_getClass(NSDictionary.class),@selector(dictionaryWithContentsOfFile:),(IMP)Read);
    Replace(object_getClass(NSDictionary.class),@selector(dictionaryWithContentsOfURL:),(IMP)Read);
    Replace(object_getClass(NSDictionary.class),@selector(dictionaryWithContentsOfURL:error:),(IMP)ReadError);
    Replace(object_getClass(NSData.class),@selector(dataWithContentsOfFile:),(IMP)Read);
    Replace(object_getClass(NSData.class),@selector(dataWithContentsOfURL:),(IMP)Read);
    Replace(object_getClass(NSData.class),@selector(dataWithContentsOfFile:options:error:),(IMP)ReadOptions);
    Replace(object_getClass(NSData.class),@selector(dataWithContentsOfURL:options:error:),(IMP)ReadOptions);
    Replace(NSBundle.class,@selector(URLForResource:withExtension:),(IMP)Resource2);
    Replace(NSBundle.class,@selector(URLForResource:withExtension:subdirectory:),(IMP)Resource3);
    Replace(NSBundle.class,@selector(URLForResource:withExtension:subdirectory:localization:),(IMP)Resource4);
    Replace(object_getClass(NSBundle.class),@selector(URLForResource:withExtension:subdirectory:inBundleWithURL:),(IMP)Resource4);
    PredecessorError = [NSError errorWithDomain:@"FixtureError" code:73 userInfo:nil];
    ReadSource = @"predecessor"; DirectorySource = @[@"jb",@"jblib",@"normal"];
    Configure(defaults,@[@"jailbreak_paths",@"url_schemes"]);
    CHECK(CanOpen(app,[NSURL URLWithString:@"cydia://fixture"],boolABI));
    BOOL directory = NO;
    CHECK([manager fileExistsAtPath:@"/var/jb" isDirectory:&directory] && directory);
    CSClientGuardWithCheckScope(^{
        BOOL isDirectory = YES;
        NSUInteger before = Calls;
        CHECK(![manager fileExistsAtPath:@"/var/jb"]);
        CHECK(![manager fileExistsAtPath:@"/private/var/jb/x" isDirectory:&isDirectory] && !isDirectory);
        CHECK(![manager fileExistsAtPath:@"/var/jb" isDirectory:NULL]);
        CHECK(Calls == before);
        CHECK([manager fileExistsAtPath:@"/var/jb-safe"]);
        CHECK(!CanOpen(app,[NSURL URLWithString:@"CyDiA://fixture"],boolABI));
        CHECK(CanOpen(app,[NSURL URLWithString:@"https://example.invalid"],boolABI));
        NSError *error = PredecessorError;
        CHECK([manager contentsOfDirectoryAtPath:@"/var/jb" error:&error] == nil);
        CHECK([error.domain isEqual:NSCocoaErrorDomain] && error.code == NSFileReadNoSuchFileError);
        error = nil;
        CHECK([[manager contentsOfDirectoryAtPath:@"/var" error:&error] isEqual:@[@"jblib",@"normal"]]);
        CHECK(error == PredecessorError);
        CHECK([[manager subpathsAtPath:@"/var"] isEqual:@[@"jblib",@"normal"]]);
        CHECK([[manager subpathsOfDirectoryAtPath:@"/var" error:NULL] isEqual:@[@"jblib",@"normal"]]);
        DirectorySource = @[@"jb",@42,@"normal"];
        CHECK([manager contentsOfDirectoryAtPath:@"/var" error:NULL] == DirectorySource);
        DirectorySource = @"unknown-result";
        CHECK([manager contentsOfDirectoryAtPath:@"/var" error:NULL] == DirectorySource);
        DirectorySource = @[[NSURL fileURLWithPath:@"/Applications/Cydia.app"],[NSURL fileURLWithPath:@"/Applications/Safe.app"]];
        NSArray *keys = @[NSURLIsDirectoryKey];
        NSArray *urls = [manager contentsOfDirectoryAtURL:[NSURL fileURLWithPath:@"/Applications"] includingPropertiesForKeys:keys options:17 error:&error];
        CHECK([urls isEqual:@[[NSURL fileURLWithPath:@"/Applications/Safe.app"]]]);
        CHECK(LastKeys == keys && LastOptions == 17 && error == PredecessorError);
        CHECK([NSString stringWithContentsOfFile:@"/usr/bin/ssh" encoding:4 error:&error] == nil);
        CHECK(error.code == NSFileReadNoSuchFileError && [error.userInfo[NSFilePathErrorKey] isEqual:@"/usr/bin/ssh"]);
        NSURL *restrictedURL = [NSURL fileURLWithPath:@"/var/jb/a"];
        CHECK([NSString stringWithContentsOfURL:restrictedURL encoding:4 error:&error] == nil);
        CHECK([error.userInfo[NSURLErrorKey] isEqual:restrictedURL]);
        for (Class cls in @[NSDictionary.class,NSData.class]) {
            SEL file = cls == NSData.class ? @selector(dataWithContentsOfFile:) : @selector(dictionaryWithContentsOfFile:);
            SEL url = cls == NSData.class ? @selector(dataWithContentsOfURL:) : @selector(dictionaryWithContentsOfURL:);
            CHECK(Send1(cls,file,@"/var/jb/a") == nil);
            CHECK(Send1(cls,url,restrictedURL) == nil);
            CHECK(Send1(cls,file,@"/safe") == ReadSource);
        }
        CHECK([NSDictionary dictionaryWithContentsOfURL:restrictedURL error:&error] == nil);
        CHECK([NSData dataWithContentsOfFile:@"/var/jb/a" options:3 error:&error] == nil);
        CHECK([NSData dataWithContentsOfURL:restrictedURL options:3 error:&error] == nil);
        CHECK([NSString stringWithContentsOfURL:[NSURL URLWithString:@"https://example.invalid/var/jb"] encoding:4 error:&error] == ReadSource);
        CHECK(error == PredecessorError);
        CHECK([NSData dataWithContentsOfFile:@"/safe" options:0x1234 error:&error] == ReadSource && LastOptions == 0x1234);
        ThrowOriginal = YES;
        BOOL caught = NO;
        @try { [manager contentsOfDirectoryAtPath:@"/safe" error:NULL]; }
        @catch (NSException *exception) { caught = [exception.name isEqual:@"FileOriginalFixture"]; }
        ThrowOriginal = NO; CHECK(caught);

        FileEnumeratorFixture *source = NewEnumerator(@[@"jb",@"safe",@"end"]);
        NSDirectoryEnumerator *enumerator = [manager enumeratorAtPath:@"/var"];
        CHECK(source.nextCalls == 0);
        CHECK([[enumerator nextObject] isEqual:@"safe"] && source.nextCalls == 2 && source.skips == 1);
        CHECK(enumerator.level == 7 && [enumerator.fileAttributes isEqual:@{@"file":@1}]);
        CHECK([enumerator.directoryAttributes isEqual:@{@"directory":@1}]);
        [enumerator skipDescendants]; CHECK(source.skips == 2);
        CHECK([[enumerator nextObject] isEqual:@"end"]);
        source = NewEnumerator(@[@"safe",@"jb",@"end"]);
        enumerator = [manager enumeratorAtPath:@"/var"];
        NSMutableArray *collected = [NSMutableArray array];
        for (id item in enumerator) { [collected addObject:item]; if (collected.count == 1) CHECK(source.nextCalls == 1); }
        CHECK([collected isEqual:@[@"safe",@"end"]]);
        source = NewEnumerator(@[[NSURL fileURLWithPath:@"/var/jb"],[NSURL fileURLWithPath:@"/var/safe"]]);
        enumerator = [manager enumeratorAtURL:[NSURL fileURLWithPath:@"/var"] includingPropertiesForKeys:keys options:4 errorHandler:nil];
        CHECK(source.nextCalls == 0 && [[[enumerator nextObject] path] isEqual:@"/var/safe"]);
        CHECK(LastKeys == keys && LastOptions == 4);
        source = NewEnumerator(@[@42,@"safe"]);
        enumerator = [manager enumeratorAtPath:@"/var"];
        CHECK([[enumerator nextObject] isEqual:@42]);
        CSClientGuardWithoutOverrides(^{
            CHECK([manager fileExistsAtPath:@"/var/jb"]);
            CHECK(CanOpen(app,[NSURL URLWithString:@"cydia://fixture"],boolABI));
        });
    });
    CheckRestrictedURLRoot(manager,defaults);
    // A lazy enumerator never retains scope across the caller's boundaries.
    __block NSDirectoryEnumerator *retained;
    NewEnumerator(@[@"jb",@"safe"]);
    CSClientGuardWithCheckScope(^{ retained = [manager enumeratorAtPath:@"/var"]; });
    CHECK([[retained nextObject] isEqual:@"jb"]);
    CSClientGuardSetSetting(CSClientGuardScopedKey,NO); CSClientGuardRefresh();
    CHECK([manager fileExistsAtPath:@"/var/jb"]);
    CHECK(CanOpen(app,[NSURL URLWithString:@"cydia://fixture"],boolABI));
    CSClientGuardWithCheckScope(^{ CHECK(![manager fileExistsAtPath:@"/var/jb"]); });
    CSClientGuardWithCheckScope(^{
        NewEnumerator(@[@"jb",@"safe"]);
        NSDirectoryEnumerator *enumerator = [manager enumeratorAtPath:@"/var"];
        CSClientGuardSetSetting(CSClientGuardEnabledKey,NO);
        CHECK([manager fileExistsAtPath:@"/var/jb"]);
        CHECK([[enumerator nextObject] isEqual:@"jb"]);
    });

    // Only provisioning resources are overridden. Retired preferences and a
    // leftover siri.plist cannot change Info queries or dictionary reads.
    [defaults setBool:YES forKey:CSClientGuardPreferenceKey(@"bundle_info")];
    Configure(defaults,@[@"provision_path",@"provision_read",@"frameworks"]);
    ReadSource = [NSURL fileURLWithPath:@"/fixture-original"];
    CSClientGuardWithCheckScope(^{
        CHECK([host URLForResource:@"embedded" withExtension:@"mobileprovision"] == nil);
        CHECK([host URLForResource:@"embedded.mobileprovision" withExtension:nil subdirectory:nil] == nil);
        CHECK([host URLForResource:@"embedded" withExtension:@"mobileprovision" subdirectory:@"nested"] == ReadSource);
        CHECK([host URLForResource:@"embeddedevil" withExtension:@"mobileprovision"] == ReadSource);
        CHECK([other URLForResource:@"embedded" withExtension:@"mobileprovision"] == ReadSource);
        CHECK([host URLForResource:@"embedded" withExtension:@"mobileprovision" subdirectory:nil localization:@"en"] == ReadSource);
        CHECK([NSBundle URLForResource:@"embedded" withExtension:@"mobileprovision" subdirectory:nil inBundleWithURL:[NSURL fileURLWithPath:hostPath]] == nil);
        CHECK([host URLForResource:@"Info" withExtension:@"plist"] == ReadSource);
        CHECK([host URLForResource:@"Info.plist" withExtension:nil subdirectory:nil] == ReadSource);
        CHECK([host URLForResource:@"Info" withExtension:@"plist" subdirectory:nil localization:nil] == ReadSource);
        CHECK([NSBundle URLForResource:@"Info" withExtension:@"plist" subdirectory:nil inBundleWithURL:[NSURL fileURLWithPath:hostPath]] == ReadSource);
        CHECK([NSDictionary dictionaryWithContentsOfFile:[hostPath stringByAppendingPathComponent:@"Info.plist"]] == ReadSource);
        CHECK([other URLForResource:@"Info" withExtension:@"plist"] == ReadSource);
        CHECK([manager contentsOfDirectoryAtPath:[hostPath stringByAppendingPathComponent:@"Frameworks"] error:NULL].count == 0);
        CHECK([NSString stringWithContentsOfFile:[hostPath stringByAppendingPathComponent:@"embedded.mobileprovision"] encoding:4 error:NULL] == nil);
        CHECK([NSData dataWithContentsOfFile:[hostPath stringByAppendingPathComponent:@"embedded.mobileprovision"]] == ReadSource);
    });
    CSClientGuardRefresh();
    CSClientGuardWithCheckScope(^{
        CHECK([host URLForResource:@"Info" withExtension:@"plist"] == ReadSource);
        CHECK([NSDictionary dictionaryWithContentsOfFile:[hostPath stringByAppendingPathComponent:@"Info.plist"]] == ReadSource);
    });
    [defaults removePersistentDomainForName:suite];
    CSClientGuardWithoutOverrides(^{ CHECK([manager removeItemAtPath:root error:NULL]); });
    printf("ClientGuardFileTests passed (%lu assertions, %s BOOL)\n",(unsigned long)Assertions,boolABI ? "B" : "c");
    return 0;
} }
