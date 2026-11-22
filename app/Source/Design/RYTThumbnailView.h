#import <UIKit/UIKit.h>

@interface UIImageView (RYTLoad)
- (void)ryt_loadURL:(NSString *)urlString maxPixels:(NSUInteger)pixels;
- (void)ryt_loadURL:(NSString *)urlString fallback:(NSString *)fallback maxPixels:(NSUInteger)pixels;
- (void)ryt_cancelLoad;
@end
