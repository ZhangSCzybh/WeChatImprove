#import "CSFriendRelationshipProgressPolicy.h"
#include <stdio.h>
#include <stdlib.h>

static NSUInteger checks;
static void Check(BOOL condition, NSString *description) {
    checks++;
    if (!condition) {
        fprintf(stderr, "FAIL: %s\n", description.UTF8String);
        exit(1);
    }
}
static BOOL Near(CGFloat left, CGFloat right) { return fabs(left - right) < .0001; }
static void CheckPoint(CGPoint actual, CGPoint expected, NSString *description) {
    Check(isfinite(actual.x) && isfinite(actual.y) && Near(actual.x, expected.x) && Near(actual.y, expected.y), description);
}
static void CheckFrame(CGRect actual, CGRect expected, NSString *description) {
    Check(isfinite(actual.origin.x) && isfinite(actual.origin.y) && isfinite(actual.size.width) && isfinite(actual.size.height) &&
          Near(actual.origin.x, expected.origin.x) && Near(actual.origin.y, expected.origin.y) &&
          Near(actual.size.width, expected.size.width) && Near(actual.size.height, expected.size.height), description);
}

int main(void) { @autoreleasepool {
    CSFriendRelationshipProgressPresentation state = {YES, YES, NO, YES, 0};
    Check(CSFriendRelationshipProgressShouldDisplay(state, 10), @"off-page running task displays progress");
    state.pageVisible = YES;
    Check(!CSFriendRelationshipProgressShouldDisplay(state, 10), @"main settings page owns visible progress");
    state.pageVisible = NO;
    state.active = NO;
    Check(!CSFriendRelationshipProgressShouldDisplay(state, 10), @"will-resign notification hides before app state changes");
    state.active = YES;
    Check(CSFriendRelationshipProgressShouldDisplay(state, 10), @"foreground return restores running progress");
    state.accountValid = NO;
    Check(!CSFriendRelationshipProgressShouldDisplay(state, 10), @"invalid account hides running progress");
    state.accountValid = YES;
    state.running = NO;
    Check(!CSFriendRelationshipProgressShouldDisplay(state, 10), @"historical completed records do not open a card");
    state.finishUntil = CSFriendRelationshipProgressFinishDeadline(state, YES, YES, YES, 10);
    Check(state.finishUntil == 12, @"visible task ending receives two seconds");
    Check(CSFriendRelationshipProgressShouldDisplay(state, 11.999), @"terminal message remains before deadline");
    Check(!CSFriendRelationshipProgressShouldDisplay(state, 12), @"terminal message expires at deadline");
    Check(CSFriendRelationshipProgressFinishDeadline(state, NO, YES, YES, 11) == 12, @"subsequent refresh preserves terminal deadline");
    Check(CSFriendRelationshipProgressFinishDeadline(state, NO, YES, NO, 20) == 12, @"expired deadline does not extend itself");
    state.finishUntil = 0;
    Check(CSFriendRelationshipProgressFinishDeadline(state, YES, YES, NO, 10) == 0, @"offscreen task ending does not create a terminal card");
    Check(CSFriendRelationshipProgressFinishDeadline(state, YES, NO, YES, 10) == 0, @"account change rejects old terminal progress");
    state.finishUntil = 12;
    state.running = YES;
    Check(CSFriendRelationshipProgressFinishDeadline(state, NO, YES, YES, 10) == 0, @"new running task clears old terminal timer");
    state.running = NO;
    state.active = NO;
    Check(CSFriendRelationshipProgressFinishDeadline(state, YES, YES, YES, 10) == 0, @"background completion does not schedule a card");
    Check(!CSFriendRelationshipProgressShouldDisplay(state, 10), @"background suppresses existing terminal card");
    state.active = YES;
    state.accountValid = NO;
    Check(CSFriendRelationshipProgressFinishDeadline(state, YES, YES, YES, 10) == 0, @"invalid account clears terminal timer");
    state.accountValid = YES;
    state.pageVisible = YES;
    Check(CSFriendRelationshipProgressFinishDeadline(state, YES, YES, YES, 10) == 0, @"returning to settings clears terminal timer");
    Check(!CSFriendRelationshipProgressShouldDisplay(state, 10), @"settings suppresses terminal card");

    CGRect available = CGRectMake(12, 59, 366, 717);
    CGSize preferred = CGSizeMake(112, 56);
    NSArray<NSValue *> *corners = @[
        [NSValue valueWithPoint:NSMakePoint(0, 0)], [NSValue valueWithPoint:NSMakePoint(1, 0)],
        [NSValue valueWithPoint:NSMakePoint(0, 1)], [NSValue valueWithPoint:NSMakePoint(1, 1)]
    ];
    for (NSValue *value in corners) {
        NSPoint point = value.pointValue;
        CGPoint position = CGPointMake(point.x, point.y);
        CGRect frame = CSFriendRelationshipProgressFrame(available, preferred, position);
        Check(CGRectContainsRect(available, frame), @"drag corner remains inside available area");
        CheckPoint(CSFriendRelationshipProgressPosition(available, frame), position, @"drag corner round trips through saved normalized position");
    }
    CheckFrame(CSFriendRelationshipProgressFrame(available, preferred, CGPointMake(-4, 9)), CGRectMake(12, 720, 112, 56), @"stored out-of-range position clamps to safe edges");
    CheckPoint(CSFriendRelationshipProgressPosition(available, CGRectMake(-100, 900, 112, 56)), CGPointMake(0, 1), @"dragged frame beyond safe area clamps saved position");
    CheckFrame(CSFriendRelationshipProgressFrame(CGRectMake(5, 6, 80, 40), preferred, CGPointMake(1, 1)), CGRectMake(5, 6, 80, 40), @"narrow screen shrinks card to fit");
    CheckPoint(CSFriendRelationshipProgressPosition(CGRectMake(5, 6, 80, 40), CGRectMake(5, 6, 80, 40)), CGPointZero, @"no movement range saves zero position");
    CheckFrame(CSFriendRelationshipProgressFrame(available, preferred, CGPointMake(NAN, INFINITY)), CGRectMake(266, 59 + 661 * .45, 112, 56), @"nonfinite saved coordinates use right-side defaults");
    CheckFrame(CSFriendRelationshipProgressFrame(available, preferred, CGPointMake(-INFINITY, NAN)), CGRectMake(266, 59 + 661 * .45, 112, 56), @"negative infinity also uses default position");
    CheckFrame(CSFriendRelationshipProgressFrame(CGRectMake(NAN, INFINITY, -50, INFINITY), CGSizeMake(NAN, -3), CGPointMake(.5, .5)), CGRectZero, @"invalid available and preferred dimensions remain finite");
    CheckFrame(CSFriendRelationshipProgressFrame(available, CGSizeMake(INFINITY, NAN), CGPointZero), CGRectMake(12, 59, 0, 0), @"nonfinite preferred size safely collapses");
    CheckPoint(CSFriendRelationshipProgressPosition(available, CGRectMake(NAN, INFINITY, 112, 56)), CGPointZero, @"invalid drag frame cannot persist nonfinite coordinates");

    CGPoint saved = CGPointMake(.27, .73);
    CGRect portrait = CSFriendRelationshipProgressFrame(available, preferred, saved);
    CGPoint restored = CSFriendRelationshipProgressPosition(available, portrait);
    CGRect landscapeArea = CGRectMake(59, 12, 717, 366);
    CGRect landscape = CSFriendRelationshipProgressFrame(landscapeArea, preferred, restored);
    Check(CGRectContainsRect(landscapeArea, landscape), @"rotation keeps card inside landscape safe area");
    CheckPoint(CSFriendRelationshipProgressPosition(landscapeArea, landscape), saved, @"rotation preserves relative position");
    CGRect keyboardArea = CGRectMake(12, 59, 366, 300);
    CGRect aboveKeyboard = CSFriendRelationshipProgressFrame(keyboardArea, preferred, saved);
    Check(CGRectContainsRect(keyboardArea, aboveKeyboard), @"keyboard visible area contains relocated card");
    CheckPoint(CSFriendRelationshipProgressPosition(available, CSFriendRelationshipProgressFrame(available, preferred, saved)), saved, @"keyboard dismissal restores saved position");
    fprintf(stdout, "Friend relationship progress: %lu checks passed; presentation and geometry only.\n", (unsigned long)checks);
    return 0;
} }
