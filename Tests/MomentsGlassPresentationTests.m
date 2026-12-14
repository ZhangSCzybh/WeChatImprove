#import "CSMomentsGlassPresentation.h"
#import <QuartzCore/QuartzCore.h>

int main(void) {
    @autoreleasepool {
        UIViewController *owner=[UIViewController new];
        UINavigationItem *item=owner.navigationItem;
        item.titleView=[UILabel new];
        item.title=@"朋友圈";
        UIScrollView *feed=[UIScrollView new];
        UIView *background=[[UIView alloc] initWithFrame:CGRectMake(0,0,430,113)];
        CALayer *original=[CALayer layer];
        background.layer.mask=original;
        UIButton *camera=[UIButton new];
        item.rightBarButtonItem=[[UIBarButtonItem alloc] initWithCustomView:camera];
        UINavigationBarAppearance *opaque=[UINavigationBarAppearance new];
        [opaque configureWithOpaqueBackground];
        item.standardAppearance=opaque;
        CSMomentsGlassPresentation *state=[CSMomentsGlassPresentation new];
        [state applyToOwner:owner feed:feed];
        [state suppressDecoration:background];
        [state suppressDecoration:camera];
        CALayer *mask=background.layer.mask;
        assert(mask && mask!=original && !camera.layer.mask);
        for(int i=0;i<12;i++) {
            item.titleView.hidden=NO;
            item.titleView.alpha=1;
            background.alpha=1;
            if(i==6)item.standardAppearance=opaque;
            [state applyToOwner:owner feed:feed];
            [state suppressDecoration:background];
            assert(background.layer.mask==mask && item.titleView.layer.mask);
            assert(!item.standardAppearance.backgroundEffect && !item.scrollEdgeAppearance.backgroundEffect);
            assert(item.rightBarButtonItem.customView==camera);
        }
        CALayer *replacement=[CALayer layer];
        item.titleView.layer.mask=replacement;
        [state restore];
        assert(item.titleView.layer.mask==replacement && background.layer.mask==original);
        assert(!item.scrollEdgeAppearance && item.standardAppearance);
        puts("Moments UIKit glass presentation passed");
    }
}
