#import <UIKit/UIKit.h>

UIColor *RYTBackground(void);
UIColor *RYTSurface(void);
UIColor *RYTText(void);
UIColor *RYTMuted(void);
UIColor *RYTAccent(void);
UIColor *RYTDivider(void);
UIColor *RYTDanger(void);

void RYTStyleTable(UITableView *table);
void RYTStyleCell(UITableViewCell *cell);
UILabel *RYTSectionLabel(NSString *title, CGFloat width);

@interface RYTContentStateView : UIView
- (instancetype)initWithTitle:(NSString *)title message:(NSString *)message
                  actionTitle:(NSString *)actionTitle action:(void (^)(void))action;
@end
