#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#include <math.h>

typedef struct {
    BOOL active;
    BOOL accountValid;
    BOOL pageVisible;
    BOOL running;
    NSTimeInterval finishUntil;
} CSFriendRelationshipProgressPresentation;

static inline BOOL CSFriendRelationshipProgressShouldDisplay(CSFriendRelationshipProgressPresentation state,
                                                             NSTimeInterval now) {
    return state.active && state.accountValid && !state.pageVisible &&
        (state.running || state.finishUntil > now);
}

static inline NSTimeInterval CSFriendRelationshipProgressFinishDeadline(CSFriendRelationshipProgressPresentation state,
                                                                       BOOL previousRunning, BOOL sameAccount,
                                                                       BOOL wasVisible, NSTimeInterval now) {
    if (!state.active || !state.accountValid || state.pageVisible || state.running || !sameAccount) return 0;
    return previousRunning && wasVisible ? now + 2 : state.finishUntil;
}

static inline CGRect CSFriendRelationshipProgressFrame(CGRect available, CGSize preferredSize, CGPoint position) {
    CGFloat x = isfinite(available.origin.x) ? available.origin.x : 0;
    CGFloat y = isfinite(available.origin.y) ? available.origin.y : 0;
    CGFloat availableWidth = isfinite(available.size.width) ? MAX(0, available.size.width) : 0;
    CGFloat availableHeight = isfinite(available.size.height) ? MAX(0, available.size.height) : 0;
    CGFloat width = isfinite(preferredSize.width) ? MIN(availableWidth, MAX(0, preferredSize.width)) : 0;
    CGFloat height = isfinite(preferredSize.height) ? MIN(availableHeight, MAX(0, preferredSize.height)) : 0;
    CGFloat horizontal = isfinite(position.x) ? MIN(1, MAX(0, position.x)) : 1;
    CGFloat vertical = isfinite(position.y) ? MIN(1, MAX(0, position.y)) : .45;
    return CGRectMake(x + (availableWidth - width) * horizontal,
                      y + (availableHeight - height) * vertical, width, height);
}

static inline CGPoint CSFriendRelationshipProgressPosition(CGRect available, CGRect frame) {
    CGFloat x = isfinite(available.origin.x) ? available.origin.x : 0;
    CGFloat y = isfinite(available.origin.y) ? available.origin.y : 0;
    CGFloat availableWidth = isfinite(available.size.width) ? MAX(0, available.size.width) : 0;
    CGFloat availableHeight = isfinite(available.size.height) ? MAX(0, available.size.height) : 0;
    CGFloat width = isfinite(frame.size.width) ? MAX(0, frame.size.width) : 0;
    CGFloat height = isfinite(frame.size.height) ? MAX(0, frame.size.height) : 0;
    CGFloat horizontalRange = MAX(0, availableWidth - width);
    CGFloat verticalRange = MAX(0, availableHeight - height);
    CGFloat horizontal = horizontalRange > 0 ? (frame.origin.x - x) / horizontalRange : 0;
    CGFloat vertical = verticalRange > 0 ? (frame.origin.y - y) / verticalRange : 0;
    return CGPointMake(isfinite(horizontal) ? MIN(1, MAX(0, horizontal)) : 0,
                       isfinite(vertical) ? MIN(1, MAX(0, vertical)) : 0);
}
