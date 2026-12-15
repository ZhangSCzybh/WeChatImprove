#import <Foundation/Foundation.h>

@interface CSCalendarMemoMenu : NSObject
+ (nullable instancetype)targetForCell:(id _Nonnull)cell;
- (void)cs_addToMemo:(nullable id)sender;
@end
