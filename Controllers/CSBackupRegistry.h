#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
/// Explicit plugin preference allowlist. Domains are aliases, never host domain names.
@interface CSBackupRegistry : NSObject
+ (NSArray<NSDictionary *> *)entries;
+ (NSDictionary<NSString *, NSString *> *)moduleTitles;
+ (nullable NSDictionary *)entryForDomain:(NSString *)domain key:(NSString *)key;
/// Account-specific statistics fields are expanded only for the active owner.
+ (NSArray<NSString *> *)statisticsKeysForAccount:(NSString *)account;
/// Only validated time-machine book/journal keys encode an account.
+ (nullable NSString *)timeAccountForKey:(NSString *)key;
/// nil for public snapshots. Empty if private-record ownership cannot be established.
+ (nullable NSString *)privateJournalOwner:(NSDictionary *)snapshot;
+ (nullable NSString *)memoAccountForKey:(NSString *)key;
+ (nullable NSString *)statisticsAccountForKey:(NSString *)key;
+ (BOOL)validateValue:(id)value entry:(NSDictionary *)entry error:(NSError **)error;
/// Compatibility recognition only. These exact identities are never entries,
/// capture/reset targets, or destinations for preference writes.
+ (BOOL)isRetiredClientGuardDomain:(id)domain key:(id)key;
+ (BOOL)validateRetiredClientGuardField:(NSDictionary *)field error:(NSError **)error;
@end
NS_ASSUME_NONNULL_END
