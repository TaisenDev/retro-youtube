#import <UIKit/UIKit.h>
#import "RYTVideo.h"

@interface RYTVideoTile : UICollectionViewCell
- (void)configureWithVideo:(RYTVideo *)video openAction:(void (^)(void))openAction queueAction:(void (^)(void))queueAction;
- (void)updateQueueButton;
@end
