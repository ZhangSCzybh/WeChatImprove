#import "CSTimeJournal.h"
#import "CSTimeJournalSchema.h"
#import "CSTimeMachineSession.h"
#import "CSCalendarMemoStore.h"
#import "CSTimePortal.h"
#import "CSBackupBootstrap.h"
#import "CSCloseFriendBridge.h"
#import "CSGroupNativeBridge.h"

BOOL CSTimeJournalVisible(NSString *account, NSUInteger epoch, NSString *chat, NSDictionary *source);
NSArray *CSTimeJournalRecords(NSString *account, NSString *chat, NSString *kind);
NSString *CSTimeJournalSave(NSString *account, NSUInteger epoch, NSString *chat, NSDictionary *old, NSDictionary *entry);
NSString *CSTimeJournalTitle(NSString *kind);
void CSTimeJournalEdit(UIViewController *host,NSString *chat,NSString *kind,NSDictionary *entry,NSDictionary *source);

NS_INLINE CSTimeMachineSession *CSTimeJournalSession(NSString *account,NSString *chat) {
    if (!account.length || !chat.length) return nil;
    return [[CSTimeMachineSession alloc] initWithConfig:@{@"account":account,@"conversation":chat}];
}
NS_INLINE NSDictionary *CSTimeJournalOriginal(NSDictionary *source) {
    if (!source) return nil;
    NSMutableDictionary *item=source.mutableCopy;
    item[@"date"]=[NSDate dateWithTimeIntervalSince1970:[source[@"sent"] doubleValue]];
    return item.copy;
}
