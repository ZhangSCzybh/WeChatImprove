#import <Foundation/Foundation.h>

#define CSVideoParseSettingsPreferenceKey @"com.wechat.enhance.video_parse.settings"

static NSString *const CSVideoParseDefaultID = @"default";
static NSString *const CSVideoParseDefaultQuality = @"origin";
static NSString *const CSVideoParseCustomDefaultQuality = @"standard";

static inline NSString *CSParseString(id value) {
    return [value isKindOfClass:NSString.class] ? value : @"";
}

static inline NSDictionary *CSParseDictionary(id value) {
    return [value isKindOfClass:NSDictionary.class] ? value : nil;
}

static inline NSArray *CSParseArray(id value) {
    return [value isKindOfClass:NSArray.class] ? value : @[];
}

static inline NSString *CSParseTrim(id value) {
    return [CSParseString(value) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static inline BOOL CSParseValidQuality(NSString *value) {
    return [@[@"standard", @"1080", @"origin"] containsObject:value];
}

static inline NSURLComponents *CSParseURLComponents(NSString *address, BOOL requireHTTPS) {
    if (!address.length || address.length > 16384) return nil;
    NSURLComponents *parts = [NSURLComponents componentsWithString:address];
    NSString *scheme = parts.scheme.lowercaseString;
    BOOL supportedScheme = [scheme isEqualToString:@"https"] || (!requireHTTPS && [scheme isEqualToString:@"http"]);
    if (!supportedScheme || !parts.host.length ||
        parts.user || parts.password || (parts.port && (parts.port.integerValue < 1 || parts.port.integerValue > 65535))) return nil;
    return parts.URL ? parts : nil;
}

static inline BOOL CSParseValidDomain(NSString *domain) {
    static NSRegularExpression *pattern;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        pattern = [NSRegularExpression regularExpressionWithPattern:@"\\A[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+\\z" options:0 error:NULL];
    });
    return domain.length <= 253 && [pattern numberOfMatchesInString:domain options:0 range:NSMakeRange(0, domain.length)] == 1;
}

static inline NSDictionary *CSParseNormalizeProfile(NSDictionary *profile) {
    NSString *identifier = CSParseTrim(profile[@"id"]);
    NSString *name = CSParseTrim(profile[@"name"]);
    NSString *endpoint = CSParseTrim(profile[@"endpoint"]);
    NSString *quality = CSParseTrim(profile[@"quality"]);
    NSURLComponents *endpointParts = CSParseURLComponents(endpoint, YES);
    if (!identifier.length || [identifier isEqualToString:CSVideoParseDefaultID] || !name.length ||
        !endpointParts || endpointParts.fragment || (quality.length && !CSParseValidQuality(quality))) return nil;

    NSMutableOrderedSet<NSString *> *domains = [NSMutableOrderedSet orderedSet];
    for (id entry in CSParseArray(profile[@"domains"])) {
        NSString *domain = CSParseTrim(entry).lowercaseString;
        if (!CSParseValidDomain(domain)) return nil;
        [domains addObject:domain];
    }
    if (!domains.count) return nil;
    return @{@"id": identifier, @"name": name, @"endpoint": endpoint, @"domains": domains.array,
        @"quality": quality.length ? quality : CSVideoParseCustomDefaultQuality};
}

static inline NSDictionary *CSParseNormalizeSettings(NSDictionary *settings, BOOL strict) {
    if (strict && (!settings || (settings[@"profiles"] && ![settings[@"profiles"] isKindOfClass:NSArray.class]) ||
        (settings[@"defaultQuality"] && ![settings[@"defaultQuality"] isKindOfClass:NSString.class]))) return nil;
    NSMutableArray<NSDictionary *> *profiles = [NSMutableArray array];
    NSMutableSet<NSString *> *identifiers = [NSMutableSet setWithObject:CSVideoParseDefaultID];
    for (id entry in CSParseArray(settings[@"profiles"])) {
        NSDictionary *profile = CSParseNormalizeProfile(CSParseDictionary(entry));
        if (!profile || [identifiers containsObject:profile[@"id"]]) {
            if (strict) return nil;
            continue;
        }
        [profiles addObject:profile];
        [identifiers addObject:profile[@"id"]];
    }
    NSString *activeID = CSParseTrim(settings[@"activeID"]);
    if (![identifiers containsObject:activeID]) activeID = CSVideoParseDefaultID;
    NSString *quality = CSParseTrim(settings[@"defaultQuality"]);
    if (strict && quality.length && !CSParseValidQuality(quality)) return nil;
    if (![quality isEqualToString:@"1080"]) quality = CSVideoParseDefaultQuality;
    id automatic = settings[@"automatic"];
    id menu = settings[@"menu"];
    return @{@"automatic": @([automatic isKindOfClass:NSNumber.class] && [automatic boolValue]),
        @"menu": @([menu isKindOfClass:NSNumber.class] && [menu boolValue]), @"profiles": [profiles copy],
        @"activeID": activeID, @"defaultQuality": quality};
}
