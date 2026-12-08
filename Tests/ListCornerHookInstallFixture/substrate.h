#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#ifdef __cplusplus
extern "C" {
#endif
void MSHookMessageEx(Class owner, SEL selector, IMP replacement, IMP *original);
#ifdef __cplusplus
}
#endif
