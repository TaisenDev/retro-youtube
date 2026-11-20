#import <UIKit/UIKit.h>

typedef NS_ENUM(NSUInteger, RYTTab) {
    RYTTabDiscover, RYTTabQueue, RYTTabHistory, RYTTabSettings
};

@interface RYTRootViewController : UIViewController
- (void)selectTab:(RYTTab)tab;
- (void)openVideoID:(NSString *)videoId;
@end
