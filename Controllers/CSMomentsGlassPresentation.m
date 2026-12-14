#import "CSMomentsGlassPresentation.h"
#import <QuartzCore/QuartzCore.h>

@implementation CSMomentsGlassPresentation {
    __weak UINavigationItem *_item;
    __weak UIScrollView *_feed;
    BOOL _previousEdgeHidden;
    NSMapTable<UIView *,NSArray *> *_masks;
    NSMutableDictionary<NSString *,NSArray *> *_appearances;
}

- (void)applyToOwner:(UIViewController *)owner feed:(UIScrollView *)feed {
    UINavigationItem *item=owner.navigationItem;
    if(!item || !feed)return;
    if(item!=_item || feed!=_feed) {
        [self restore];
        _item=item;
        _feed=feed;
        _masks=[NSMapTable weakToStrongObjectsMapTable];
        _appearances=[NSMutableDictionary dictionary];
        if(@available(iOS 26.0,*))_previousEdgeHidden=feed.topEdgeEffect.hidden;
    }
    if(@available(iOS 26.0,*)) {
        if(!feed.topEdgeEffect.hidden)feed.topEdgeEffect.hidden=YES;
    }
    // Keep the host's button appearances. UIKit selects a different background
    // when the feed leaves the scroll edge or the phone rotates.
    UINavigationBar *bar=owner.navigationController.navigationBar;
    for(NSString *key in @[@"compactScrollEdgeAppearance",@"scrollEdgeAppearance",@"compactAppearance",@"standardAppearance"]) {
        UINavigationBarAppearance *current=[item valueForKey:key];
        NSArray *state=_appearances[key];
        if(state && current==state[1])continue;
        UINavigationBarAppearance *source=current ?: [bar valueForKey:key] ?: item.standardAppearance ?: bar.standardAppearance;
        UINavigationBarAppearance *clear=[source copy] ?: [UINavigationBarAppearance new];
        [clear configureWithTransparentBackground];
        clear.titleTextAttributes=@{NSForegroundColorAttributeName:UIColor.clearColor};
        clear.largeTitleTextAttributes=clear.titleTextAttributes;
        [item setValue:clear forKey:key];
        _appearances[key]=@[current ?: NSNull.null,[item valueForKey:key]];
    }
    [self suppressDecoration:item.titleView];
}

// WeChat animates hidden and alpha again on fast scroll. A transparent mask
// stays in place throughout that animation without taking over the buttons.
- (void)suppressDecoration:(UIView *)view {
    if(![view isKindOfClass:UIView.class] || [view isKindOfClass:UINavigationBar.class] ||
       view==_feed || [view isKindOfClass:UIButton.class])return;
    NSArray *state=[_masks objectForKey:view];
    if(state && view.layer.mask==state[1])return;
    CALayer *empty=[CALayer layer];
    empty.frame=view.bounds;
    [_masks setObject:@[view.layer.mask ?: NSNull.null,empty] forKey:view];
    view.layer.mask=empty;
}

- (void)restore {
    for(UIView *view in _masks) {
        NSArray *state=[_masks objectForKey:view];
        if(view.layer.mask==state[1])view.layer.mask=state[0]==NSNull.null ? nil : state[0];
    }
    for(NSString *key in _appearances) {
        NSArray *state=_appearances[key];
        if([_item valueForKey:key]==state[1])[_item setValue:state[0]==NSNull.null ? nil : state[0] forKey:key];
    }
    if(@available(iOS 26.0,*)) {
        if(_feed.topEdgeEffect.hidden)_feed.topEdgeEffect.hidden=_previousEdgeHidden;
    }
    _item=nil;
    _feed=nil;
    _masks=nil;
    _appearances=nil;
}
@end
