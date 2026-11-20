#import <UIKit/UIKit.h>

@class RYTVideo;

@interface RYTSavedVideoCell : UITableViewCell
- (void)configureWithVideo:(RYTVideo *)video position:(NSTimeInterval)position
                annotation:(NSString *)annotation;
@end
