#import <UIKit/UIKit.h>

@interface RYTDiscoveryViewController : UIViewController
@property (nonatomic, copy) NSString *channelBrowseID;
@property (nonatomic, copy) NSString *channelDisplayName;
- (void)search:(NSString *)query;
@end
