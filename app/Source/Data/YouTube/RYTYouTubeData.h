#import <Foundation/Foundation.h>

@interface RYTYouTubeData : NSObject
+ (void)subscriptions:(void (^)(NSArray *, NSError *))done;
+ (void)ratingForVideo:(NSString *)videoID completion:(void (^)(BOOL, NSError *))done;
+ (void)rateVideo:(NSString *)videoID liked:(BOOL)liked completion:(void (^)(NSError *))done;
+ (void)commentsForVideo:(NSString *)videoID page:(NSString *)page
              completion:(void (^)(NSArray *, NSString *, NSError *))done;
@end
