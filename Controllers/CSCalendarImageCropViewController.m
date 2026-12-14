#import "CSCalendarImageCropViewController.h"
#import "CSCalendarImageCropSource.h"
#import "CSCalendarImageStore.h"
#import "CSBackupBootstrap.h"
#import "CSGroupNativeBridge.h"

// The crop window is the scroll view's viewport. Its natural scroll limits
// keep the banner covered. The dimmed surrounding photo accepts gestures too.
@interface CSCalendarCropScrollView : UIScrollView
@end
@implementation CSCalendarCropScrollView
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(self.superview.bounds, [self convertPoint:point toView:self.superview]);
}
@end

@interface CSCalendarImageCropViewController () <UIScrollViewDelegate>
@property(nonatomic,strong) CSCalendarImageCropSource *source;
@property(nonatomic,copy) NSString *account;
@property(nonatomic) NSUInteger epoch;
@property(nonatomic,copy) void (^completion)(NSString *);
@property(nonatomic,strong) UIView *canvas;
@property(nonatomic,strong) CSCalendarCropScrollView *scroll;
@property(nonatomic,strong) UIImageView *photo;
@property(nonatomic,strong) CAShapeLayer *shade, *grid;
@property(nonatomic,strong) UILabel *titleLabel, *hint;
@property(nonatomic,strong) UIButton *cancel, *done, *rotate, *reset;
@property(nonatomic) BOOL saving;
@end

@implementation CSCalendarImageCropViewController
- (instancetype)initWithSource:(CSCalendarImageCropSource *)source account:(NSString *)account completion:(void (^)(NSString *))completion {
    if ((self = [super init])) {
        _source = source;
        _account = account.copy;
        _epoch = CSBackupAccountEpoch();
        _completion = [completion copy];
        self.modalPresentationStyle = UIModalPresentationFullScreen;
    }
    return self;
}

- (BOOL)validAccount {
    return self.epoch == CSBackupAccountEpoch() && CSBackupIsReady() && !CSBackupAccountIsSuspended() &&
        [self.account isEqual:CSGroupCurrentAccountID()];
}

- (void)accountChanged:(NSNotification *)note {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (![self validAccount]) [self close];
    });
}

- (UIButton *)button:(NSString *)title icon:(NSString *)icon action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    button.tintColor = UIColor.whiteColor;
    if (icon) [button setImage:[UIImage systemImageNamed:icon] forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:button];
    return button;
}

- (UILabel *)label:(NSString *)text size:(CGFloat)size {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:size weight:UIFontWeightMedium];
    label.textAlignment = NSTextAlignmentCenter;
    label.textColor = UIColor.whiteColor;
    [self.view addSubview:label];
    return label;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = UIColor.blackColor;
    self.cancel = [self button:@"取消" icon:nil action:@selector(close)];
    self.done = [self button:@"完成" icon:nil action:@selector(save)];
    self.done.backgroundColor = [UIColor colorWithRed:.03 green:.72 blue:.36 alpha:1];
    self.done.layer.cornerRadius = 8;
    self.rotate = [self button:@"  旋转" icon:@"rotate.right" action:@selector(rotatePhoto)];
    self.reset = [self button:@"  重置" icon:@"arrow.counterclockwise" action:@selector(resetPhoto)];
    self.titleLabel = [self label:@"调整图片区域" size:17];
    self.hint = [self label:@"拖动调整位置，双指或双击缩放" size:14];
    self.hint.textColor = UIColor.lightGrayColor;
    self.canvas = [UIView new];
    self.canvas.clipsToBounds = YES;
    [self.view addSubview:self.canvas];
    self.scroll = [CSCalendarCropScrollView new];
    self.scroll.delegate = self;
    self.scroll.clipsToBounds = NO;
    self.scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.scroll.bounces = self.scroll.bouncesZoom = NO;
    self.scroll.showsVerticalScrollIndicator = self.scroll.showsHorizontalScrollIndicator = NO;
    [self.canvas addSubview:self.scroll];
    self.photo = [UIImageView new];
    [self.scroll addSubview:self.photo];
    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(doubleTap:)];
    doubleTap.numberOfTapsRequired = 2;
    [self.scroll addGestureRecognizer:doubleTap];
    self.shade = [CAShapeLayer layer];
    self.shade.fillRule = kCAFillRuleEvenOdd;
    self.shade.fillColor = [UIColor.blackColor colorWithAlphaComponent:.62].CGColor;
    self.shade.strokeColor = UIColor.whiteColor.CGColor;
    self.shade.lineWidth = 1;
    [self.canvas.layer addSublayer:self.shade];
    self.grid = [CAShapeLayer layer];
    self.grid.strokeColor = [UIColor.whiteColor colorWithAlphaComponent:.8].CGColor;
    self.grid.lineWidth = .5;
    [self.canvas.layer addSublayer:self.grid];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(accountChanged:) name:@"CSBackupAccountChanged" object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(accountChanged:) name:UIApplicationDidBecomeActiveNotification object:nil];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect safe = self.view.safeAreaLayoutGuide.layoutFrame;
    CGFloat x = CGRectGetMinX(safe), y = CGRectGetMinY(safe), w = CGRectGetWidth(safe), bottom = CGRectGetMaxY(safe);
    self.cancel.frame = CGRectMake(x+4,y,66,48);
    self.done.frame = CGRectMake(x+w-74,y+7,60,34);
    self.titleLabel.frame = CGRectMake(x+75,y,w-150,48);
    self.rotate.frame = CGRectMake(x+w/4-50,bottom-48,100,44);
    self.reset.frame = CGRectMake(x+w*3/4-50,bottom-48,100,44);
    self.hint.frame = CGRectMake(x,bottom-85,w,34);
    CGRect area = CGRectMake(x,y+55,w,MAX(1,bottom-140-y));
    if (self.saving || CGRectEqualToRect(self.canvas.frame,area) || w <= 32) return;
    [self captureSelection];
    self.canvas.frame = area;
    CGFloat cw = MIN(w-32, CGRectGetHeight(area) * CSCalendarCropAspect());
    CGFloat ch = cw / CSCalendarCropAspect();
    CGRect window = CGRectMake((w-cw)/2,(CGRectGetHeight(area)-ch)/2,cw,ch);
    self.scroll.frame = window;
    self.shade.frame = self.canvas.bounds;
    UIBezierPath *path = [UIBezierPath bezierPathWithRect:CGRectInset(self.canvas.bounds,-2,-2)];
    [path appendPath:[UIBezierPath bezierPathWithRect:window]];
    self.shade.path = path.CGPath;
    UIBezierPath *guides = [UIBezierPath bezierPath];
    for (NSInteger i=1; i<=2; i++) {
        [guides moveToPoint:CGPointMake(cw*i/3,0)];
        [guides addLineToPoint:CGPointMake(cw*i/3,ch)];
        [guides moveToPoint:CGPointMake(0,ch*i/3)];
        [guides addLineToPoint:CGPointMake(cw,ch*i/3)];
    }
    self.grid.frame = window;
    self.grid.path = guides.CGPath;
    [self setPhoto];
}

- (void)setPhoto {
    UIImageOrientation turns[] = {UIImageOrientationUp,UIImageOrientationRight,UIImageOrientationDown,UIImageOrientationLeft};
    UIImage *image = [UIImage imageWithCGImage:self.source.image scale:1 orientation:turns[self.source.turns%4]];
    self.scroll.minimumZoomScale = MIN(1,self.scroll.minimumZoomScale);
    self.scroll.maximumZoomScale = MAX(1,self.scroll.maximumZoomScale);
    self.scroll.zoomScale = 1;
    self.photo.image = image;
    self.photo.frame = (CGRect){CGPointZero,image.size};
    self.scroll.contentSize = image.size;
    CGFloat minimum = MAX(self.scroll.bounds.size.width/image.size.width, self.scroll.bounds.size.height/image.size.height);
    self.scroll.maximumZoomScale = MAX(1,minimum*8);
    self.scroll.minimumZoomScale = minimum;
    self.scroll.maximumZoomScale = minimum*8;
    self.scroll.zoomScale = minimum*self.source.zoom;
    CGPoint center = self.source.centerFraction;
    CGRect rect = CSCalendarCropRect(image.size,CGPointMake(center.x*image.size.width,center.y*image.size.height),self.source.zoom);
    self.scroll.contentOffset = CGPointMake(rect.origin.x*self.scroll.zoomScale,rect.origin.y*self.scroll.zoomScale);
    [self showGrid];
}

- (CGRect)captureSelection {
    if (!self.photo.image || self.scroll.minimumZoomScale <= 0) return CGRectZero;
    CGSize size = self.photo.image.size;
    CGFloat scale = self.scroll.zoomScale;
    CGPoint center = CGPointMake(CGRectGetMidX(self.scroll.bounds)/scale,CGRectGetMidY(self.scroll.bounds)/scale);
    self.source.zoom = MIN(8,MAX(1,scale/self.scroll.minimumZoomScale));
    CGRect rect = CSCalendarCropRect(size, center, self.source.zoom);
    self.source.centerFraction = CGPointMake(CGRectGetMidX(rect)/size.width, CGRectGetMidY(rect)/size.height);
    return rect;
}

- (void)rotatePhoto {
    [self captureSelection];
    self.source.turns = (self.source.turns+1)%4;
    self.source.centerFraction = CGPointMake(1-self.source.centerFraction.y,self.source.centerFraction.x);
    [self setPhoto];
}

- (void)resetPhoto {
    self.source.turns = 0;
    self.source.zoom = 1;
    self.source.centerFraction = CGPointMake(.5,.5);
    [self setPhoto];
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView { return self.photo; }
- (void)scrollViewDidScroll:(UIScrollView *)scrollView { [self showGrid]; }
- (void)scrollViewDidZoom:(UIScrollView *)scrollView { [self showGrid]; }
- (void)showGrid {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(fadeGrid) object:nil];
    self.grid.opacity = 1;
    [self performSelector:@selector(fadeGrid) withObject:nil afterDelay:.75];
}
- (void)fadeGrid { self.grid.opacity = 0; }

- (void)doubleTap:(UITapGestureRecognizer *)gesture {
    CGFloat scale = self.scroll.minimumZoomScale;
    if (self.scroll.zoomScale > scale*1.01) {
        [self.scroll setZoomScale:scale animated:YES];
    } else {
        CGPoint point = [gesture locationInView:self.photo];
        CGRect rect = CSCalendarCropRect(self.photo.image.size,point,2);
        [self.scroll zoomToRect:rect animated:YES];
    }
}

- (void)close {
    self.completion = nil;
    self.canvas.hidden = YES;
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)save {
    if (self.saving || !self.photo.image) return;
    if (![self validAccount]) { [self close]; return; }
    CGRect crop = [self captureSelection];
    if (CGRectIsEmpty(crop)) return;
    self.saving = YES;
    self.view.userInteractionEnabled = NO;
    [self.done setTitle:@"保存中" forState:UIControlStateNormal];
    UIImage *image = self.photo.image;
    CSCalendarImageCropSource *source = self.source;
    NSString *account = self.account;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        @autoreleasepool {
            UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
            format.scale = 1;
            format.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
            UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(1440,344) format:format];
            NSData *png = [renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *context) {
                CGFloat ratio = 1440/crop.size.width;
                [image drawInRect:CGRectMake(-crop.origin.x*ratio,-crop.origin.y*ratio,image.size.width*ratio,image.size.height*ratio)];
            }];
            NSError *error = nil;
            NSString *path = [CSCalendarImageStore storeImageData:png error:&error];
            if (path && ![source saveForBanner:path account:account error:&error]) {
                [CSCalendarImageStore removeImageAtPath:path error:nil];
                path = nil;
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                self.saving = NO;
                [self.view setNeedsLayout];
                self.view.userInteractionEnabled = YES;
                [self.done setTitle:@"完成" forState:UIControlStateNormal];
                if (!self.completion || ![self validAccount] || !self.view.window) {
                    if (path) {
                        [CSCalendarImageCropSource removeForBanner:path];
                        [CSCalendarImageStore removeImageAtPath:path error:nil];
                    }
                    if (self.completion) [self close];
                    return;
                }
                if (path) {
                    void (^finish)(NSString *) = self.completion;
                    self.completion = nil;
                    [self dismissViewControllerAnimated:YES completion:^{ finish(path); }];
                    return;
                }
                UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"保存失败"
                    message:error.localizedDescription ?: @"无法保存所选区域，原图已保留。" preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
                [self presentViewController:alert animated:YES completion:nil];
            });
        }
    });
}
@end
