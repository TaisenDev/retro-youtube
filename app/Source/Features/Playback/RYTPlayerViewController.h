#import <UIKit/UIKit.h>
#import "RYTVideo.h"

@interface RYTPlayerViewController : UIViewController
@property (nonatomic, copy) NSString *videoId;
@property (nonatomic, copy) NSString *channel;
@property (nonatomic, copy) NSString *thumbURL;
@property (nonatomic, copy) NSString *duration;
+ (instancetype)playerForVideo:(RYTVideo *)video;
- (void)stopPlayback;
@end
