#import "CSCalendarProfile.h"
#import "CSImageReference.h"
#import "CSTimeBook.h"
#import "CSTimeJournalSchema.h"

// Compare the same identity while an old and a migrated preference coexist.
static NSString *PhotoIdentity(id path) {
    if (![path isKindOfClass:NSString.class]) return nil;
    if (![path isAbsolutePath]) return path;
    return CSImageReferenceName(path,CSCalendarImagePathKey,nil,CSImageResourceRoot()) ?: path;
}

@implementation CSCalendarProfile {
    NSUserDefaults *_base;
    NSString *_ownerKey;
    NSDictionary *_profile, *_root;
}

- (instancetype)initWithDefaults:(NSUserDefaults *)defaults account:(NSString *)account tab:(NSString *)tab {
    if ((self = [super init])) {
        _base = defaults;
        _account = [account copy] ?: @"";
        _ownerKey = CSCalendarProfileKey(_account);
        _tab = tab.length ? [tab copy] : CSCalendarDefaultTab;
        [self refresh];
    }
    return self;
}

- (void)refresh {
    NSDictionary *profiles = _ownerKey ? [_base dictionaryForKey:_ownerKey] : nil;
    _profile = [profiles[_tab] isKindOfClass:NSDictionary.class] ? profiles[_tab] : nil;
    _root = [profiles[CSCalendarDefaultTab] isKindOfClass:NSDictionary.class] ? profiles[CSCalendarDefaultTab] : nil;
}

- (BOOL)following {
    return ![_tab isEqual:CSCalendarDefaultTab] && (!_profile || [_profile[CSCalendarFollowKey] boolValue]);
}

- (NSDictionary *)timeMachineConfigForConversation:(NSString *)chat {
    [self refresh];
    if (!chat.length || ![self boolForKey:CSTimeMachineEnabledKey]) return nil;
    NSDictionary *config=[self dictionaryForKey:CSTimeMachineConfigKey];
    return CSTimeMachineConfigValid(config) && [config[@"account"] isEqual:self.account] &&
        [config[@"conversation"] isEqual:chat] ? config : nil;
}

- (BOOL)saveTimeMachineStyle:(NSString *)style conversation:(NSString *)chat {
    NSDictionary *current=[self timeMachineConfigForConversation:chat];
    if (!current || self.following || (style && ![CSTimeStyles() containsObject:style])) return NO;
    NSMutableDictionary *next=current.mutableCopy;
    next[@"style"]=style;
    [next removeObjectForKey:@"rotate"];
    if (![next isEqual:current]) [self setObject:next forKey:CSTimeMachineConfigKey];
    return [[self timeMachineConfigForConversation:chat] isEqual:next];
}

- (void)saveProfile:(NSDictionary *)profile {
    if (!_ownerKey) return;
    NSMutableDictionary *profiles = [[_base dictionaryForKey:_ownerKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    profiles[_tab] = profile;
    [_base setObject:profiles forKey:_ownerKey];
    [self refresh];
}

- (void)setFollowing:(BOOL)following {
    if (!_ownerKey || [_tab isEqual:CSCalendarDefaultTab]) return;
    [self refresh];
    if (self.following == following) return;
    NSMutableDictionary *profile = [_profile mutableCopy];
    if (!profile) {
        // Snapshot once. Switching back to inheritance retains the private settings.
        profile = [_root mutableCopy] ?: [NSMutableDictionary dictionary];
        [profile removeObjectForKey:CSCalendarAlbumKey];
        for (NSString *key in CSCalendarLocalKeys()) profile[key] = [_base objectForKey:key];
        if ([profile[CSTimeMachineEnabledKey] boolValue]) {
            profile[CSWeatherEnabledKey] = @NO;
            profile[CSCalendarEnabledKey] = @NO;
        } else if ([profile[CSWeatherEnabledKey] boolValue]) profile[CSCalendarEnabledKey] = @NO;
    }
    profile[CSCalendarFollowKey] = @(following);
    [self saveProfile:profile];
}

- (BOOL)isPersonal:(NSString *)key {
    return [key isEqual:CSTimeMachineEnabledKey] || [key isEqual:CSTimeMachineConfigKey] || [key isEqual:CSCalendarPhotoKey];
}

- (id)objectForKey:(NSString *)key {
    if (!_base) return [super objectForKey:key];
    BOOL useDefault = [_tab isEqual:CSCalendarDefaultTab] || self.following;
    NSDictionary *current = useDefault ? _root : _profile;
    if ([current[CSTimeMachineEnabledKey] boolValue]) {
        if ([key isEqual:CSCalendarImagePathKey]) return current[CSCalendarPhotoKey];
        if ([key isEqual:CSWeatherEnabledKey] || [key isEqual:CSCalendarEnabledKey]) return @NO;
    }
    if ([self isPersonal:key] || (!useDefault && [CSCalendarLocalKeys() containsObject:key])) return current[key];
    return [_base objectForKey:key];
}

- (void)setObject:(id)value forKey:(NSString *)key {
    if (!_base) { [super setObject:value forKey:key]; return; }
    [self refresh];
    if (self.following) return;
    if ([key isEqual:CSCalendarImagePathKey] || [key isEqual:CSCalendarPhotoKey])
        value = PhotoIdentity(value);
    if ([key isEqual:CSCalendarImagePathKey] && [_profile[CSTimeMachineEnabledKey] boolValue]) key = CSCalendarPhotoKey;
    if ([self isPersonal:key] || (![_tab isEqual:CSCalendarDefaultTab] && [CSCalendarLocalKeys() containsObject:key])) {
        if (!_ownerKey || ([key isEqual:CSTimeMachineConfigKey] && value && ![value[@"account"] isEqual:_account])) return;
        if (!value && !_profile[key]) return;
        if ([key isEqual:CSTimeMachineEnabledKey] && ![value boolValue] && !_profile[key]) return;
        NSMutableDictionary *profile = [_profile mutableCopy] ?: [NSMutableDictionary dictionary];
        if ([key isEqual:CSTimeMachineConfigKey]) {
            NSDictionary *previous = profile[key];
            NSString *oldChat = previous[@"conversation"], *chat = value[@"conversation"];
            if ((chat || oldChat) && ![chat isEqual:oldChat]) {
                NSMutableDictionary *album = [profile[CSCalendarAlbumKey] mutableCopy] ?: [NSMutableDictionary dictionary];
                if (oldChat) {
                    NSMutableDictionary *saved = [NSMutableDictionary dictionary];
                    saved[@"start"] = previous[@"start"];
                    saved[@"caption"] = previous[@"caption"];
                    saved[CSCalendarPhotoKey] = profile[CSCalendarPhotoKey];
                    if (saved.count) album[oldChat] = saved;
                }
                NSDictionary *entry = chat ? album[chat] : nil;
                if (oldChat || entry) {
                    NSMutableDictionary *next = [value mutableCopy];
                    next[@"start"] = entry[@"start"];
                    next[@"caption"] = entry[@"caption"];
                    [next removeObjectForKey:@"previewText"];
                    profile[CSCalendarPhotoKey] = entry[CSCalendarPhotoKey];
                    value = next;
                }
                if (chat) [album removeObjectForKey:chat];
                profile[CSCalendarAlbumKey] = album.count ? album : nil;
            }
        }
        profile[key] = value;
        [self saveProfile:profile];
    } else if (value) [_base setObject:value forKey:key];
    else [_base removeObjectForKey:key];
}

- (void)removeObjectForKey:(NSString *)key { [self setObject:nil forKey:key]; }
- (BOOL)boolForKey:(NSString *)key { return [[self objectForKey:key] boolValue]; }
- (NSInteger)integerForKey:(NSString *)key { return [[self objectForKey:key] integerValue]; }
- (void)setBool:(BOOL)value forKey:(NSString *)key { [self setObject:@(value) forKey:key]; }
- (void)setInteger:(NSInteger)value forKey:(NSString *)key { [self setObject:@(value) forKey:key]; }
- (NSString *)stringForKey:(NSString *)key {
    id value = [self objectForKey:key];
    if ([key isEqual:CSCalendarImagePathKey] || [key isEqual:CSCalendarPhotoKey]) return PhotoIdentity(value);
    return [value isKindOfClass:NSString.class] ? value : nil;
}
- (NSDictionary *)dictionaryForKey:(NSString *)key {
    id value = [self objectForKey:key];
    return [value isKindOfClass:NSDictionary.class] ? value : nil;
}

- (BOOL)referencesImage:(NSString *)path {
    path = PhotoIdentity(path);
    if ([path isEqual:PhotoIdentity([_base stringForKey:CSCalendarImagePathKey])]) return YES;
    // Another account may have copied a shared default before it was replaced.
    NSDictionary *all = _base.dictionaryRepresentation;
    for (NSString *key in all) {
        if ([all[key] isKindOfClass:NSDictionary.class] && [key hasPrefix:CSTimeBookPrefix]) {
            for (id entry in [all[key] allValues]) if ([entry isKindOfClass:NSDictionary.class] && [path isEqual:PhotoIdentity(entry[@"photo"])]) return YES;
        }
        if ([all[key] isKindOfClass:NSDictionary.class] && [key hasPrefix:CSTimeJournalPrefix]) {
            for (id records in [all[key] allValues]) if ([records isKindOfClass:NSArray.class])
                for (id entry in records) if ([entry isKindOfClass:NSDictionary.class] && [path isEqual:PhotoIdentity(entry[@"photo"])]) return YES;
        }
        if (![key hasPrefix:CSCalendarProfilePrefix] || ![all[key] isKindOfClass:NSDictionary.class]) continue;
        for (NSDictionary *profile in [all[key] allValues]) {
            if (![profile isKindOfClass:NSDictionary.class]) continue;
            if ([path isEqual:PhotoIdentity(profile[CSCalendarImagePathKey])] || [path isEqual:PhotoIdentity(profile[CSCalendarPhotoKey])]) return YES;
            for (NSDictionary *entry in [profile[CSCalendarAlbumKey] allValues])
                if ([path isEqual:PhotoIdentity(entry[CSCalendarPhotoKey])]) return YES;
        }
    }
    return NO;
}
@end
