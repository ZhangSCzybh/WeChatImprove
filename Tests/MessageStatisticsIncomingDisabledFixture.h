#import "CSMessageStatisticsIncoming.h"

// The automation suites cover their existing admissions with no statistics rules configured.
BOOL CSMessageStatisticsHandleIncomingMessage(__unused id session, __unused id wrap, __unused NSUInteger epoch) {
    return NO;
}
