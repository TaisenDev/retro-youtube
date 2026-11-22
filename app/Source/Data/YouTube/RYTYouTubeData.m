#import "RYTYouTubeData.h"
#import "RYTYouTubeAuth.h"
#import "RYTAPI.h"

typedef void (^RYTDataResult)(NSDictionary *, NSError *);

static NSURLSession *RYTDataSession(void) {
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.HTTPShouldSetCookies = NO;
        config.HTTPMaximumConnectionsPerHost = 4;
        session = [NSURLSession sessionWithConfiguration:config];
    });
    return session;
}

static void RYTDataRequest(NSString *path, NSDictionary *query, NSString *token, BOOL write, RYTDataResult done) {
    NSURLComponents *address = [NSURLComponents componentsWithString:@"https://www.googleapis.com/youtube/v3/"];
    address.path = [address.path stringByAppendingString:path];
    NSMutableArray *items = [NSMutableArray array];
    [query enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSString *value, BOOL *stop) {
        [items addObject:[NSURLQueryItem queryItemWithName:key value:value]];
    }];
    address.queryItems = items;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:address.URL
        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:12];
    if (token.length) [request setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
    if (write) {
        request.HTTPMethod = @"POST";
        request.HTTPBody = [NSData data];
    }
    [[RYTDataSession() dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : @{};
        if (!error && (status < 200 || status >= 300 || ![json isKindOfClass:[NSDictionary class]])) {
            NSString *message = [NSString stringWithFormat:@"YouTube respondió HTTP %ld.", (long)status];
            if ([path isEqualToString:@"commentThreads"] && status == 403)
                message = @"YouTube no permite mostrar los comentarios de este video.";
            error = [NSError errorWithDomain:@"RYTYouTubeData" code:status
                userInfo:@{NSLocalizedDescriptionKey: message}];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(error ? nil : json, error); });
    }] resume];
}

@implementation RYTYouTubeData

+ (void)subscriptions:(void (^)(NSArray *, NSError *))done {
    [[RYTYouTubeAuth sharedAuth] accessToken:^(NSString *token, NSError *authError) {
        if (authError) { dispatch_async(dispatch_get_main_queue(), ^{ done(nil, authError); }); return; }
        RYTDataRequest(@"subscriptions", @{@"part": @"snippet", @"mine": @"true", @"order": @"relevance",
            @"maxResults": @"12", @"fields": @"items(snippet/resourceId/channelId)"}, token, NO,
            ^(NSDictionary *response, NSError *error) {
                if (error) { done(nil, error); return; }
                NSMutableArray *channelIDs = [NSMutableArray array];
                for (NSDictionary *item in response[@"items"]) {
                    NSString *channelID = item[@"snippet"][@"resourceId"][@"channelId"];
                    if (channelID.length) [channelIDs addObject:channelID];
                }
                if (!channelIDs.count) { done(@[], nil); return; }
                RYTDataRequest(@"channels", @{@"part": @"contentDetails", @"id": [channelIDs componentsJoinedByString:@","],
                    @"fields": @"items(contentDetails/relatedPlaylists/uploads)"}, token, NO,
                    ^(NSDictionary *channels, NSError *channelsError) {
                        if (channelsError) { done(nil, channelsError); return; }
                        [self recentUploads:channels[@"items"] token:token completion:done];
                    });
            });
    }];
}

+ (void)recentUploads:(NSArray *)channels token:(NSString *)token completion:(void (^)(NSArray *, NSError *))done {
    NSMutableArray *uploads = [NSMutableArray array];
    dispatch_group_t group = dispatch_group_create();
    __block NSError *firstError = nil;
    for (NSDictionary *channel in channels) {
        NSString *playlist = channel[@"contentDetails"][@"relatedPlaylists"][@"uploads"];
        if (!playlist.length) continue;
        dispatch_group_enter(group);
        RYTDataRequest(@"playlistItems", @{@"part": @"snippet,contentDetails", @"playlistId": playlist, @"maxResults": @"3",
            @"fields": @"items(snippet(title,channelTitle,thumbnails/medium/url),contentDetails(videoId,videoPublishedAt))"},
            token, NO, ^(NSDictionary *response, NSError *error) {
                [uploads addObjectsFromArray:response[@"items"] ?: @[]];
                if (!firstError) firstError = error;
                dispatch_group_leave(group);
            });
    }
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        [uploads sortUsingComparator:^NSComparisonResult(NSDictionary *first, NSDictionary *second) {
            NSString *date = second[@"contentDetails"][@"videoPublishedAt"] ?: @"";
            return [date compare:first[@"contentDetails"][@"videoPublishedAt"] ?: @""];
        }];
        NSMutableArray *videos = [NSMutableArray arrayWithCapacity:uploads.count];
        for (NSDictionary *upload in uploads) {
            NSDictionary *snippet = upload[@"snippet"];
            NSDictionary *details = upload[@"contentDetails"];
            if (![details[@"videoId"] length] || ![details[@"videoPublishedAt"] length]) continue;
            [videos addObject:[RYTAPI videoFromDict:@{@"id": details[@"videoId"], @"title": snippet[@"title"] ?: @"",
                @"channel": snippet[@"channelTitle"] ?: @"", @"thumbURL": snippet[@"thumbnails"][@"medium"][@"url"] ?: @""}]];
        }
        done(videos, videos.count ? nil : firstError);
    });
}

+ (void)ratingForVideo:(NSString *)videoID completion:(void (^)(BOOL, NSError *))done {
    [[RYTYouTubeAuth sharedAuth] accessToken:^(NSString *token, NSError *error) {
        if (error) { dispatch_async(dispatch_get_main_queue(), ^{ done(NO, error); }); return; }
        RYTDataRequest(@"videos/getRating", @{@"id": videoID}, token, NO, ^(NSDictionary *reply, NSError *failure) {
            NSDictionary *item = [reply[@"items"] firstObject];
            done([item[@"rating"] isEqualToString:@"like"], failure);
        });
    }];
}

+ (void)rateVideo:(NSString *)videoID liked:(BOOL)liked completion:(void (^)(NSError *))done {
    [[RYTYouTubeAuth sharedAuth] accessToken:^(NSString *token, NSError *error) {
        if (error) { dispatch_async(dispatch_get_main_queue(), ^{ done(error); }); return; }
        RYTDataRequest(@"videos/rate", @{@"id": videoID, @"rating": liked ? @"like" : @"none"}, token, YES,
            ^(NSDictionary *reply, NSError *failure) { done(failure); });
    }];
}

+ (void)commentsForVideo:(NSString *)videoID page:(NSString *)page
              completion:(void (^)(NSArray *, NSString *, NSError *))done {
    [[RYTYouTubeAuth sharedAuth] accessToken:^(NSString *token, NSError *error) {
        if (error) { dispatch_async(dispatch_get_main_queue(), ^{ done(nil, nil, error); }); return; }
        NSMutableDictionary *query = [@{@"part": @"snippet", @"videoId": videoID, @"textFormat": @"plainText",
            @"order": @"relevance", @"maxResults": @"20",
            @"fields": @"nextPageToken,items(snippet(topLevelComment/snippet(authorDisplayName,textDisplay,likeCount)))"} mutableCopy];
        if (page.length) query[@"pageToken"] = page;
        RYTDataRequest(@"commentThreads", query, token, NO, ^(NSDictionary *response, NSError *failure) {
            NSMutableArray *comments = [NSMutableArray array];
            for (NSDictionary *item in response[@"items"]) {
                NSDictionary *comment = item[@"snippet"][@"topLevelComment"][@"snippet"];
                if ([comment[@"textDisplay"] length]) [comments addObject:comment];
            }
            done(comments, response[@"nextPageToken"], failure);
        });
    }];
}

@end
