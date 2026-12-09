#import "CSClientGuard.h"

NS_ASSUME_NONNULL_BEGIN
#ifdef __cplusplus
extern "C" {
#endif
/// Complete method identities and their ABI contract. A shared interface may own
/// more than one capability; encodings and installation metadata are kept once.
/// minimumHostVersion sets a version floor; accompanying hostVersion/hostBuild
/// identify the evidence sample rather than restricting installation to a build.
NSArray<NSDictionary *> *CSClientGuardAllInterfaces(void);
NSArray<NSDictionary *> *CSClientGuardInterfacesForCapability(CSClientGuardCapability capability);
NSDictionary * _Nullable CSClientGuardInterfaceForIdentity(NSString *identity);
/// Owns the block-created replacement, including when a registry or ABI check
/// rejects installation. Preserves the predecessor through the shared installer.
BOOL CSClientGuardInstallRegisteredHook(NSString *identity, IMP replacement,
    IMP _Nullable * _Nonnull original);

NSArray<NSDictionary *> *CSClientGuardFileInterfaces(void);
NSArray<NSDictionary *> *CSClientGuardSecurityInterfaces(void);
NSArray<NSDictionary *> *CSClientGuardIdentityInterfaces(void);
void CSClientGuardInstallFileHooks(void);
void CSClientGuardInstallSecurityHooks(void);
void CSClientGuardInstallIdentityHooks(void);
#ifdef __cplusplus
}
#endif
NS_ASSUME_NONNULL_END
