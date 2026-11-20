#import <UIKit/UIKit.h>

@interface RYTTitleCell : UITableViewCell
@property (nonatomic, strong, readonly) UILabel *titleLabel;
@property (nonatomic, strong, readonly) UILabel *metaLabel;
@end

@interface RYTDescCell : UITableViewCell
@property (nonatomic, strong, readonly) UILabel *headerLabel;
@property (nonatomic, strong, readonly) UILabel *descLabel;
@property (nonatomic, strong, readonly) UILabel *moreLabel;
+ (CGFloat)rowHeight;
@end

@interface RYTSeekGestureSurface : UIView
@end
