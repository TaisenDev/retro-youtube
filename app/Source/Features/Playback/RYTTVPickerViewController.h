#import <UIKit/UIKit.h>

@interface RYTTVPickerViewController : UITableViewController
@property (copy) void (^onSelectTV)(NSString *name, NSString *address, NSString *fingerprint);
@end
