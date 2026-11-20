#import <Foundation/Foundation.h>

@interface RYTVideo : NSObject
@property (nonatomic, copy) NSString *videoId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *channel;
@property (nonatomic, copy) NSString *duration;
@property (nonatomic, copy) NSString *views;
@property (nonatomic, copy) NSString *thumbURL;
@property (nonatomic, assign) BOOL isChannel;
@property (nonatomic, copy) NSString *browseID;

+ (instancetype)videoFromDictionary:(NSDictionary *)dictionary;
- (NSDictionary *)localRecord;
@end

NSString *RYTString(id value);
