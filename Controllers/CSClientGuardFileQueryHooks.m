#import "CSClientGuard.h"
#import "CSClientGuardPathPolicy.h"
#import "CSClientGuardInterfaceRegistry.h"

// Foundation declarations in the iOS SDK provide the object/NSUInteger ABI.
// UIKit is deliberately runtime-only so the same hooks are verified on macOS.
static NSString *const CSFileEvidence = @"ev_5ecc29d8dbc0fbbaf94c2222a3ac1315eb77b937a72d232e2467d741c69b73c9";

static NSDictionary *CSFileInterface(NSString *identity, CSClientGuardCapability capability, NSArray *encodings) {
    return @{@"identity":identity, @"capability":@(capability), @"encodings":encodings, @"evidence":CSFileEvidence};
}

NSArray<NSDictionary *> *CSClientGuardFileInterfaces(void) {
    return @[
        CSFileInterface(@"-[NSFileManager fileExistsAtPath:]", CSClientGuardJailbreakPaths, @[@"B@:@", @"c@:@"]),
        CSFileInterface(@"-[NSFileManager fileExistsAtPath:isDirectory:]", CSClientGuardJailbreakPaths, @[@"B@:@^B", @"c@:@^c"]),
        CSFileInterface(@"-[NSFileManager contentsOfDirectoryAtPath:error:]", CSClientGuardJailbreakPaths | CSClientGuardFrameworks, @[@"@@:@^@"]),
        CSFileInterface(@"-[NSFileManager contentsOfDirectoryAtURL:includingPropertiesForKeys:options:error:]", CSClientGuardJailbreakPaths, @[@"@@:@@Q^@"]),
        CSFileInterface(@"-[NSFileManager subpathsAtPath:]", CSClientGuardJailbreakPaths, @[@"@@:@"]),
        CSFileInterface(@"-[NSFileManager subpathsOfDirectoryAtPath:error:]", CSClientGuardJailbreakPaths, @[@"@@:@^@"]),
        CSFileInterface(@"-[NSFileManager enumeratorAtPath:]", CSClientGuardJailbreakPaths, @[@"@@:@"]),
        CSFileInterface(@"-[NSFileManager enumeratorAtURL:includingPropertiesForKeys:options:errorHandler:]", CSClientGuardJailbreakPaths, @[@"@@:@@Q@?"]),
        CSFileInterface(@"+[NSString stringWithContentsOfFile:encoding:error:]", CSClientGuardJailbreakPaths | CSClientGuardProvisionRead, @[@"@@:@Q^@"]),
        CSFileInterface(@"+[NSString stringWithContentsOfURL:encoding:error:]", CSClientGuardJailbreakPaths, @[@"@@:@Q^@"]),
        CSFileInterface(@"+[NSDictionary dictionaryWithContentsOfFile:]", CSClientGuardJailbreakPaths, @[@"@@:@"]),
        CSFileInterface(@"+[NSDictionary dictionaryWithContentsOfURL:]", CSClientGuardJailbreakPaths, @[@"@@:@"]),
        CSFileInterface(@"+[NSDictionary dictionaryWithContentsOfURL:error:]", CSClientGuardJailbreakPaths, @[@"@@:@^@"]),
        CSFileInterface(@"+[NSData dataWithContentsOfFile:]", CSClientGuardJailbreakPaths, @[@"@@:@"]),
        CSFileInterface(@"+[NSData dataWithContentsOfFile:options:error:]", CSClientGuardJailbreakPaths, @[@"@@:@Q^@"]),
        CSFileInterface(@"+[NSData dataWithContentsOfURL:]", CSClientGuardJailbreakPaths, @[@"@@:@"]),
        CSFileInterface(@"+[NSData dataWithContentsOfURL:options:error:]", CSClientGuardJailbreakPaths, @[@"@@:@Q^@"]),
        CSFileInterface(@"-[NSBundle URLForResource:withExtension:]", CSClientGuardProvisionPath, @[@"@@:@@"]),
        CSFileInterface(@"-[NSBundle URLForResource:withExtension:subdirectory:]", CSClientGuardProvisionPath, @[@"@@:@@@"]),
        CSFileInterface(@"-[NSBundle URLForResource:withExtension:subdirectory:localization:]", CSClientGuardProvisionPath, @[@"@@:@@@@"]),
        CSFileInterface(@"+[NSBundle URLForResource:withExtension:subdirectory:inBundleWithURL:]", CSClientGuardProvisionPath, @[@"@@:@@@@"]),
        CSFileInterface(@"-[UIApplication canOpenURL:]", CSClientGuardURLSchemes, @[@"B@:@", @"c@:@"])
    ];
}

static BOOL CSHostFile(id value, NSString *suffix) {
    if (![value isKindOfClass:NSString.class]) return NO;
    NSString *host = CSClientGuardHostBundlePath();
    return host.length && [value isEqualToString:[host stringByAppendingString:suffix]];
}

static void CSMissingFile(NSError *__autoreleasing *error, id input) {
    if (!error) return;
    NSDictionary *info;
    if ([input isKindOfClass:NSURL.class]) info = @{NSURLErrorKey:input, NSFilePathErrorKey:[input path] ?: @""};
    else if ([input isKindOfClass:NSString.class]) info = @{NSFilePathErrorKey:input};
    else info = @{};
    *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadNoSuchFileError userInfo:info];
}

static NSString *CSInputPath(id input, BOOL URLInput) {
    return URLInput ? CSClientGuardFileURLPath(input) : CSClientGuardNormalizedPath(input);
}

static BOOL CSBlockPath(id input, BOOL URLInput, NSError *__autoreleasing *error) {
    if (!CSClientGuardIsRestrictedPath(CSInputPath(input, URLInput)) ||
        !CSClientGuardEvaluateCall(CSClientGuardJailbreakPaths, YES)) return NO;
    CSMissingFile(error, input);
    CSClientGuardRecordOutcome(CSClientGuardJailbreakPaths, CSClientGuardCallApplied);
    return YES;
}

static id CSFilterDirectoryResult(id result, NSString *root, BOOL URLItems) {
    if (!root || !CSClientGuardEvaluateCall(CSClientGuardJailbreakPaths, YES)) return result;
    if (!result) {
        CSClientGuardRecordOutcome(CSClientGuardJailbreakPaths, CSClientGuardCallUnmatchedQuery); return result;
    }
    if (![result isKindOfClass:NSArray.class]) {
        CSClientGuardRecordOutcome(CSClientGuardJailbreakPaths, CSClientGuardCallUnexpectedValue); return result;
    }
    @try {
        // Validate the entire native contract before filtering any element.
        for (id item in result) if (![item isKindOfClass:URLItems ? NSURL.class : NSString.class]) {
            CSClientGuardRecordOutcome(CSClientGuardJailbreakPaths, CSClientGuardCallUnexpectedValue); return result;
        }
        NSMutableArray *kept = [NSMutableArray arrayWithCapacity:[result count]];
        for (id item in result) if (!CSClientGuardIsRestrictedChild(root, item, URLItems)) [kept addObject:item];
        BOOL changed = kept.count != [result count];
        CSClientGuardRecordOutcome(CSClientGuardJailbreakPaths,
            changed ? CSClientGuardCallApplied : CSClientGuardCallUnmatchedQuery);
        return changed ? [kept copy] : result;
    } @catch (__unused NSException *exception) {
        CSClientGuardRecordOutcome(CSClientGuardJailbreakPaths, CSClientGuardCallUnexpectedValue); return result;
    }
}

@interface CSClientGuardDirectoryEnumerator : NSDirectoryEnumerator
@property(nonatomic, strong) NSDirectoryEnumerator *source;
@property(nonatomic, copy) NSString *root;
@property(nonatomic) BOOL URLItems;
@property(nonatomic, strong) NSURL *restrictedRootURL;
@property(nonatomic, copy) BOOL (^rootErrorHandler)(NSURL *, NSError *);
@property(nonatomic) BOOL notifiedRestrictedRoot;
@end

@implementation CSClientGuardDirectoryEnumerator
- (id)nextObject {
    if (self.restrictedRootURL) {
        // URL enumerators report an unavailable root lazily, on consumption.
        // Creation still belongs to Foundation, and a later scope exit, bypass
        // or disabled policy delegates to the unconsumed predecessor.
        if (!CSClientGuardEvaluateCall(CSClientGuardJailbreakPaths, YES)) return [self.source nextObject];
        CSClientGuardRecordOutcome(CSClientGuardJailbreakPaths, CSClientGuardCallApplied);
        if (!self.notifiedRestrictedRoot) {
            // Publish the terminal notification state before calling user code:
            // re-entry or a thrown exception must not retry this notification.
            self.notifiedRestrictedRoot = YES;
            if (self.rootErrorHandler) {
                NSError *error;
                CSMissingFile(&error, self.restrictedRootURL);
                // YES asks to continue after an error; a missing root has no
                // subsequent entries, so both handler decisions end this query.
                (void)self.rootErrorHandler(self.restrictedRootURL, error);
            }
        }
        return nil;
    }
    while (YES) {
        id item = [self.source nextObject];
        if (!item || !CSClientGuardIsRestrictedChild(self.root, item, self.URLItems) ||
            !CSClientGuardEvaluateCall(CSClientGuardJailbreakPaths, YES)) return item;
        // Prune only the current hidden subtree. Never pre-consume the enumerator.
        [self.source skipDescendants];
        CSClientGuardRecordOutcome(CSClientGuardJailbreakPaths, CSClientGuardCallApplied);
    }
}
- (NSDictionary *)fileAttributes { return self.source.fileAttributes; }
- (NSDictionary *)directoryAttributes { return self.source.directoryAttributes; }
- (NSUInteger)level { return self.source.level; }
- (BOOL)isEnumeratingDirectoryPostOrder { return self.source.isEnumeratingDirectoryPostOrder; }
- (void)skipDescendants { [self.source skipDescendants]; }
- (void)skipDescendents { [self.source skipDescendants]; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id __unsafe_unretained [])buffer count:(NSUInteger)length {
    state->mutationsPtr = &state->extra[0];
    NSUInteger count = 0;
    // One item per batch preserves skipDescendants semantics in fast enumeration.
    if (length) { id item = [self nextObject]; if (item) buffer[count++] = item; }
    state->itemsPtr = buffer;
    state->state += count;
    return count;
}
@end

static id CSWrapEnumerator(id result, NSString *root, BOOL URLItems, NSURL *restrictedRootURL,
    BOOL (^errorHandler)(NSURL *, NSError *)) {
    if (!root || !CSClientGuardShouldApply(CSClientGuardJailbreakPaths, YES)) return result;
    if (![result isKindOfClass:NSDirectoryEnumerator.class]) return result;
    CSClientGuardDirectoryEnumerator *wrapper = [CSClientGuardDirectoryEnumerator new];
    wrapper.source = result; wrapper.root = root; wrapper.URLItems = URLItems;
    wrapper.restrictedRootURL = restrictedRootURL; wrapper.rootErrorHandler = errorHandler;
    return wrapper;
}

static void CSInstallFileExists(void) {
    SEL simple = @selector(fileExistsAtPath:);
    __block IMP first = NULL;
    IMP replacement = imp_implementationWithBlock(^BOOL(id manager, id path) {
        if (CSBlockPath(path, NO, NULL)) return NO;
        return ((BOOL (*)(id, SEL, id))first)(manager, simple, path);
    });
    CSClientGuardInstallRegisteredHook(@"-[NSFileManager fileExistsAtPath:]", replacement, &first);
    SEL detailed = @selector(fileExistsAtPath:isDirectory:);
    __block IMP second = NULL;
    replacement = imp_implementationWithBlock(^BOOL(id manager, id path, BOOL *directory) {
        if (CSBlockPath(path, NO, NULL)) { if (directory) *directory = NO; return NO; }
        return ((BOOL (*)(id, SEL, id, BOOL *))second)(manager, detailed, path, directory);
    });
    CSClientGuardInstallRegisteredHook(@"-[NSFileManager fileExistsAtPath:isDirectory:]", replacement, &second);
}

static void CSInstallDirectoryPath(void) {
    SEL selector = @selector(contentsOfDirectoryAtPath:error:);
    __block IMP original = NULL;
    IMP replacement = imp_implementationWithBlock(^id(id manager, id path, NSError *__autoreleasing *error) {
        if (CSHostFile(path, @"/Frameworks") && CSClientGuardEvaluateCall(CSClientGuardFrameworks, YES)) {
            if (error) *error = nil;
            CSClientGuardRecordOutcome(CSClientGuardFrameworks, CSClientGuardCallApplied); return @[];
        }
        if (CSBlockPath(path, NO, error)) return nil;
        id result = ((id (*)(id, SEL, id, NSError *__autoreleasing *))original)(manager, selector, path, error);
        return CSFilterDirectoryResult(result, CSInputPath(path, NO), NO);
    });
    CSClientGuardInstallRegisteredHook(@"-[NSFileManager contentsOfDirectoryAtPath:error:]", replacement, &original);
}

static void CSInstallDirectoryURL(void) {
    SEL selector = @selector(contentsOfDirectoryAtURL:includingPropertiesForKeys:options:error:);
    __block IMP original = NULL;
    IMP replacement = imp_implementationWithBlock(^id(id manager, id url, id keys, NSUInteger options, NSError *__autoreleasing *error) {
        if (CSBlockPath(url, YES, error)) return nil;
        id result = ((id (*)(id, SEL, id, id, NSUInteger, NSError *__autoreleasing *))original)(manager, selector, url, keys, options, error);
        return CSFilterDirectoryResult(result, CSInputPath(url, YES), YES);
    });
    CSClientGuardInstallRegisteredHook(@"-[NSFileManager contentsOfDirectoryAtURL:includingPropertiesForKeys:options:error:]", replacement, &original);
}

static void CSInstallSubpaths(BOOL withError) {
    SEL selector = NSSelectorFromString(withError ? @"subpathsOfDirectoryAtPath:error:" : @"subpathsAtPath:");
    __block IMP original = NULL;
    IMP replacement;
    if (withError) replacement = imp_implementationWithBlock(^id(id manager, id path, NSError *__autoreleasing *error) {
        if (CSBlockPath(path, NO, error)) return nil;
        id result = ((id (*)(id, SEL, id, NSError *__autoreleasing *))original)(manager, selector, path, error);
        return CSFilterDirectoryResult(result, CSInputPath(path, NO), NO);
    });
    else replacement = imp_implementationWithBlock(^id(id manager, id path) {
        if (CSBlockPath(path, NO, NULL)) return nil;
        id result = ((id (*)(id, SEL, id))original)(manager, selector, path);
        return CSFilterDirectoryResult(result, CSInputPath(path, NO), NO);
    });
    CSClientGuardInstallRegisteredHook(withError ? @"-[NSFileManager subpathsOfDirectoryAtPath:error:]" :
        @"-[NSFileManager subpathsAtPath:]", replacement, &original);
}

static void CSInstallEnumerators(void) {
    SEL pathSelector = @selector(enumeratorAtPath:);
    __block IMP pathOriginal = NULL;
    IMP replacement = imp_implementationWithBlock(^id(id manager, id path) {
        if (CSBlockPath(path, NO, NULL)) return nil;
        id result = ((id (*)(id, SEL, id))pathOriginal)(manager, pathSelector, path);
        return CSWrapEnumerator(result, CSInputPath(path, NO), NO, nil, nil);
    });
    CSClientGuardInstallRegisteredHook(@"-[NSFileManager enumeratorAtPath:]", replacement, &pathOriginal);
    SEL urlSelector = @selector(enumeratorAtURL:includingPropertiesForKeys:options:errorHandler:);
    __block IMP urlOriginal = NULL;
    replacement = imp_implementationWithBlock(^id(id manager, id url, id keys, NSUInteger options, BOOL (^handler)(NSURL *, NSError *)) {
        id result = ((id (*)(id, SEL, id, id, NSUInteger, id))urlOriginal)(manager, urlSelector, url, keys, options, handler);
        NSString *root = CSInputPath(url, YES);
        NSURL *restrictedRootURL = CSClientGuardIsRestrictedPath(root) ? url : nil;
        return CSWrapEnumerator(result, root, YES, restrictedRootURL, handler);
    });
    CSClientGuardInstallRegisteredHook(@"-[NSFileManager enumeratorAtURL:includingPropertiesForKeys:options:errorHandler:]", replacement, &urlOriginal);
}

static void CSInstallStringRead(BOOL URLInput) {
    SEL selector = NSSelectorFromString(URLInput ? @"stringWithContentsOfURL:encoding:error:" : @"stringWithContentsOfFile:encoding:error:");
    __block IMP original = NULL;
    IMP replacement = imp_implementationWithBlock(^id(id cls, id input, NSUInteger encoding, NSError *__autoreleasing *error) {
        if (!URLInput && CSHostFile(input, @"/embedded.mobileprovision") && CSClientGuardEvaluateCall(CSClientGuardProvisionRead, YES)) {
            CSMissingFile(error, input);
            CSClientGuardRecordOutcome(CSClientGuardProvisionRead, CSClientGuardCallApplied); return nil;
        }
        if (CSBlockPath(input, URLInput, error)) return nil;
        return ((id (*)(id, SEL, id, NSUInteger, NSError *__autoreleasing *))original)(cls, selector, input, encoding, error);
    });
    CSClientGuardInstallRegisteredHook(URLInput ? @"+[NSString stringWithContentsOfURL:encoding:error:]" :
        @"+[NSString stringWithContentsOfFile:encoding:error:]", replacement, &original);
}

static void CSInstallObjectRead(NSString *className, NSString *name, BOOL URLInput, BOOL withError, BOOL options) {
    SEL selector = NSSelectorFromString(name);
    NSString *identity = [NSString stringWithFormat:@"+[%@ %@]", className, name];
    __block IMP original = NULL;
    IMP replacement;
    if (options) replacement = imp_implementationWithBlock(^id(id cls, id input, NSUInteger flags, NSError *__autoreleasing *error) {
        if (CSBlockPath(input, URLInput, error)) return nil;
        return ((id (*)(id, SEL, id, NSUInteger, NSError *__autoreleasing *))original)(cls, selector, input, flags, error);
    });
    else if (withError) replacement = imp_implementationWithBlock(^id(id cls, id input, NSError *__autoreleasing *error) {
        if (CSBlockPath(input, URLInput, error)) return nil;
        return ((id (*)(id, SEL, id, NSError *__autoreleasing *))original)(cls, selector, input, error);
    });
    else replacement = imp_implementationWithBlock(^id(id cls, id input) {
        if (CSBlockPath(input, URLInput, NULL)) return nil;
        return ((id (*)(id, SEL, id))original)(cls, selector, input);
    });
    CSClientGuardInstallRegisteredHook(identity, replacement, &original);
}

static BOOL CSResourceMatch(id name, id extension, NSString *base, NSString *type) {
    if (![name isKindOfClass:NSString.class]) return NO;
    if ([name isEqualToString:base] && [extension isKindOfClass:NSString.class] && [extension isEqualToString:type]) return YES;
    return (!extension || ([extension isKindOfClass:NSString.class] && ![extension length])) &&
        [name isEqualToString:[base stringByAppendingPathExtension:type]];
}

static BOOL CSResourceURL(id bundle, id name, id extension, id subdirectory, NSURL **result) {
    if (![bundle isKindOfClass:NSBundle.class] || ![[bundle bundlePath] isEqualToString:CSClientGuardHostBundlePath()] ||
        (subdirectory && (![subdirectory isKindOfClass:NSString.class] || [subdirectory length]))) return NO;
    if (CSResourceMatch(name, extension, @"embedded", @"mobileprovision") && CSClientGuardEvaluateCall(CSClientGuardProvisionPath, YES)) {
        *result = nil; CSClientGuardRecordOutcome(CSClientGuardProvisionPath, CSClientGuardCallApplied); return YES;
    }
    return NO;
}

static void CSInstallBundleURL(NSInteger arity) {
    NSString *name = arity == 2 ? @"URLForResource:withExtension:" : arity == 3 ?
        @"URLForResource:withExtension:subdirectory:" : @"URLForResource:withExtension:subdirectory:localization:";
    SEL selector = NSSelectorFromString(name);
    __block IMP original = NULL;
    IMP replacement;
    if (arity == 2) replacement = imp_implementationWithBlock(^id(id bundle, id resource, id extension) {
        NSURL *result;
        if (CSResourceURL(bundle, resource, extension, nil, &result)) return result;
        return ((id (*)(id, SEL, id, id))original)(bundle, selector, resource, extension);
    });
    else if (arity == 3) replacement = imp_implementationWithBlock(^id(id bundle, id resource, id extension, id directory) {
        NSURL *result;
        if (CSResourceURL(bundle, resource, extension, directory, &result)) return result;
        return ((id (*)(id, SEL, id, id, id))original)(bundle, selector, resource, extension, directory);
    });
    else replacement = imp_implementationWithBlock(^id(id bundle, id resource, id extension, id directory, id localization) {
        // Explicit localized resource searches keep their native semantics.
        NSURL *result;
        if (!localization && CSResourceURL(bundle, resource, extension, directory, &result)) return result;
        return ((id (*)(id, SEL, id, id, id, id))original)(bundle, selector, resource, extension, directory, localization);
    });
    CSClientGuardInstallRegisteredHook([NSString stringWithFormat:@"-[NSBundle %@]", name], replacement, &original);
}

static void CSInstallBundleClassURL(void) {
    SEL selector = @selector(URLForResource:withExtension:subdirectory:inBundleWithURL:);
    __block IMP original = NULL;
    IMP replacement = imp_implementationWithBlock(^id(id cls, id name, id extension, id directory, id bundleURL) {
        NSString *path = CSClientGuardFileURLPath(bundleURL);
        if ([path isEqualToString:CSClientGuardNormalizedPath(CSClientGuardHostBundlePath())]) {
            NSBundle *bundle = [NSBundle bundleWithPath:CSClientGuardHostBundlePath()];
            NSURL *result; if (CSResourceURL(bundle, name, extension, directory, &result)) return result;
        }
        return ((id (*)(id, SEL, id, id, id, id))original)(cls, selector, name, extension, directory, bundleURL);
    });
    CSClientGuardInstallRegisteredHook(@"+[NSBundle URLForResource:withExtension:subdirectory:inBundleWithURL:]", replacement, &original);
}

static void CSInstallCanOpenURL(void) {
    SEL selector = NSSelectorFromString(@"canOpenURL:");
    __block IMP original = NULL;
    IMP replacement = imp_implementationWithBlock(^BOOL(id application, id url) {
        if (CSClientGuardIsRestrictedScheme(url) && CSClientGuardEvaluateCall(CSClientGuardURLSchemes, YES)) {
            CSClientGuardRecordOutcome(CSClientGuardURLSchemes, CSClientGuardCallApplied); return NO;
        }
        return ((BOOL (*)(id, SEL, id))original)(application, selector, url);
    });
    CSClientGuardInstallRegisteredHook(@"-[UIApplication canOpenURL:]", replacement, &original);
}

void CSClientGuardInstallFileHooks(void) {
    BOOL paths = CSClientGuardShouldApply(CSClientGuardJailbreakPaths, NO);
    BOOL frameworks = CSClientGuardShouldApply(CSClientGuardFrameworks, NO);
    BOOL provisionRead = CSClientGuardShouldApply(CSClientGuardProvisionRead, NO);
    BOOL provisionPath = CSClientGuardShouldApply(CSClientGuardProvisionPath, NO);
    if (paths) {
        CSInstallFileExists(); CSInstallDirectoryURL(); CSInstallSubpaths(NO); CSInstallSubpaths(YES); CSInstallEnumerators();
        CSInstallStringRead(YES);
        CSInstallObjectRead(@"NSDictionary", @"dictionaryWithContentsOfURL:", YES, NO, NO);
        CSInstallObjectRead(@"NSDictionary", @"dictionaryWithContentsOfURL:error:", YES, YES, NO);
        CSInstallObjectRead(@"NSData", @"dataWithContentsOfFile:", NO, NO, NO);
        CSInstallObjectRead(@"NSData", @"dataWithContentsOfFile:options:error:", NO, YES, YES);
        CSInstallObjectRead(@"NSData", @"dataWithContentsOfURL:", YES, NO, NO);
        CSInstallObjectRead(@"NSData", @"dataWithContentsOfURL:options:error:", YES, YES, YES);
    }
    if (paths || frameworks) CSInstallDirectoryPath();
    if (paths || provisionRead) CSInstallStringRead(NO);
    if (paths) CSInstallObjectRead(@"NSDictionary", @"dictionaryWithContentsOfFile:", NO, NO, NO);
    if (provisionPath) {
        CSInstallBundleURL(2); CSInstallBundleURL(3); CSInstallBundleURL(4); CSInstallBundleClassURL();
    }
    if (CSClientGuardShouldApply(CSClientGuardURLSchemes, NO)) CSInstallCanOpenURL();
}
