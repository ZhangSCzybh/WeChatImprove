#import "CSClientGuardPathPolicy.h"

NSArray<NSDictionary *> *CSClientGuardRestrictedPathRules(void) {
    static NSArray *rules;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // SecretFriend e4d08fc0…; ev_5ecc29d8dbc0fbbaf94c2222a3ac1315eb77b937a72d232e2467d741c69b73c9.
        NSArray *directories = @[@"/Applications/Cydia.app", @"/Applications/Sileo.app",
            @"/Applications/Zebra.app", @"/Applications/TrollStore.app", @"/Applications/Unc0ver.app",
            @"/var/jb", @"/private/preboot", @"/var/stash", @"/Library/MobileSubstrate",
            @"/usr/lib/TweakInject", @"/Library/PreferenceBundles", @"/etc/apt", @"/etc/apk",
            @"/var/lib/dpkg", @"/var/lib/apt", @"/var/cache/apt"];
        NSArray *files = @[@"/usr/lib/libsubstrate.dylib", @"/usr/lib/libsubstitute.dylib",
            @"/usr/lib/libhooker.dylib", @"/usr/lib/libellekit.dylib", @"/usr/libexec/cydia",
            @"/usr/sbin/sshd", @"/usr/bin/ssh", @"/usr/sbin/frida-server", @"/usr/lib/libcycript.dylib"];
        NSMutableArray *result = [NSMutableArray arrayWithCapacity:25];
        for (NSString *path in directories) [result addObject:@{@"path":path, @"directory":@YES}];
        for (NSString *path in files) [result addObject:@{@"path":path, @"directory":@NO}];
        rules = [result copy];
    });
    return rules;
}

NSString *CSClientGuardNormalizedPath(id path) {
    if (![path isKindOfClass:NSString.class] || ![path hasPrefix:@"/"] || [path rangeOfString:@"\0"].location != NSNotFound)
        return nil;
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (NSString *part in [path componentsSeparatedByString:@"/"]) {
        if (!part.length || [part isEqualToString:@"."]) continue;
        if ([part isEqualToString:@".."]) { if (parts.count) [parts removeLastObject]; }
        else [parts addObject:part];
    }
    // iOS exposes these same roots through /private. Do not resolve arbitrary symlinks.
    if (parts.count > 1 && [parts[0] isEqualToString:@"private"] &&
        [@[@"var", @"etc", @"tmp"] containsObject:parts[1]]) [parts removeObjectAtIndex:0];
    return [@"/" stringByAppendingString:[parts componentsJoinedByString:@"/"]];
}

NSString *CSClientGuardFileURLPath(id url) {
    if (![url isKindOfClass:NSURL.class] || ![url isFileURL]) return nil;
    // Remote file authorities retain their native behavior.
    NSString *host = [url host];
    if (host.length && [host caseInsensitiveCompare:@"localhost"] != NSOrderedSame) return nil;
    return CSClientGuardNormalizedPath([url path]);
}

BOOL CSClientGuardIsRestrictedPath(id path) {
    NSString *normalized = CSClientGuardNormalizedPath(path);
    if (!normalized) return NO;
    for (NSDictionary *rule in CSClientGuardRestrictedPathRules()) {
        NSString *root = rule[@"path"];
        if ([normalized isEqualToString:root]) return YES;
        if ([rule[@"directory"] boolValue] && normalized.length > root.length &&
            [normalized hasPrefix:root] && [normalized characterAtIndex:root.length] == '/') return YES;
    }
    return NO;
}

BOOL CSClientGuardIsRestrictedChild(id directory, id item, BOOL URLItems) {
    NSString *root = CSClientGuardNormalizedPath(directory);
    if (!root) return NO;
    NSString *candidate;
    if (URLItems) candidate = CSClientGuardFileURLPath(item);
    else {
        if (![item isKindOfClass:NSString.class] || [item hasPrefix:@"/"]) return NO;
        candidate = CSClientGuardNormalizedPath([root stringByAppendingPathComponent:item]);
    }
    // Only native relative descendants participate; malformed ../ values pass through.
    NSString *prefix = [root isEqualToString:@"/"] ? @"/" : [root stringByAppendingString:@"/"];
    return [candidate hasPrefix:prefix] && CSClientGuardIsRestrictedPath(candidate);
}

NSArray<NSString *> *CSClientGuardRestrictedSchemes(void) {
    return @[@"cydia", @"sileo", @"zbra", @"zebra", @"filza", @"undecimus", @"unc0ver",
        @"taurine", @"dopamine", @"palera1n", @"xina", @"jailbreak", @"substrate", @"trollstore"];
}

BOOL CSClientGuardIsRestrictedScheme(id url) {
    return [url isKindOfClass:NSURL.class] &&
        [CSClientGuardRestrictedSchemes() containsObject:[[url scheme] lowercaseString]];
}
