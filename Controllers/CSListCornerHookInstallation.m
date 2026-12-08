#import "CSListCornerHookInstallation.h"
#import <objc/runtime.h>

void CSListCornerPrepareSessionHeaderHooks(void) {
    Class owner=NSClassFromString(@"NewMainFrameViewController");
    if (!owner) return;
    for (NSString *name in @[@"tableView:heightForHeaderInSection:",@"tableView:viewForHeaderInSection:"]) {
        SEL selector=NSSelectorFromString(name);
        Method original=class_getInstanceMethod(owner,selector);
        IMP implementation=original ? method_getImplementation(original) : NULL;
        const char *types=original ? method_getTypeEncoding(original) : NULL;
        if (!implementation || !types || !types[0]) continue;
        // Adding an inherited slot never replaces an existing local method.
        class_addMethod(owner,selector,implementation,types);
    }
}
