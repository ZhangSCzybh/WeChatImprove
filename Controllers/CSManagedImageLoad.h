#import <UIKit/UIKit.h>

// Call on the main queue. Validate the binding both before a delayed read and
// before delivery. A transient I/O failure must not initiate a new layout loop.
static void CSManagedImageLoadAttempt(dispatch_queue_t queue, NSUInteger attempt, BOOL (^isCurrent)(void),
                                      UIImage *(^readImage)(void), void (^finish)(UIImage *)) {
    if (!isCurrent()) return;
    dispatch_async(queue, ^{
        @autoreleasepool {
            UIImage *image = readImage();
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!isCurrent()) return;
                if (image || attempt >= 2) {
                    finish(image);
                    return;
                }
                int64_t delay = attempt ? NSEC_PER_SEC : 250 * NSEC_PER_MSEC;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delay), dispatch_get_main_queue(), ^{
                    CSManagedImageLoadAttempt(queue, attempt + 1, isCurrent, readImage, finish);
                });
            });
        }
    });
}

NS_INLINE void CSManagedImageLoad(dispatch_queue_t queue, BOOL (^isCurrent)(void),
                                  UIImage *(^readImage)(void), void (^finish)(UIImage *)) {
    CSManagedImageLoadAttempt(queue, 0, isCurrent, readImage, finish);
}
