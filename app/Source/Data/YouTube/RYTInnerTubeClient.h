#import <Foundation/Foundation.h>

@interface RYTInnerTubeClient : NSObject
+ (void)search:(NSString *)query page:(NSInteger)page completion:(void (^)(NSArray *, NSError *))done;
+ (void)search:(NSString *)query filter:(NSString *)filter page:(NSInteger)page
    completion:(void (^)(NSArray *, NSError *))done;
+ (void)browseChannel:(NSString *)browseID page:(NSInteger)page completion:(void (^)(NSArray *, NSError *))done;
+ (void)related:(NSString *)videoID title:(NSString *)title completion:(void (^)(NSArray *, NSError *))done;
+ (void)resolvePlayer:(NSString *)videoID completion:(void (^)(NSDictionary *, NSError *))done;
+ (void)qualitiesForManifest:(NSURL *)url userAgent:(NSString *)userAgent completion:(void (^)(NSArray *))done;
@end
