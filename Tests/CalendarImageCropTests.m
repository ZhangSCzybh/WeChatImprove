#import "CSCalendarImageCropSource.h"
#import "CSCalendarImageStore.h"
#import <ImageIO/ImageIO.h>

static NSURL *root;
@interface TempCrop : CSCalendarImageCropSource
@end
@implementation TempCrop
+ (NSURL *)sourceDirectory { return [root URLByAppendingPathComponent:@"sources" isDirectory:YES]; }
@end

int main(int argc, char **argv) { @autoreleasepool {
    NSCAssert(argc==2,@"isolated source directory");
    root=[NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]] isDirectory:YES];
    for (NSValue *value in @[[NSValue valueWithSize:NSMakeSize(100,300)], [NSValue valueWithSize:NSMakeSize(750,120)],
                             [NSValue valueWithSize:NSMakeSize(360,86)], [NSValue valueWithSize:NSMakeSize(1,1)]]) {
        CGSize size=value.sizeValue;
        for (int zoom=0;zoom<=10;zoom++)
            for (int x=-1;x<=3;x++) for (int y=-1;y<=3;y++) {
                CGRect result=CSCalendarCropRect(size,CGPointMake(size.width*x/2,size.height*y/2),zoom);
                NSCAssert(CGRectGetMinX(result)>=0 && CGRectGetMinY(result)>=0 &&
                          CGRectGetMaxX(result)<=size.width+.0001 && CGRectGetMaxY(result)<=size.height+.0001,@"bounds");
                NSCAssert(fabs(result.size.width/result.size.height-CSCalendarCropAspect())<.00001,@"fixed aspect");
            }
    }
    CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
    CGContextRef canvas=CGBitmapContextCreate(NULL,160,460,8,0,rgb,(CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(rgb);
    CGContextSetRGBFillColor(canvas,.25,.6,.9,1);
    CGContextFillRect(canvas,CGRectMake(0,0,160,460));
    CGImageRef photo=CGBitmapContextCreateImage(canvas);
    CGContextRelease(canvas);
    NSURL *url=[root URLByAppendingPathComponent:@"photo.png"];
    CGImageDestinationRef dest=CGImageDestinationCreateWithURL((__bridge CFURLRef)url,CFSTR("public.png"),1,NULL);
    CGImageDestinationAddImage(dest,photo,NULL);
    NSCAssert(CGImageDestinationFinalize(dest),@"sample picture");
    CFRelease(dest);
    CGImageRelease(photo);
    NSError *error=nil;
    TempCrop *source=[TempCrop sourceAtURL:url error:&error];
    NSCAssert(source && !error && source.zoom==1 && source.centerFraction.x==.5,@"default crop");
    source.zoom=2.5;source.centerFraction=CGPointMake(.25,.65);source.turns=3;
    NSString *name=[NSString stringWithFormat:@"backup_%@%@.png",CSCalendarImageStore.imageNamePrefix,
                    [@"" stringByPaddingToLength:64-CSCalendarImageStore.imageNamePrefix.length withString:@"a" startingAtIndex:0]];
    // This identifier is checked by the production path validator, but the
    // actual image and source writes only go to the temporary test directory.
    NSString *banner=[CSCalendarImageStore.resourceDirectoryURL URLByAppendingPathComponent:name].path;
    NSCAssert([source saveForBanner:banner account:@"a" error:&error],@"save %@",error);
    NSCAssert(![TempCrop sourceForBanner:banner account:@"b"],@"account isolation");
    NSCAssert(![TempCrop sourceForBanner:[banner stringByReplacingOccurrencesOfString:@"aaaa.png" withString:@"bbbb.png"] account:@"a"],@"different banner");
    NSCAssert(![TempCrop sourceForBanner:@"/tmp/other.png" account:@"a"],@"unmanaged source");
    TempCrop *again=[TempCrop sourceForBanner:banner account:@"a"];
    NSCAssert(again && again.zoom==2.5 && again.turns==3 && again.centerFraction.y==.65,@"selection retained");
    NSCAssert(CGImageGetWidth(again.image)==160 && CGImageGetHeight(again.image)==460,@"full source orientation retained");
    [TempCrop removeForBanner:banner];
    NSCAssert(![TempCrop sourceForBanner:banner account:@"a"],@"removal");
    puts("Calendar crop passed: 1100 geometry combinations and local source lifecycle");
    return 0;
} }
