#import "CSListCornerNativeCells.h"
#import "CSListCornerNativePages.h"
#import "CSBackupBootstrap.h"

%ctor {
    CSBackupWhenReady(^{
        if (!CSListCornerNativeSupportsHost()) return;
        CSListCornerNativeInstallCellHooks();
        CSListCornerNativeInstallPageHooks();
    });
}
