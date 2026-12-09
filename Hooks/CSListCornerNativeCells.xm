#import "CSListCornerNativeCells.h"
#import <objc/runtime.h>

%group CSNativeListCards
%hook MMTableViewCell
- (void)configureRedesignCardWithHorizontalInset:(CGFloat)inset isFirstRow:(BOOL)first isLastRow:(BOOL)last showsSeparator:(BOOL)separator separatorLeadingInset:(CGFloat)leading backgroundColor:(UIColor *)color {
    UITableViewCell *cell = (UITableViewCell *)self;
    CSListCornerNativeArguments arguments = {inset, leading, first, last, separator};
    if (!CSListCornerNativeBeginNative(cell, &arguments, &color)) { %orig; return; }
    @try { %orig(arguments.inset, arguments.first, arguments.last, arguments.separator, arguments.leading, color); }
    @finally { CSListCornerNativeEndNative(cell); }
}
- (void)layoutRedesignCardSubviews { %orig; CSListCornerNativeRepairCardLayout((UITableViewCell *)self); }
- (void)layoutRedesignSelectionBackground { %orig; CSListCornerNativeRepairSelection((UITableViewCell *)self); }
%end
%end

%group CSNativeListSeparator
%hook MMTableViewCell
- (void)setCustomSeparatorLineEdges:(NSUInteger)edges topInset:(UIEdgeInsets)top bottomInset:(UIEdgeInsets)bottom separatorColor:(UIColor *)color {
    edges = CSListCornerNativeSeparatorEdges((UITableViewCell *)self, edges, top, bottom, color);
    %orig(edges, top, bottom, color);
}
%end
%end

%group CSNativeListReuse
%hook MMTableViewCell
- (void)prepareForReuse { CSListCornerNativePrepareForReuse((UITableViewCell *)self); %orig; }
%end
%end

// These classes lay their content out after their superclass. Repair the known item only.
%group CSNativeListMainItem
%hook NewMainFrameCell
- (void)layoutItemView { %orig; CSListCornerNativeRepairItem((UITableViewCell *)self); }
%end
%end
%group CSNativeListMainPaint
%hook NewMainFrameCell
- (void)updateCellBackground:(id)value { %orig; CSListCornerNativeRepairCellPaint((UITableViewCell *)self); }
%end
%end
%group CSNativeListFakeItem
%hook FakeMainFrameCell
- (void)layoutSubviews {
    %orig;
    CSListCornerNativeRepairCellPaint((UITableViewCell *)self);
    CSListCornerNativeRepairItem((UITableViewCell *)self);
}
%end
%end
%group CSNativeListBannerItem
%hook MainFrameBannerCell
- (void)layoutSubviews {
    %orig;
    // The banner applies its own backgroundView color after the base card layout.
    CSListCornerNativeRepairCellPaint((UITableViewCell *)self);
    CSListCornerNativeRepairItem((UITableViewCell *)self);
}
%end
%end
%group CSNativeListContactsItem
%hook NewContactsItemCell
- (void)layoutSubviews { %orig; CSListCornerNativeRepairItem((UITableViewCell *)self); }
%end
%end

@protocol CSNativeListCellHookABI <NSObject>
- (void)configureRedesignCardWithHorizontalInset:(CGFloat)inset isFirstRow:(BOOL)first isLastRow:(BOOL)last showsSeparator:(BOOL)separator separatorLeadingInset:(CGFloat)leading backgroundColor:(UIColor *)color;
- (void)layoutRedesignCardSubviews;
- (void)layoutRedesignSelectionBackground;
- (void)prepareForReuse;
- (void)setCustomSeparatorLineEdges:(NSUInteger)edges topInset:(UIEdgeInsets)top bottomInset:(UIEdgeInsets)bottom separatorColor:(UIColor *)color;
- (void)layoutItemView;
- (void)updateCellBackground:(id)value;
- (void)layoutSubviews;
@end

static BOOL CSNativeListCanInstall(Class type, SEL selector) {
    if (!type) return NO;
    Method method = class_getInstanceMethod(type, selector);
    struct objc_method_description signature = protocol_getMethodDescription(@protocol(CSNativeListCellHookABI), selector, YES, YES);
    if (!method || !signature.types || strcmp(method_getTypeEncoding(method), signature.types)) return NO;
    if (class_getInstanceMethod(class_getSuperclass(type), selector) == method) {
        class_addMethod(type, selector, method_getImplementation(method), method_getTypeEncoding(method));
    }
    return YES;
}

void CSListCornerNativeInstallCellHooks(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (!CSListCornerNativeSupportsHost()) return;
        Class cell = NSClassFromString(@"MMTableViewCell");
        CSNativeListCanInstall(cell, @selector(configureRedesignCardWithHorizontalInset:isFirstRow:isLastRow:showsSeparator:separatorLeadingInset:backgroundColor:));
        CSNativeListCanInstall(cell, @selector(layoutRedesignCardSubviews));
        CSNativeListCanInstall(cell, @selector(layoutRedesignSelectionBackground));
        %init(CSNativeListCards);
        if (CSNativeListCanInstall(cell, @selector(setCustomSeparatorLineEdges:topInset:bottomInset:separatorColor:))) { %init(CSNativeListSeparator); }
        if (CSNativeListCanInstall(cell, @selector(prepareForReuse))) { %init(CSNativeListReuse); }
        Class main = NSClassFromString(@"NewMainFrameCell");
        if (CSNativeListCanInstall(main, @selector(layoutItemView))) { %init(CSNativeListMainItem); }
        if (CSNativeListCanInstall(main, @selector(updateCellBackground:))) { %init(CSNativeListMainPaint); }
        if (CSNativeListCanInstall(NSClassFromString(@"FakeMainFrameCell"), @selector(layoutSubviews))) { %init(CSNativeListFakeItem); }
        if (CSNativeListCanInstall(NSClassFromString(@"MainFrameBannerCell"), @selector(layoutSubviews))) { %init(CSNativeListBannerItem); }
        if (CSNativeListCanInstall(NSClassFromString(@"NewContactsItemCell"), @selector(layoutSubviews))) { %init(CSNativeListContactsItem); }
    });
}
