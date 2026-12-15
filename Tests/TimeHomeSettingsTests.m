// Offscreen settings, real NSUserDefaults profile + album and item callbacks.
// Native contact selection is simulated at the confirmation callback boundary.
#import "CSTimeMachineSettings.m"
#import "MemoDates.h"
#import <objc/runtime.h>

static NSUInteger epoch=1;
static NSString *owner=@"fixture_owner";
static BOOL visible=YES;
NSString *const CSCloseFriendPolicyDidChangeNotification=@"fixturePolicy";
NSString *CSGroupCurrentAccountID(void){return owner;}
NSUInteger CSBackupAccountEpoch(void){return epoch;}
BOOL CSBackupIsReady(void){return YES;}
BOOL CSBackupAccountIsSuspended(void){return NO;}
BOOL CSBackupPerformAtAccountEpoch(NSUInteger e,void (^work)(void)){if(e!=epoch)return NO;work();return YES;}
BOOL CSTimeMachineActive(void){return CSTimeOption(@"enabled");}
void CSTimeShowPortal(UIViewController *host,NSString *chat){}
void CSTimeShowProfilePortal(UIViewController *host,NSString *chat,NSUserDefaults *preferences){}
void CSTimeShowSettings(UIViewController *host){}
BOOL CSNativeContactPickerPresentSingleWithNativeSave(UIViewController *host,NSString *title,BOOL group,NSString *selected,
        BOOL (^valid)(void),void (^completion)(NSString *),NSError **error){return NO;}
void CSNativeContactPickerRevalidate(UIViewController *host){}
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wincomplete-implementation"
@implementation CSTimeMachineSession
- (instancetype)initWithConfig:(NSDictionary *)config {return [super init];}
- (BOOL)current{return visible;}
- (NSString *)displayName{return @"测试会话";}
@end
#pragma clang diagnostic pop

int main(void){@autoreleasepool{
    NSString *suite=[@"homeSettings." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
    Method method=class_getClassMethod(NSUserDefaults.class,@selector(standardUserDefaults));
    IMP original=method_setImplementation(method,imp_implementationWithBlock(^id(id cls){return defaults;}));
    NSString *tab=@"group_a", *peer=@"peer", *room=@"team@chatroom";
    NSDictionary *album=@{peer:@{@"caption":@"分组专属",@"start":@"2020-06-04",@"photo":@"tab.png"}};
    [defaults setObject:@{tab:@{CSCalendarAlbumKey:album,CSTimeMachineEnabledKey:@YES}} forKey:CSCalendarProfileKey(owner)];
    NSDictionary *book=@{
        peer:@{@"config":@{@"account":owner,@"conversation":peer,@"caption":@"默认文案"},@"photo":@"peer.png"},
        room:@{@"config":@{@"account":owner,@"conversation":room,@"caption":@"群聊",@"style":@"heat",@"start":@"2023-01-01"},@"photo":@"room.png"}};
    [defaults setObject:book forKey:CSTimeBookKey(owner)];
    CSCalendarProfile *profile=[[CSCalendarProfile alloc] initWithDefaults:defaults account:owner tab:tab];
    CSTimeMachineSettingsController *page=(id)CSTimeMachineSettings(profile);
    [page loadViewIfNeeded]; [page reload];
    assert(page.sections.count==4 && page.sections[3].count==1 && [page.sections[3][0].detail isEqual:@"未启用"]);
    [defaults setObject:@{@"enabled":@YES} forKey:CSTimeOptionsKey];[page reload];
    assert(page.sections[3].count==3 && [page.sections[3][0].title isEqual:@"时光机器设置"]);
    assert([page.sections[3][1].detail isEqual:@"跟随默认"] && !page.sections[3][2].switchValue);
    page.sections[3][2].switchValueChanged(YES);
    assert([page.config[@"rotate"] boolValue]);
    [page write:@"conversation" value:peer];
    assert([page.config[@"start"] isEqual:@"2020-06-04"] && [page.config[@"caption"] isEqual:@"分组专属"]);
    assert([[profile stringForKey:CSCalendarPhotoKey] isEqual:@"tab.png"] && [page.sections[3][0].title isEqual:@"打开时光机器"]);
    page.sections[2][1].switchValueChanged(YES);
    assert([page.config[@"previewText"] boolValue]);
    [page write:@"conversation" value:room];
    assert(!page.config[@"previewText"] && [page.config[@"rotate"] boolValue]);
    assert([page.config[@"caption"] isEqual:@"群聊"] && [page.config[@"start"] isEqual:@"2023-01-01"]);
    assert([[profile stringForKey:CSCalendarPhotoKey] isEqual:@"room.png"] && [page.sections[3][1].detail isEqual:@"聊天热力图"]);
    [page write:@"conversation" value:@"no_history"];
    assert(!page.config[@"caption"] && !page.config[@"start"] && ![profile stringForKey:CSCalendarPhotoKey]);
    [page write:@"conversation" value:peer];
    assert([page.config[@"caption"] isEqual:@"分组专属"] && [[profile stringForKey:CSCalendarPhotoKey] isEqual:@"tab.png"]);
    assert([[defaults dictionaryForKey:CSTimeBookKey(owner)] isEqual:book]);
    // The cover editor and the card's settings use different profile instances.
    CSCalendarProfile *card=[[CSCalendarProfile alloc] initWithDefaults:defaults account:owner tab:tab];
    __block NSUInteger styleSelections=0;
    id token=[NSNotificationCenter.defaultCenter addObserverForName:@"com.wechat.tweak.settings_changed"
        object:nil queue:nil usingBlock:^(NSNotification *note) {
            if ([note.userInfo[@"timeStyleTab"] isEqual:tab] && [note.userInfo[@"timeStyleAccount"] isEqual:owner])
                ++styleSelections;
        }];
    [page write:@"style" value:@"heat"];
    NSDictionary *bound=[card timeMachineConfigForConversation:peer];
    assert([bound[@"style"] isEqual:@"heat"] && ![bound[@"rotate"] boolValue]);
    assert([page.sections[3][1].detail isEqual:@"聊天热力图"] && !page.sections[3][2].switchValue);
    assert([card saveTimeMachineStyle:@"wish" conversation:peer]);
    [page viewWillAppear:NO];
    assert([page.config[@"style"] isEqual:@"wish"] && [page.sections[3][1].detail isEqual:@"愿望清单"]);
    page.sections[3][2].switchValueChanged(YES);
    assert([page.config[@"rotate"] boolValue]);
    [page write:@"style" value:@"wish"];
    assert(!page.sections[3][2].switchValue && ![[card timeMachineConfigForConversation:peer][@"rotate"] boolValue]);
    NSUInteger before=styleSelections;
    [page write:@"style" value:@"wish"];
    assert(before>=2 && styleSelections==before+1);
    [page write:@"style" value:nil];
    assert(![card timeMachineConfigForConversation:peer][@"style"] && [page.sections[3][1].detail isEqual:@"跟随默认"]);
    assert([page.config[@"caption"] isEqual:@"分组专属"] && [[card stringForKey:CSCalendarPhotoKey] isEqual:@"tab.png"]);
    assert([[defaults dictionaryForKey:CSTimeBookKey(owner)] isEqual:book]);
    // A settings page that survived an account change cannot edit its old tab.
    before=styleSelections;
    epoch++;
    [page write:@"style" value:@"quotes"];
    assert(![card timeMachineConfigForConversation:peer][@"style"] && before==styleSelections);
    [NSNotificationCenter.defaultCenter removeObserver:token];
    epoch--; [page reload];
    page.sections[2][0].switchValueChanged(NO);
    assert(page.sections[2].count==1 && !page.config[@"previewText"]);
    page.sections[2][0].switchValueChanged(YES);
    assert(page.sections[2].count==2);
    visible=NO;[page reload];assert(page.sections.count==1);visible=YES;
    for (NSString *option in @[@"hideText",@"lock"]) {
        [defaults setObject:@{option:@YES,@"enabled":@YES} forKey:CSTimeOptionsKey];[page reload];
        assert(page.sections[2].count==1);
    }
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    assert(!page.active && page.view.hidden && !page.sections.count);
    [page write:@"conversation" value:room];
    assert([[profile dictionaryForKey:CSTimeMachineConfigKey][@"conversation"] isEqual:peer]);
    method_setImplementation(method,original);
    [defaults removePersistentDomainForName:suite];
    puts("PASS home settings: two-way style changes, rotation, privacy, local album priority, book seed, empty chat, switching and lock");
}return 0;}
