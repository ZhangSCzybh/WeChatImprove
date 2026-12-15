#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "CSTimeBook.h"
#import "CSTimeJournalSchema.h"
#import "CSCalendarProfile.h"
#import "CSBackupMutation.h"

static NSUInteger checks;
#define CHECK(...) do { \
    ++checks; if (!(__VA_ARGS__)) [NSException raise:@"TimeBookTest" format:@"line %d: %s",__LINE__,#__VA_ARGS__]; \
} while(0)

// Redirect the inline options reader to the same temporary suite as the book.
static NSUserDefaults *suite;
@implementation NSUserDefaults (TimeBookSandbox)
+ (NSUserDefaults *)timeBookTestDefaults { return suite; }
@end

static NSString *Photo(unsigned n) {
    // Only reference identities are tested. Nothing is written to the image directory.
    return [NSString stringWithFormat:@"backup_63616c656e646172%048x.png",n];
}
static NSDictionary *Entry(NSString *owner, NSString *chat, NSString *caption, unsigned photo) {
    return @{@"config":@{@"account":owner,@"conversation":chat,@"start":@"2024-02-29",
                         @"caption":caption,@"style":@"classic"},@"photo":Photo(photo)};
}
static NSDictionary *Profile(NSDictionary *entry) {
    return @{CSTimeMachineEnabledKey:@YES,CSTimeMachineConfigKey:entry[@"config"],CSCalendarPhotoKey:entry[@"photo"]};
}
static void OptionsAndValidation(void) {
    CHECK(!CSTimeOption(@"enabled") && !CSTimeOption(@"hideText") && !CSTimeOption(@"lock"));
    CHECK(CSTimeOption(@"single") && CSTimeOption(@"group") && CSTimeOption(@"message"));
    NSDictionary *options=@{@"enabled":@YES,@"single":@NO,@"group":@NO,@"message":@NO,@"hideText":@YES,
        @"lock":@YES,@"style":@"quotes",@"priority":@[@"after",@"blind",@"memory",@"capsule",@"milestone"]};
    [suite setObject:options forKey:CSTimeOptionsKey];
    CHECK([CSTimeOptions() isEqual:options] && CSTimeOption(@"enabled") && !CSTimeOption(@"group"));
    CHECK(!CSTimeOptionsValid(@{@"priority":@[@"after",@"blind",@"memory",@"capsule",@"memory"]}));
    CHECK(!CSTimeOptionsValid(@{@"style":@"unknown"}) && !CSTimeOptionsValid(@{@"message":@1}));
    CHECK(!CSTimeBookKey(@"") && !CSTimeEntry(suite,@"A",@"") && !CSTimeEntry(suite,@"",@"friend"));
    NSDictionary *valid=Entry(@"A",@"friend",@"纪念",1);
    CHECK(CSTimeBookValid(@{@"friend":valid},@"A"));
    CHECK(!CSTimeBookValid(@{@"other":valid},@"A") && !CSTimeBookValid(@{@"friend":valid},@"B"));
    CHECK(!CSTimeSaveEntry(suite,@{@"config":@{@"account":@"A"}}));
    CHECK(!CSTimeSaveEntry(suite,@{@"config":@{@"account":@"A",@"conversation":@"friend",@"start":@"2025-02-29"}}));
    for (NSDictionary *bad in @[@{@"milestones":@[@0]},@{@"milestones":@[@100000]},@{@"milestones":@[@YES]},
            @{@"milestones":@[@1.25]},@{@"greeting":@"bad\ntext"},@{@"photo":@1},@{@"rawMessage":@"not portable"}]) {
        NSMutableDictionary *record=valid.mutableCopy;
        [record addEntriesFromDictionary:bad];
        CHECK(!CSTimeSaveEntry(suite,record) && ![suite objectForKey:CSTimeBookKey(@"A")]);
    }
    [suite setObject:@{@"friend":valid} forKey:CSTimeBookKey(@"B")];
    CHECK(!CSTimeBooks(suite,@"B").count && !CSTimeSaveEntry(suite,Entry(@"B",@"friend",@"other",3)));
    CHECK([[suite objectForKey:CSTimeBookKey(@"B")] isEqual:@{@"friend":valid}]);
    [suite removeObjectForKey:CSTimeBookKey(@"B")];
}
static void LegacyAndPropagation(void) {
    NSString *owner=@"A", *chat=@"friend", *profileKey=CSCalendarProfileKey(owner);
    NSDictionary *base=Entry(owner,chat,@"默认",1), *other=Entry(@"B",chat,@"另一个账号",4);
    NSMutableDictionary *home=Profile(base).mutableCopy,*config=[base[@"config"] mutableCopy];
    config[@"previewText"]=@YES;
    home[CSTimeMachineConfigKey]=config;
    home[CSCalendarAlbumKey]=@{@"parked":@{@"caption":@"已归档",@"start":@"2022-12-24",@"photo":Photo(5)},
                               @"active":@{@"caption":@"归档副本",@"photo":Photo(6)}};
    NSMutableDictionary *private=Profile(Entry(owner,chat,@"分组独有",2)).mutableCopy;
    NSMutableDictionary *custom=[private[CSTimeMachineConfigKey] mutableCopy];
    custom[@"style"]=@"heat"; custom[@"days"]=@NO; custom[@"start"]=@"2021-01-02";
    private[CSTimeMachineConfigKey]=custom;
    NSMutableDictionary *shared=Profile(base).mutableCopy;
    shared[CSCalendarPhotoKey]=[CSImageResourceRoot().path stringByAppendingPathComponent:Photo(1)];
    NSDictionary *legacy=@{CSCalendarDefaultTab:home,@"a_private":private,@"b_shared":shared,
        @"archived":@{CSCalendarAlbumKey:@{chat:@{@"caption":@"默认",@"start":@"2024-02-29",@"photo":Photo(1)}}},
        @"other_active":Profile(Entry(owner,@"active",@"当前绑定",7)),
        @"invalid":Profile(Entry(@"B",@"wrong",@"外部配置",8))};
    [suite setObject:legacy forKey:profileKey];
    [suite setObject:@{CSCalendarDefaultTab:Profile(other)} forKey:CSCalendarProfileKey(@"B")];
    NSDictionary *book=CSTimeBooks(suite,owner);
    CHECK(book.count==3 && [book[chat] isEqual:base] && !book[@"wrong"]);
    CHECK([book[@"parked"][@"photo"] isEqual:Photo(5)] && [book[@"parked"][@"config"][@"start"] isEqual:@"2022-12-24"]);
    CHECK([book[@"active"][@"photo"] isEqual:Photo(7)]);
    CHECK(![suite objectForKey:CSTimeBookKey(owner)] && [[suite objectForKey:profileKey] isEqual:legacy]);
    CHECK([CSTimeEntry(suite,@"B",chat) isEqual:other]);
    CHECK([CSTimeEntry(suite,owner,@"new") isEqual:@{@"config":@{@"account":owner,@"conversation":@"new"}}]);
    NSMutableDictionary *edit=Entry(owner,chat,@"更新",3).mutableCopy;
    NSMutableDictionary *next=[edit[@"config"] mutableCopy];
    next[@"start"]=@"2025-04-01"; next[@"style"]=@"wish"; edit[@"config"]=next;
    edit[@"milestones"]=@[@30,@90]; edit[@"greeting"]=@"又一年";
    uint64_t revision=CSBackupResourceRevision();
    CHECK(CSTimeSaveEntry(suite,edit) && !CSBackupResourceWriteInProgress() && CSBackupResourceRevision()>revision);
    CHECK([CSTimeEntry(suite,owner,chat) isEqual:edit]);
    NSDictionary *updated=[suite dictionaryForKey:profileKey];
    for (NSString *tab in @[CSCalendarDefaultTab,@"b_shared"]) {
        NSDictionary *p=updated[tab], *bound=p[CSTimeMachineConfigKey];
        CHECK([p[CSCalendarPhotoKey] isEqual:Photo(3)] && [bound[@"caption"] isEqual:@"更新"]);
        CHECK([bound[@"start"] isEqual:@"2025-04-01"] && [bound[@"style"] isEqual:@"wish"]);
    }
    CHECK([updated[CSCalendarDefaultTab][CSTimeMachineConfigKey][@"previewText"] boolValue]);
    CHECK([updated[@"a_private"] isEqual:private]);
    NSDictionary *archive=updated[@"archived"][CSCalendarAlbumKey][chat];
    CHECK([archive isEqual:@{@"caption":@"更新",@"start":@"2025-04-01",@"photo":Photo(3)}]);
    CHECK([updated[@"other_active"] isEqual:legacy[@"other_active"]] && [CSTimeEntry(suite,@"B",chat) isEqual:other]);
    CHECK(![suite objectForKey:CSTimeBookKey(@"B")]);
}
static void BindAndSwitch(void) {
    NSString *owner=@"C", *tab=@"custom";
    NSDictionary *friend=Entry(owner,@"friend",@"初见",10), *group=Entry(owner,@"room@chatroom",@"群聊",11);
    CSCalendarProfile *home=[[CSCalendarProfile alloc] initWithDefaults:suite account:owner tab:CSCalendarDefaultTab];
    CSCalendarProfile *local=[[CSCalendarProfile alloc] initWithDefaults:suite account:owner tab:tab];
    CSCalendarSetSwitch(home,CSWeatherEnabledKey,YES);
    [home setObject:Photo(14) forKey:CSCalendarImagePathKey];
    CHECK(local.following && [local boolForKey:CSWeatherEnabledKey]);
    CHECK(!CSTimeBind(suite,friend,@"") && ![suite objectForKey:CSTimeBookKey(owner)]);
    CHECK(CSTimeBind(suite,friend,tab));
    [local refresh];
    CHECK(!local.following && [local boolForKey:CSTimeMachineEnabledKey]);
    CHECK(![local boolForKey:CSWeatherEnabledKey] && ![local boolForKey:CSCalendarEnabledKey]);
    CHECK([home boolForKey:CSWeatherEnabledKey] && [[home stringForKey:CSCalendarImagePathKey] isEqual:Photo(14)]);
    CHECK([[local stringForKey:CSCalendarImagePathKey] isEqual:Photo(10)]);
    [local setObject:Photo(12) forKey:CSCalendarPhotoKey];
    NSMutableDictionary *custom=[friend[@"config"] mutableCopy];
    custom[@"caption"]=@"此分组"; custom[@"start"]=@"2020-08-12";
    [local setObject:custom forKey:CSTimeMachineConfigKey];
    CHECK(CSTimeBind(suite,friend,tab));
    [local refresh];
    CHECK([[local stringForKey:CSCalendarImagePathKey] isEqual:Photo(12)]);
    CHECK(CSTimeBind(suite,group,tab));
    [local refresh];
    CHECK([[local stringForKey:CSCalendarImagePathKey] isEqual:Photo(11)] &&
          [[local dictionaryForKey:CSTimeMachineConfigKey][@"caption"] isEqual:@"群聊"]);
    CHECK([home referencesImage:Photo(12)]);
    CHECK(CSTimeBind(suite,friend,tab));
    [local refresh];
    CHECK([[local stringForKey:CSCalendarImagePathKey] isEqual:Photo(12)]);
    CHECK([[local dictionaryForKey:CSTimeMachineConfigKey][@"caption"] isEqual:@"此分组"] &&
          [[local dictionaryForKey:CSTimeMachineConfigKey][@"start"] isEqual:@"2020-08-12"]);
    CSCalendarSetSwitch(local,CSCalendarEnabledKey,YES);
    CHECK([local boolForKey:CSCalendarEnabledKey] && ![local boolForKey:CSTimeMachineEnabledKey]);
    CHECK(CSTimeBind(suite,friend,tab));
    [local refresh];
    CHECK(![local boolForKey:CSCalendarEnabledKey] && [local boolForKey:CSTimeMachineEnabledKey]);
    CSCalendarSetSwitch(local,CSWeatherEnabledKey,YES);
    CHECK([local boolForKey:CSWeatherEnabledKey] && ![local boolForKey:CSTimeMachineEnabledKey]);
    CHECK(CSTimeBind(suite,group,CSCalendarDefaultTab));
    [home refresh];
    CHECK([home boolForKey:CSTimeMachineEnabledKey] && ![suite boolForKey:CSWeatherEnabledKey]);
    CHECK([[suite stringForKey:CSCalendarImagePathKey] isEqual:Photo(14)]);
}
static void GroupCardStyles(void) {
    NSString *owner=@"styleOwner", *chat=@"peer", *tab=@"testTab", *other=@"otherTab";
    NSString *profileKey=CSCalendarProfileKey(owner), *bookKey=CSTimeBookKey(owner);
    NSDictionary *base=Entry(owner,chat,@"会话默认",41);
    NSDictionary *book=@{chat:base}, *otherAccount=Profile(Entry(@"foreign",chat,@"其他账号",42));
    NSMutableDictionary *local=Profile(Entry(owner,chat,@"分组文案",43)).mutableCopy;
    NSMutableDictionary *cfg=[local[CSTimeMachineConfigKey] mutableCopy];
    cfg[@"rotate"]=@YES; cfg[@"style"]=@"simple"; cfg[@"previewText"]=@YES;
    local[CSTimeMachineConfigKey]=cfg;
    NSDictionary *profiles=@{CSCalendarDefaultTab:Profile(base),tab:local,other:local,@"bad":otherAccount};
    [suite setObject:profiles forKey:profileKey];
    [suite setObject:book forKey:bookKey];
    CSCalendarProfile *(^profile)(NSString *)=^CSCalendarProfile *(NSString *key) {
        return [[CSCalendarProfile alloc] initWithDefaults:suite account:owner tab:key];
    };
    CSCalendarProfile *settings=profile(tab), *card=profile(tab);
    CHECK(![card timeMachineConfigForConversation:@"wrong"]);
    CHECK(![card saveTimeMachineStyle:@"unknown" conversation:chat]);
    CHECK(![card saveTimeMachineStyle:@"heat" conversation:@"wrong"]);
    CHECK(![profile(@"bad") timeMachineConfigForConversation:chat]);
    CHECK(![profile(@"bad") saveTimeMachineStyle:@"heat" conversation:chat]);
    CHECK([[suite dictionaryForKey:profileKey] isEqual:profiles]);
    CHECK([settings saveTimeMachineStyle:@"heat" conversation:chat]);
    NSDictionary *current=[card timeMachineConfigForConversation:chat];
    CHECK([current[@"style"] isEqual:@"heat"] && ![current[@"rotate"] boolValue]);
    CHECK([current[@"previewText"] boolValue] && [current[@"caption"] isEqual:@"分组文案"]);
    CHECK([[card stringForKey:CSCalendarPhotoKey] isEqual:Photo(43)]);
    CHECK([card saveTimeMachineStyle:@"heat" conversation:chat]);
    CHECK([card saveTimeMachineStyle:@"wish" conversation:chat]);
    CHECK([[[settings timeMachineConfigForConversation:chat] objectForKey:@"style"] isEqual:@"wish"]);
    CHECK([settings saveTimeMachineStyle:nil conversation:chat]);
    CHECK(![card timeMachineConfigForConversation:chat][@"style"]);
    NSDictionary *after=[suite dictionaryForKey:profileKey];
    CHECK([after[other] isEqual:local] && [after[CSCalendarDefaultTab] isEqual:profiles[CSCalendarDefaultTab]]);
    CHECK([[suite dictionaryForKey:bookKey] isEqual:book]);
    // An old modal must not write to a new binding, a disabled card, or a following group.
    settings.following=YES;
    CHECK(![card saveTimeMachineStyle:@"simple" conversation:chat]);
    CHECK([[[suite dictionaryForKey:profileKey] objectForKey:CSCalendarDefaultTab] isEqual:profiles[CSCalendarDefaultTab]]);
    settings.following=NO;
    [settings setBool:NO forKey:CSTimeMachineEnabledKey];
    CHECK(![card timeMachineConfigForConversation:chat] && ![card saveTimeMachineStyle:@"simple" conversation:chat]);
    [settings setBool:YES forKey:CSTimeMachineEnabledKey];
    [settings setObject:Entry(owner,@"newPeer",@"新绑定",44)[@"config"] forKey:CSTimeMachineConfigKey];
    CHECK(![card saveTimeMachineStyle:@"heat" conversation:chat]);
    CHECK([[card timeMachineConfigForConversation:@"newPeer"][@"style"] isEqual:@"classic"]);
}
static void PhotoDeletionGuard(void) {
    NSString *owner=@"D",*other=@"E",*chat=@"room@chatroom",*photo=Photo(20);
    CSCalendarProfile *p=[[CSCalendarProfile alloc] initWithDefaults:suite account:owner tab:CSCalendarDefaultTab];
    CHECK(![p referencesImage:photo]);
    CHECK(CSTimeSaveEntry(suite,Entry(other,chat,@"另一账号",20)));
    CHECK([p referencesImage:photo] && [p referencesImage:[CSImageResourceRoot().path stringByAppendingPathComponent:photo]]);
    NSDictionary *row=@{@"id":NSUUID.UUID.UUIDString,@"kind":@"saved",@"text":@"记忆",@"photo":photo,@"date":@"2026-01-01"};
    [suite setObject:@{chat:@[row]} forKey:CSTimeJournalKey(owner)];
    [suite removeObjectForKey:CSTimeBookKey(other)];
    CHECK([p referencesImage:photo]);
    [suite setObject:@{@"archive":@{CSCalendarAlbumKey:@{chat:@{CSCalendarPhotoKey:photo}}}} forKey:CSCalendarProfileKey(other)];
    [suite removeObjectForKey:CSTimeJournalKey(owner)];
    CHECK([p referencesImage:photo]);
    [suite removeObjectForKey:CSCalendarProfileKey(other)];
    CHECK(![p referencesImage:photo]);
}
static void Milestones(void) {
    NSCalendar *cal=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone=NSTimeZone.localTimeZone;
    NSDate *start=[cal dateWithEra:1 year:2024 month:2 day:29 hour:23 minute:59 second:0 nanosecond:0];
    NSDate *today=[cal dateWithEra:1 year:2024 month:3 day:30 hour:0 minute:1 second:0 nanosecond:0];
    CHECK(!CSTimeMilestones(nil,today,@{}).count && !CSTimeMilestones(start,nil,@{}).count);
    NSArray *rows=CSTimeMilestones(start,today,@{@"milestones":@[@30,@100,@30,@1]});
    CHECK(rows.count==13);
    CHECK([rows[0][@"delta"] integerValue]==-29 && [rows[1][@"delta"] integerValue]==0 &&
          [rows[2][@"delta"] integerValue]==70);
    CHECK([rows[1][@"title"] isEqual:@"第 30 天"]);
    BOOL anniversary=NO;
    NSDate *last=nil;
    for (NSDictionary *row in rows) {
        CHECK(!last || [last compare:row[@"date"]]!=NSOrderedDescending);
        last=row[@"date"];
        if ([row[@"title"] isEqual:@"相伴 1 周年"]) {
            NSDateComponents *parts=[cal components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay fromDate:last];
            anniversary=parts.year==2025 && parts.month==2 && parts.day==28;
        }
    }
    CHECK(anniversary);
}

int main(void) { @autoreleasepool {
    NSString *name=[@"test.timebook." stringByAppendingString:NSUUID.UUID.UUIDString];
    suite=[[NSUserDefaults alloc] initWithSuiteName:name];
    Method standard=class_getClassMethod(NSUserDefaults.class,@selector(standardUserDefaults));
    Method test=class_getClassMethod(NSUserDefaults.class,@selector(timeBookTestDefaults));
    method_exchangeImplementations(standard,test);
    int result=0;
    @try {
        CHECK(suite && NSUserDefaults.standardUserDefaults==suite);
        OptionsAndValidation();
        LegacyAndPropagation();
        BindAndSwitch();
        GroupCardStyles();
        PhotoDeletionGuard();
        Milestones();
        printf("Time book: %lu checks passed (isolated defaults, synthetic references)\n",(unsigned long)checks);
    } @catch (NSException *exception) {
        fprintf(stderr,"FAIL: %s\n",exception.reason.UTF8String);
        result=1;
    } @finally {
        method_exchangeImplementations(standard,test);
        [suite removePersistentDomainForName:name];
    }
    return result;
} }
