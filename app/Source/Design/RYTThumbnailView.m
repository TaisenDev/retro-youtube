#import "RYTThumbnailView.h"
#import "RYTAPI.h"
#import <objc/runtime.h>

static char RYTImageURLKey;
static char RYTImageTaskKey;

@implementation UIImageView (RYTLoad)

- (void)ryt_cancelLoad {
    NSURLSessionDataTask *task = objc_getAssociatedObject(self, &RYTImageTaskKey);
    [task cancel];
    objc_setAssociatedObject(self, &RYTImageTaskKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(self, &RYTImageURLKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

- (void)ryt_loadURL:(NSString *)urlString {
    [self ryt_cancelLoad];
    self.image = nil;
    if (!urlString.length) return;
    static NSCache *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        c = [NSCache new];
        c.totalCostLimit = 20 * 1024 * 1024;
    });
    objc_setAssociatedObject(self, &RYTImageURLKey, urlString, OBJC_ASSOCIATION_COPY_NONATOMIC);
    UIImage *cached = [c objectForKey:urlString];
    if (cached) { self.image = cached; return; }

    __weak UIImageView *wv = self;
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url.host.length || ![@[@"https", @"http"] containsObject:url.scheme.lowercaseString ?: @""]) return;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url
        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    [request setValue:@"image/jpeg,image/png,image/*;q=0.8,*/*;q=0.5" forHTTPHeaderField:@"Accept"];
    [request setValue:@"https://www.youtube.com/" forHTTPHeaderField:@"Referer"];
    [request setValue:@"Mozilla/5.0 (iPad; CPU OS 8_4_1 like Mac OS X) AppleWebKit/600.1.4 (KHTML, like Gecko) Version/8.0 Mobile/12H321 Safari/600.1.4"
        forHTTPHeaderField:@"User-Agent"];
    NSURLSessionDataTask *task = [[RYTAPI session] dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *r, NSError *e) {
        if (!data || e) return;
        UIImage *img = [UIImage imageWithData:data];
        if (!img) return;
        NSUInteger decodedCost = img.CGImage
            ? CGImageGetBytesPerRow(img.CGImage) * CGImageGetHeight(img.CGImage)
            : data.length;
        [c setObject:img forKey:urlString cost:decodedCost];
        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *current = objc_getAssociatedObject(wv, &RYTImageURLKey);
            if ([current isEqualToString:urlString]) {
                wv.image = img;
                objc_setAssociatedObject(wv, &RYTImageTaskKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        });
    }];
    objc_setAssociatedObject(self, &RYTImageTaskKey, task, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [task resume];
}

@end
