#import "RYTThumbnailView.h"
#import "RYTAPI.h"
#import <ImageIO/ImageIO.h>
#import <objc/runtime.h>

static char RYTImageTaskKey;
static char RYTImageRequestKey;

static NSCache *RYTThumbnailCache(void) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSCache new];
        cache.totalCostLimit = 8 * 1024 * 1024;
        cache.countLimit = 96;
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidReceiveMemoryWarningNotification
            object:nil queue:nil usingBlock:^(NSNotification *note) { [cache removeAllObjects]; }];
    });
    return cache;
}

static dispatch_queue_t RYTThumbnailDecoder(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("com.taisen.retroyt.thumbnail", DISPATCH_QUEUE_SERIAL); });
    return queue;
}

static UIImage *RYTDecodeThumbnail(NSData *data, NSUInteger pixels) {
    if (!data.length || data.length > 4 * 1024 * 1024) return nil;
    NSDictionary *sourceOptions = @{(id)kCGImageSourceShouldCache: @NO};
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data,
                                                         (__bridge CFDictionaryRef)sourceOptions);
    if (!source) return nil;
    NSDictionary *options = @{(id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (id)kCGImageSourceShouldCacheImmediately: @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize: @(pixels)};
    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (!image) return nil;
    UIImage *thumbnail = [UIImage imageWithCGImage:image];
    CGImageRelease(image);
    return thumbnail;
}

@implementation UIImageView (RYTLoad)

- (void)ryt_cancelLoad {
    NSURLSessionDataTask *task = objc_getAssociatedObject(self, &RYTImageTaskKey);
    [task cancel];
    objc_setAssociatedObject(self, &RYTImageTaskKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(self, &RYTImageRequestKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)ryt_loadURL:(NSString *)urlString maxPixels:(NSUInteger)pixels {
    [self ryt_cancelLoad];
    self.image = nil;
    if (!urlString.length) return;
    if ([urlString hasPrefix:@"//"]) urlString = [@"https:" stringByAppendingString:urlString];
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url.host.length || ![url.scheme.lowercaseString isEqualToString:@"https"]) return;

    NSString *key = [NSString stringWithFormat:@"%lu:%@", (unsigned long)pixels, urlString];
    NSCache *cache = RYTThumbnailCache();
    UIImage *cached = [cache objectForKey:key];
    if (cached) {
        self.image = cached;
        return;
    }

    NSObject *requestID = [NSObject new];
    objc_setAssociatedObject(self, &RYTImageRequestKey, requestID, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url
        cachePolicy:NSURLRequestUseProtocolCachePolicy timeoutInterval:20];
    [request setValue:@"image/jpeg,image/png,image/*;q=0.8" forHTTPHeaderField:@"Accept"];
    [request setValue:@"https://www.youtube.com/" forHTTPHeaderField:@"Referer"];
    __weak UIImageView *weakView = self;
    NSURLSessionDataTask *task = [[RYTAPI session] dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        dispatch_async(dispatch_get_main_queue(), ^{
            UIImageView *view = weakView;
            if (!view || objc_getAssociatedObject(view, &RYTImageRequestKey) != requestID) return;
            objc_setAssociatedObject(view, &RYTImageTaskKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (error || status != 200) return;
            dispatch_async(RYTThumbnailDecoder(), ^{
                UIImage *image = [cache objectForKey:key] ?: RYTDecodeThumbnail(data, pixels);
                if (!image) return;
                NSUInteger cost = CGImageGetBytesPerRow(image.CGImage) * CGImageGetHeight(image.CGImage);
                [cache setObject:image forKey:key cost:cost];
                dispatch_async(dispatch_get_main_queue(), ^{
                    UIImageView *current = weakView;
                    if (current && objc_getAssociatedObject(current, &RYTImageRequestKey) == requestID) current.image = image;
                });
            });
        });
    }];
    objc_setAssociatedObject(self, &RYTImageTaskKey, task, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [task resume];
}

@end
