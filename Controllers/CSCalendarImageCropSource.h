#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

// Both sizes use the displayed orientation. Keep the whole 360:86 window inside
// the photo even during a pinch, a screen resize or a fractional-pixel pan.
NS_INLINE CGFloat CSCalendarCropAspect(void) { return 360.0 / 86.0; }
NS_INLINE CGRect CSCalendarCropRect(CGSize size, CGPoint center, CGFloat magnification) {
    if (!(size.width > 0 && size.height > 0)) return CGRectZero;
    CGFloat w = MIN(size.width, size.height * CSCalendarCropAspect()) / MAX(1, MIN(8, magnification));
    CGFloat h = MIN(size.height, w / CSCalendarCropAspect());
    return CGRectMake(MAX(0, MIN(size.width-w, center.x-w/2)),
                      MAX(0, MIN(size.height-h, center.y-h/2)), w, h);
}

/// All file and image operations are synchronous and run on the import queue.
/// Only the rendered banner is handed to CSCalendarImageStore and its backup registry.
@interface CSCalendarImageCropSource : NSObject
@property(nonatomic,readonly) CGImageRef image;
@property(nonatomic) NSUInteger turns;
@property(nonatomic) CGFloat zoom;
@property(nonatomic) CGPoint centerFraction;
+ (nullable instancetype)sourceAtURL:(NSURL *)url error:(NSError **)error;
+ (nullable instancetype)sourceForBanner:(NSString *)path account:(NSString *)account;
- (BOOL)saveForBanner:(NSString *)path account:(NSString *)account error:(NSError **)error;
+ (void)removeForBanner:(NSString *)path;
+ (NSURL *)sourceDirectory;
@end

NS_ASSUME_NONNULL_END
