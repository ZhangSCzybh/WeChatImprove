#import <Foundation/Foundation.h>
#import <TargetConditionals.h>
#import "CSBackupStore.h"
NS_ASSUME_NONNULL_BEGIN
@interface CSBackupEngine : NSObject
@property(nonatomic,readonly) CSBackupStore *store;
@property(nonatomic,readonly) NSURL *resourceRoot;
@property(nonatomic) BOOL readPreferencesOnMain;
@property(nonatomic,readonly,nullable) NSDictionary *appliedContext;
/// A completed recovery may release startup while still reporting a cancelled plan.
@property(nonatomic,readonly,nullable) NSError *recoveryNotice;
@property(nonatomic,copy) NSDictionary *(^context)(void);
#if !TARGET_OS_IPHONE
/// Test-only failure/crash seam. Called after persistent transaction boundaries.
@property(nonatomic,copy,nullable) void (^checkpoint)(NSString *point);
#endif
- (instancetype)initWithDefaults:(NSDictionary<NSString *,NSUserDefaults *> *)defaults domains:(NSDictionary<NSString *,NSString *> *)domains store:(CSBackupStore *)store resources:(NSURL *)resources;
- (nullable NSDictionary *)capture:(NSString *)name kind:(NSString *)kind error:(NSError **)error;
/// Only an explicit manual action publishes a new local backup.
- (nullable NSDictionary *)save:(NSString *)name includingMemos:(BOOL)include error:(NSError **)error;
- (nullable NSDictionary *)save:(NSString *)name includingMemos:(BOOL)include expectedEpoch:(nullable NSNumber *)epoch error:(NSError **)error;
- (nullable NSDictionary *)save:(NSString *)name includingMemos:(BOOL)memos includingTimeJournal:(BOOL)records
                  expectedEpoch:(nullable NSNumber *)epoch error:(NSError **)error;
- (nullable NSDictionary *)save:(NSString *)name error:(NSError **)error;
- (nullable NSDictionary *)preview:(NSDictionary *)snapshot modules:(NSSet<NSString *> *)modules accounts:(NSSet<NSString *> *)accounts error:(NSError **)error;
- (BOOL)prepare:(NSDictionary *)preview error:(NSError **)error;
- (BOOL)applyPending:(NSError **)error;
- (BOOL)rollbackBeforeActivation:(NSError **)error;
- (BOOL)confirmStartup:(NSError **)error;
- (BOOL)finishStartup:(NSError **)error;
- (BOOL)cancelPending:(NSError **)error;
- (nullable NSDictionary *)resetSnapshot:(NSError **)error;
@end
NS_ASSUME_NONNULL_END
