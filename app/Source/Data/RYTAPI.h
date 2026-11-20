#import "RYTVideo.h"

@interface RYTAPI : NSObject
+ (NSString *)thumbnailForVideoID:(NSString *)videoID;
+ (NSURLSession *)session;
+ (RYTVideo *)videoFromDict:(NSDictionary *)dictionary;
+ (void)search:(NSString *)query filter:(NSString *)filter page:(NSInteger)page
    completion:(void (^)(NSArray *, NSError *))done;
+ (void)browseChannel:(NSString *)browseID page:(NSInteger)page completion:(void (^)(NSArray *, NSError *))done;
+ (void)home:(void (^)(NSArray *, NSError *))done;
+ (void)related:(NSString *)videoID title:(NSString *)title completion:(void (^)(NSArray *, NSError *))done;
+ (void)resolve:(NSString *)videoID completion:(void (^)(NSDictionary *, NSError *))done;
@end
