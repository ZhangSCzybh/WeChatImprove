#import <UIKit/UIKit.h>
#import "CSBackupAssets.h"
#import "CSBackupBootstrap.h"
#import "CSBackupMutation.h"
#import "CSBackupRegistry.h"
#import "CSCalendarProfile.h"
#import "CSTimeBook.h"
#import "CSGroupNativeBridge.h"
#import "CSImageReference.h"

// Readers resolve old references immediately. Persist verified filenames once
// per account session, after recovery, without decoding images on the UI thread.
static void CSMigrateImageReferences(void) {
    static NSUInteger processedEpoch;
    static NSString *processedAccount;
    if (!CSBackupIsReady() || CSBackupAccountIsSuspended() ||
        !UIApplication.sharedApplication.protectedDataAvailable) return;
    NSUInteger epoch = CSBackupAccountEpoch();
    NSString *account = CSGroupCurrentAccountID() ?: @"";
    if (processedEpoch == epoch && [processedAccount isEqual:account]) return;
    processedEpoch = epoch;
    processedAccount = account;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSMutableDictionary *snapshot = [NSMutableDictionary dictionary];
    for (NSDictionary *entry in CSBackupRegistry.entries) {
        if (![entry[@"domain"] isEqual:@"standard"]) continue;
        NSString *key = entry[@"key"];
        if ([entry[@"resource"] isEqual:@"file"]) {
            NSString *reference = [defaults stringForKey:key];
            if (reference.isAbsolutePath) snapshot[key] = reference;
        } else if ([entry[@"resource"] isEqual:@"contacts"]) {
            snapshot[key] = [defaults dictionaryForKey:key];
        }
    }
    NSString *profile = CSCalendarProfileKey(account);
    if (profile) snapshot[profile] = [defaults dictionaryForKey:profile];
    NSString *book = CSTimeBookKey(account);
    if (book) snapshot[book] = [defaults dictionaryForKey:book];
    if (!snapshot.count) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        @autoreleasepool {
            NSDictionary *changes = [CSBackupAssets repairedImagePreferences:snapshot root:CSImageResourceRoot()];
            if (!changes.count) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (CSBackupAccountIsSuspended() || ![account isEqual:CSGroupCurrentAccountID() ?: @""]) return;
                CSBackupPerformAtAccountEpoch(epoch, ^{
                    CSBackupResourceMutationScope();
                    for (NSString *key in changes) {
                        // Never overwrite an edit made while the files were being checked.
                        if ([[defaults objectForKey:key] isEqual:snapshot[key]]) [defaults setObject:changes[key] forKey:key];
                    }
                });
            });
        }
    });
}

__attribute__((constructor)) static void CSInstallImageMigration(void) {
    @autoreleasepool {
        CSBackupWhenReady(^{
            dispatch_async(dispatch_get_main_queue(), ^{
                for (NSString *name in @[UIApplicationDidBecomeActiveNotification,UIApplicationProtectedDataDidBecomeAvailable,@"CSBackupAccountChanged"]) {
                    [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                        usingBlock:^(__unused NSNotification *note) { CSMigrateImageReferences(); }];
                }
                if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) CSMigrateImageReferences();
            });
        });
    }
}
