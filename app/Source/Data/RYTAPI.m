#import "RYTAPI.h"
#import "RYTInnerTubeClient.h"
#import "RYTYouTubeData.h"

@implementation RYTAPI

+ (NSURLSession *)session {
    static NSURLSession *session;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.HTTPShouldSetCookies = NO;
        config.HTTPMaximumConnectionsPerHost = 4;
        config.URLCache = [[NSURLCache alloc] initWithMemoryCapacity:2 * 1024 * 1024
            diskCapacity:24 * 1024 * 1024 diskPath:@"retroyt-images"];
        config.timeoutIntervalForRequest = 30;
        session = [NSURLSession sessionWithConfiguration:config];
    });
    return session;
}

+ (NSString *)thumbnailForVideoID:(NSString *)videoID {
    return videoID.length ? [NSString stringWithFormat:@"https://i.ytimg.com/vi/%@/hqdefault.jpg", videoID] : @"";
}

+ (RYTVideo *)videoFromDict:(NSDictionary *)dictionary {
    RYTVideo *video = [RYTVideo videoFromDictionary:dictionary];
    if (!video.isChannel && !video.thumbURL.length) video.thumbURL = [self thumbnailForVideoID:video.videoId];
    return video;
}

+ (void)search:(NSString *)query filter:(NSString *)filter page:(NSInteger)page
    completion:(void (^)(NSArray *, NSError *))done {
    [RYTInnerTubeClient search:query filter:filter page:page completion:done];
}

+ (void)browseChannel:(NSString *)browseID page:(NSInteger)page completion:(void (^)(NSArray *, NSError *))done {
    [RYTInnerTubeClient browseChannel:browseID page:page completion:done];
}

+ (void)home:(void (^)(NSArray *, NSError *))done {
    [RYTYouTubeData subscriptions:done];
}

+ (void)related:(NSString *)videoID title:(NSString *)title completion:(void (^)(NSArray *, NSError *))done {
    [RYTInnerTubeClient related:videoID title:title completion:done];
}

+ (void)resolve:(NSString *)videoID completion:(void (^)(NSDictionary *, NSError *))done {
    [RYTInnerTubeClient resolvePlayer:videoID completion:done];
}

@end
