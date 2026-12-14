#import "CSCalendarImageStore.h"
#import "CSCalendarImagePreferences.h"

@implementation CSCalendarImageStore
+ (NSString *)imageNamePrefix { return @"63616c656e646172"; } // calendar
+ (NSString *)backupImagePathKey { return CSCalendarImagePathKey; }
@end
