#import "../Controllers/CSBackupBootstrap.h"
#import <UIKit/UIKit.h>
#import "CSInputTextStyle.h"
#import "CSInputTextGesture.h"

@interface BaseMsgContentViewController : UIViewController @end
@interface MMTransparentButton : UIButton @end
@interface MMGrowTextView : UIView @end
@interface MMInputToolView : UIView @end

// Scope styles to the owning chat instead of a process-wide "in chat" flag.
%hook BaseMsgContentViewController
- (void)viewWillAppear:(BOOL)animated { %orig; CSInputTextStyleChatVisibility(self, YES); CSInputTextGestureChatVisibility(self, YES); }
- (void)viewWillDisappear:(BOOL)animated { CSInputTextGestureChatVisibility(self, NO); CSInputTextStyleChatVisibility(self, NO); %orig; }
%end

%hook MMGrowTextView
- (void)layoutSubviews { %orig; CSInputTextStyleApply(self); CSInputTextGestureApplyGrow(self); }
- (void)didMoveToWindow { %orig; CSInputTextStyleApply(self); CSInputTextGestureApplyGrow(self); }
- (void)didMoveToSuperview { %orig; CSInputTextStyleApply(self); CSInputTextGestureApplyGrow(self); }
- (void)traitCollectionDidChange:(UITraitCollection *)previous { %orig; CSInputTextStyleApply(self); }

// Keep the latest native placeholder for disable/leave-chat restoration. A depth
// guard in the adapter prevents recursive application through native setters.
- (void)setPlaceHolder:(NSString *)text {
    CSInputTextStyleNativeBegin(self, CSInputTextNativePlain, text);
    @try { %orig; } @finally { CSInputTextStyleNativeEnd(self); }
}
- (void)setAttributePlaceholder:(NSAttributedString *)text {
    CSInputTextStyleNativeBegin(self, CSInputTextNativeAttributed, text);
    @try { %orig; } @finally { CSInputTextStyleNativeEnd(self); }
}
- (void)setPlaceHolderColor:(UIColor *)color {
    CSInputTextStyleNativeBegin(self, CSInputTextNativeColor, color);
    @try { %orig; } @finally { CSInputTextStyleNativeEnd(self); }
}
- (void)setPlaceHolderMultiLine:(BOOL)multiline {
    CSInputTextStyleNativeBegin(self, CSInputTextNativeMultiline, @(multiline));
    @try { %orig; } @finally { CSInputTextStyleNativeEnd(self); }
}
- (void)setPlaceholder:(NSString *)text animated:(BOOL)animated {
    CSInputTextStyleNativeBegin(self, CSInputTextNativePlain, text);
    @try { %orig; } @finally { CSInputTextStyleNativeEnd(self); }
}
- (void)setAttributedPlaceholder:(NSAttributedString *)text animated:(BOOL)animated {
    CSInputTextStyleNativeBegin(self, CSInputTextNativeAttributed, text);
    @try { %orig; } @finally { CSInputTextStyleNativeEnd(self); }
}
%end

%hook MMInputToolView
- (void)layoutSubviews { %orig; CSInputTextStyleApplyTool(self); CSInputTextGestureApplyTool(self); }
- (void)didMoveToWindow { %orig; CSInputTextStyleApplyTool(self); CSInputTextGestureApplyTool(self); }
- (void)updateToolViewHeight:(BOOL)animated { %orig; CSInputTextStyleApplyTool(self); CSInputTextGestureApplyTool(self); }
- (void)onWillAppear { %orig; CSInputTextStyleApplyTool(self); CSInputTextGestureApplyTool(self); }
- (void)onViewDidInit { %orig; CSInputTextStyleApplyTool(self); CSInputTextGestureApplyTool(self); }
- (void)setInputMode:(unsigned long long)mode animated:(BOOL)animated { %orig; CSInputTextStyleApplyTool(self); }
%end

%hook MMTransparentButton
- (void)setTitle:(NSString *)title forState:(UIControlState)state {
    %orig(CSInputTextStyleRecordTitle(self, title, state), state);
}
- (void)setAttributedTitle:(NSAttributedString *)title forState:(UIControlState)state {
    %orig(CSInputTextStyleRecordAttributedTitle(self, title, state), state);
}
- (void)setHighlighted:(BOOL)highlighted { %orig; CSInputTextStyleRecordStateChanged(self); }
- (void)setEnabled:(BOOL)enabled { %orig; CSInputTextStyleRecordStateChanged(self); }
%end

%ctor {
    CSBackupWhenReady(^{
        CSInputTextStyleInstall(NSUserDefaults.standardUserDefaults);
        %init;
    });
}
