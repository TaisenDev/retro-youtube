#import "RYTInnerTubeClient.h"
#import "RYTYouTubeAuth.h"
#import "RYTAPI.h"

// Configuración pública del cliente WEB actual de YouTube.
static NSString *const RYTInnerTubeDefaultVersion = @"2.20261023.01.00";
static NSString *const RYTInnerTubeUserAgent =
    @"Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
     "(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36";

static NSError *RYTInnerTubeError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"RYTInnerTube" code:code
                           userInfo:@{NSLocalizedDescriptionKey : message ?: @"Error de YouTube."}];
}

static NSURL *RYTMediaURL(id value) {
    if (![value isKindOfClass:[NSString class]]) return nil;
    NSURL *url = [NSURL URLWithString:value];
    return [url.scheme.lowercaseString isEqualToString:@"https"] && url.host.length ? url : nil;
}

static NSString *RYTTextValue(id value) {
    if ([value isKindOfClass:[NSString class]]) return value;
    if (![value isKindOfClass:[NSDictionary class]]) return @"";
    NSDictionary *dictionary = value;
    NSString *simple = dictionary[@"simpleText"];
    if ([simple isKindOfClass:[NSString class]]) return simple;
    NSArray *runs = dictionary[@"runs"];
    if (![runs isKindOfClass:[NSArray class]]) return @"";
    NSMutableString *text = [NSMutableString new];
    for (NSDictionary *run in runs) {
        NSString *part = [run[@"text"] isKindOfClass:[NSString class]] ? run[@"text"] : nil;
        if (part) [text appendString:part];
    }
    return text;
}

static NSString *RYTNumericText(NSString *text) {
    if (!text.length) return @"";
    NSMutableString *digits = [NSMutableString new];
    NSCharacterSet *numbers = [NSCharacterSet decimalDigitCharacterSet];
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if ([numbers characterIsMember:c]) [digits appendFormat:@"%C", c];
    }
    return digits;
}

static NSString *RYTDurationSeconds(NSString *text) {
    if (!text.length) return @"";
    NSInteger seconds = 0;
    NSArray<NSString *> *parts = [text componentsSeparatedByString:@":"];
    if (parts.count > 3) return @"";
    for (NSString *part in parts) {
        NSScanner *scanner = [NSScanner scannerWithString:part];
        NSInteger number = 0;
        if (![scanner scanInteger:&number] || !scanner.isAtEnd || number < 0 || number > 99999) return @"";
        seconds = seconds * 60 + number;
    }
    return [@(seconds) stringValue];
}

static NSString *RYTThumbnail(NSDictionary *renderer) {
    NSArray *items = renderer[@"thumbnail"][@"thumbnails"];
    if (![items isKindOfClass:[NSArray class]]) return @"";
    for (NSDictionary *item in [items reverseObjectEnumerator]) {
        NSString *url = [item[@"url"] isKindOfClass:[NSString class]] ? item[@"url"] : nil;
        if (url.length) return url;
    }
    return @"";
}

static void RYTAppendRenderer(NSDictionary *renderer,
                              NSMutableArray *videos, NSMutableSet *seen) {
    NSString *videoID = [renderer[@"videoId"] isKindOfClass:[NSString class]] ? renderer[@"videoId"] : nil;
    if (!videoID.length || [seen containsObject:videoID]) return;
    NSString *title = RYTTextValue(renderer[@"title"] ?: renderer[@"headline"]);
    if (!title.length) return;
    NSString *channel = RYTTextValue(renderer[@"longBylineText"] ?: renderer[@"ownerText"] ?: renderer[@"shortBylineText"]);
    NSString *duration = RYTTextValue(renderer[@"lengthText"]);
    NSString *views = RYTTextValue(renderer[@"viewCountText"] ?: renderer[@"shortViewCountText"]);
    NSMutableDictionary *entry = [@{
        @"id" : videoID,
        @"title" : title,
        @"channel" : channel,
        @"duration" : RYTDurationSeconds(duration),
        @"views" : RYTNumericText(views),
        @"thumbURL" : RYTThumbnail(renderer),
    } mutableCopy];
    // No guardar un campo vacío que la app pudiera interpretar como URL.
    if (![entry[@"thumbURL"] length]) [entry removeObjectForKey:@"thumbURL"];
    [seen addObject:videoID];
    [videos addObject:entry];
}

static void RYTAppendChannel(NSDictionary *renderer, NSMutableArray *items, NSMutableSet *seen) {
    NSString *browseID = [renderer[@"channelId"] isKindOfClass:[NSString class]] ? renderer[@"channelId"] : nil;
    if (!browseID.length) browseID = renderer[@"navigationEndpoint"][ @"browseEndpoint"][ @"browseId"];
    if (!browseID.length || [seen containsObject:[@"channel:" stringByAppendingString:browseID]]) return;
    NSString *title = RYTTextValue(renderer[@"title"] ?: renderer[@"headline"]);
    if (!title.length) return;
    NSString *subscribers = RYTTextValue(renderer[@"subscriberCountText"] ?: renderer[@"videoCountText"]);
    NSMutableDictionary *entry = [@{
        @"id": browseID, @"browseID": browseID, @"title": title,
        @"channel": subscribers ?: @"Canal de YouTube",
        @"duration": @"", @"views": @"", @"isChannel": @YES,
        @"thumbURL": RYTThumbnail(renderer),
    } mutableCopy];
    if (![entry[@"thumbURL"] length]) [entry removeObjectForKey:@"thumbURL"];
    [seen addObject:[@"channel:" stringByAppendingString:browseID]];
    [items addObject:entry];
}

static void RYTCollectVideos(id node, NSMutableArray *videos, NSMutableSet *seen,
                             NSString **continuation) {
    if ([node isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dictionary = node;
        NSDictionary *channel = dictionary[@"channelRenderer"];
        if ([channel isKindOfClass:[NSDictionary class]]) RYTAppendChannel(channel, videos, seen);
        NSDictionary *video = dictionary[@"videoRenderer"];
        if ([video isKindOfClass:[NSDictionary class]]) RYTAppendRenderer(video, videos, seen);
        NSDictionary *compactVideo = dictionary[@"compactVideoRenderer"] ?: dictionary[@"playlistPanelVideoRenderer"];
        if ([compactVideo isKindOfClass:[NSDictionary class]]) RYTAppendRenderer(compactVideo, videos, seen);

        NSDictionary *command = dictionary[@"continuationCommand"];
        NSString *token = [command[@"token"] isKindOfClass:[NSString class]] ? command[@"token"] : nil;
        if (!token.length) token = [dictionary[@"nextContinuationData"][@"continuation"] isKindOfClass:[NSString class]]
            ? dictionary[@"nextContinuationData"][@"continuation"] : nil;
        if (token.length && continuation && !*continuation) *continuation = token;

        for (id value in dictionary.allValues) RYTCollectVideos(value, videos, seen, continuation);
    } else if ([node isKindOfClass:[NSArray class]]) {
        for (id value in node) RYTCollectVideos(value, videos, seen, continuation);
    }
}

@interface RYTInnerTubeClient ()
@property (strong) NSURLSession *session;
@property (strong) NSMutableDictionary *continuations;
@property (copy) NSString *apiKey;
@property (copy) NSString *clientVersion;
- (void)postEndpoint:(NSString *)endpoint payload:(NSDictionary *)payload
          clientName:(NSString *)clientName clientVersion:(NSString *)clientVersion
           userAgent:(NSString *)userAgent completion:(void (^)(NSDictionary *, NSError *))done;
- (void)requestEndpoint:(NSString *)endpoint payload:(NSDictionary *)payload
          authorization:(NSString *)authorization clientName:(NSString *)clientName
          clientVersion:(NSString *)clientVersion userAgent:(NSString *)userAgent
             completion:(void (^)(NSDictionary *, NSError *))done;
+ (void)loadAnonymousHome:(void (^)(NSArray *, NSError *))done;
@end

@implementation RYTInnerTubeClient

+ (instancetype)sharedClient {
    static RYTInnerTubeClient *client;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        client = [RYTInnerTubeClient new];
        NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration defaultSessionConfiguration];
        configuration.timeoutIntervalForRequest = 25;
        configuration.HTTPCookieStorage = nil;
        configuration.HTTPShouldSetCookies = NO;
        client.session = [NSURLSession sessionWithConfiguration:configuration];
        client.continuations = [NSMutableDictionary new];
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        client.apiKey = [defaults stringForKey:@"rytInnerTubeKey"] ?: @"";
        client.clientVersion = [defaults stringForKey:@"rytInnerTubeVersion"] ?: RYTInnerTubeDefaultVersion;
    });
    return client;
}

- (NSDictionary *)context {
    return @{@"client" : @{
        @"clientName" : @"WEB",
        @"clientVersion" : self.clientVersion,
        @"hl" : @"es-419",
        @"gl" : @"AR",
    }};
}

- (void)requestEndpoint:(NSString *)endpoint payload:(NSDictionary *)payload
             completion:(void (^)(NSDictionary *, NSError *))done {
    [self requestEndpoint:endpoint payload:payload authorization:nil clientName:@"1"
            clientVersion:self.clientVersion userAgent:RYTInnerTubeUserAgent completion:done];
}

- (void)requestEndpoint:(NSString *)endpoint payload:(NSDictionary *)payload authorization:(NSString *)authorization
              clientName:(NSString *)clientName clientVersion:(NSString *)clientVersion
              userAgent:(NSString *)userAgent completion:(void (^)(NSDictionary *, NSError *))done {
    NSString *escapedKey = [self.apiKey stringByAddingPercentEncodingWithAllowedCharacters:
                            [NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *query = escapedKey.length ? [NSString stringWithFormat:@"prettyPrint=false&key=%@", escapedKey] : @"prettyPrint=false";
    NSString *address = [NSString stringWithFormat:@"https://www.youtube.com/youtubei/v1/%@?%@", endpoint, query];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:address]
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:25];
    request.HTTPMethod = @"POST";
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [request setValue:userAgent forHTTPHeaderField:@"User-Agent"];
    [request setValue:@"https://www.youtube.com" forHTTPHeaderField:@"Origin"];
    [request setValue:clientName forHTTPHeaderField:@"X-YouTube-Client-Name"];
    [request setValue:clientVersion forHTTPHeaderField:@"X-YouTube-Client-Version"];
    if (authorization.length) {
        [request setValue:authorization forHTTPHeaderField:@"Authorization"];
        [request setValue:@"0" forHTTPHeaderField:@"X-Goog-AuthUser"];
        [request setValue:@"true" forHTTPHeaderField:@"X-Youtube-Bootstrap-Logged-In"];
    }

    CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
    [[self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        CFAbsoluteTime elapsed = CFAbsoluteTimeGetCurrent() - started;
        if (error) {
            NSLog(@"[RetroYT direct] %@ transport error after %.2fs: %@", endpoint, elapsed, error.localizedDescription);
            done(nil, error);
            return;
        }
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        NSError *jsonError = nil;
        NSDictionary *json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError] : nil;
        if (status < 200 || status >= 300 || ![json isKindOfClass:[NSDictionary class]]) {
            NSString *message = [NSString stringWithFormat:@"YouTube respondió HTTP %ld%@",
                                 (long)status, jsonError ? [@" — " stringByAppendingString:jsonError.localizedDescription] : @""];
            NSLog(@"[RetroYT direct] %@ failed after %.2fs (HTTP %ld, %lu bytes)",
                  endpoint, elapsed, (long)status, (unsigned long)data.length);
            NSError *failure = RYTInnerTubeError(status ?: -1, message);
            done(nil, failure);
            return;
        }
        NSLog(@"[RetroYT direct] %@ OK in %.2fs (%lu bytes)",
              endpoint, elapsed, (unsigned long)data.length);
        NSString *visitor = json[@"responseContext"][@"visitorData"];
        if ([visitor isKindOfClass:[NSString class]] && visitor.length) {
            [[NSUserDefaults standardUserDefaults] setObject:visitor forKey:@"rytInnerTubeVisitorData"];
            [[NSUserDefaults standardUserDefaults] synchronize];
        }
        done(json, nil);
    }] resume];
}

+ (void)search:(NSString *)query page:(NSInteger)page completion:(void (^)(NSArray *, NSError *))done {
    [self search:query filter:nil page:page completion:done];
}

+ (void)search:(NSString *)query filter:(NSString *)filter page:(NSInteger)page
     completion:(void (^)(NSArray *, NSError *))done {
    RYTInnerTubeClient *client = [self sharedClient];
    NSMutableDictionary *payload = [@{
        @"context" : [client context],
        @"contentCheckOk" : @YES,
        @"racyCheckOk" : @YES,
    } mutableCopy];
    NSString *tokenKey = [NSString stringWithFormat:@"%@|%@", query.lowercaseString ?: @"", filter ?: @"all"];
    if (page > 1) {
        @synchronized (client.continuations) {
            NSString *token = client.continuations[tokenKey];
            if (token.length) payload[@"continuation"] = token;
        }
        if (!payload[@"continuation"]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                done(nil, RYTInnerTubeError(404, @"YouTube no devolvió otra página para esta búsqueda."));
            });
            return;
        }
    } else {
        payload[@"query"] = query ?: @"";
        if ([filter isEqualToString:@"videos"]) payload[@"params"] = @"EgIQAfABAQ==";
        else if ([filter isEqualToString:@"channels"]) payload[@"params"] = @"EgIQAg==";
    }
    CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
    [client requestEndpoint:@"search" payload:payload completion:^(NSDictionary *json, NSError *error) {
        if (error) { dispatch_async(dispatch_get_main_queue(), ^{ done(nil, error); }); return; }
        NSMutableArray *rawVideos = [NSMutableArray new];
        NSMutableSet *seen = [NSMutableSet new];
        __block NSString *next = nil;
        RYTCollectVideos(json, rawVideos, seen, &next);
        @synchronized (client.continuations) {
            if (next.length) client.continuations[tokenKey] = next;
            else [client.continuations removeObjectForKey:tokenKey];
        }
        NSMutableArray *videos = [NSMutableArray new];
        for (NSDictionary *entry in rawVideos) {
            RYTVideo *video = [RYTAPI videoFromDict:entry];
            [videos addObject:video];
        }
        NSLog(@"[RetroYT direct] search parsed %lu items in %.2fs",
              (unsigned long)videos.count, CFAbsoluteTimeGetCurrent() - started);
        dispatch_async(dispatch_get_main_queue(), ^{ done(videos, nil); });
    }];
}

+ (void)browseChannel:(NSString *)browseID page:(NSInteger)page
           completion:(void (^)(NSArray *, NSError *))done {
    if (!browseID.length) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(nil, RYTInnerTubeError(400, @"ID de canal inválido.")); });
        return;
    }
    RYTInnerTubeClient *client = [self sharedClient];
    NSString *tokenKey = [@"browse:" stringByAppendingString:browseID];
    NSMutableDictionary *payload = [@{@"context": [client context]} mutableCopy];
    if (page <= 1) payload[@"browseId"] = browseID;
    else {
        @synchronized (client.continuations) {
            NSString *token = client.continuations[tokenKey];
            if (token.length) payload[@"continuation"] = token;
        }
        if (!payload[@"continuation"]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                done(nil, RYTInnerTubeError(404, @"No hay más videos en este canal."));
            });
            return;
        }
    }
    [client requestEndpoint:@"browse" payload:payload completion:^(NSDictionary *json, NSError *error) {
        if (error) { dispatch_async(dispatch_get_main_queue(), ^{ done(nil, error); }); return; }
        NSMutableArray *raw = [NSMutableArray new];
        NSMutableSet *seen = [NSMutableSet new];
        __block NSString *next = nil;
        RYTCollectVideos(json, raw, seen, &next);
        @synchronized (client.continuations) {
            if (next.length) client.continuations[tokenKey] = next;
            else [client.continuations removeObjectForKey:tokenKey];
        }
        NSMutableArray *videos = [NSMutableArray new];
        for (NSDictionary *entry in raw) {
            if ([entry[@"isChannel"] boolValue]) continue;
            [videos addObject:[RYTAPI videoFromDict:entry]];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(videos, nil); });
    }];
}

+ (void)home:(void (^)(NSArray *, NSError *))done {
    RYTYouTubeAuth *auth = [RYTYouTubeAuth sharedAuth];
    if ([auth isSignedIn]) {
        [auth accessToken:^(NSString *token, NSError *authError) {
            if (token.length) {
                RYTInnerTubeClient *client = [self sharedClient];
                NSDictionary *context = @{ @"client" : @{
                    @"clientName" : @"TVHTML5", @"clientVersion" : @"7.20260311.12.00",
                    @"hl" : @"es-419", @"gl" : @"AR"
                }};
                NSDictionary *payload = @{@"context" : context, @"browseId" : @"FEwhat_to_watch"};
                CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
                [client requestEndpoint:@"browse" payload:payload authorization:[@"Bearer " stringByAppendingString:token]
                             clientName:@"7" clientVersion:@"7.20260311.12.00"
                              userAgent:@"Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version"
                             completion:^(NSDictionary *json, NSError *error) {
                    if (!error) {
                        NSMutableArray *raw = [NSMutableArray new];
                        NSMutableSet *seen = [NSMutableSet new];
                        __block NSString *next = nil;
                        RYTCollectVideos(json, raw, seen, &next);
                        NSMutableArray *videos = [NSMutableArray new];
                        for (NSDictionary *entry in raw) {
                            if ([entry[@"isChannel"] boolValue]) continue;
                            [videos addObject:[RYTAPI videoFromDict:entry]];
                        }
                        NSLog(@"[RetroYT direct] authenticated home parsed %lu items in %.2fs",
                              (unsigned long)videos.count, CFAbsoluteTimeGetCurrent() - started);
                        if (videos.count) {
                            dispatch_async(dispatch_get_main_queue(), ^{ done(videos, nil); });
                            return;
                        }
                        NSLog(@"[RetroYT direct] authenticated home contained no parsed videos; using anonymous fallback");
                    } else {
                        NSLog(@"[RetroYT direct] authenticated home failed (HTTP/API error); using anonymous fallback");
                    }
                    [self loadAnonymousHome:done];
                }];
            } else {
                NSLog(@"[RetroYT direct] couldn't renew account session; using anonymous home");
                [self loadAnonymousHome:done];
            }
        }];
        return;
    }
    [self loadAnonymousHome:done];
}

+ (void)loadAnonymousHome:(void (^)(NSArray *, NSError *))done {
    // YouTube entrega un aviso a visitantes sin sesión, así que la portada
    // anónima se arma con búsquedas temáticas y no se presenta como feed personal.
    NSArray *queries = @[@"música del momento", @"tecnología videojuegos", @"noticias deportes trailers"];
    NSMutableArray *groups = [NSMutableArray new];
    for (NSUInteger i = 0; i < queries.count; i++) [groups addObject:[NSNull null]];
    dispatch_group_t group = dispatch_group_create();
    __block NSError *firstError = nil;
    CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
    for (NSUInteger index = 0; index < queries.count; index++) {
        dispatch_group_enter(group);
        [self search:queries[index] page:1 completion:^(NSArray *items, NSError *error) {
            NSMutableArray *normalVideos = [NSMutableArray new];
            for (RYTVideo *video in items ?: @[]) {
                if (normalVideos.count < 6) [normalVideos addObject:video];
            }
            groups[index] = normalVideos;
            if (error && !firstError) firstError = error;
            dispatch_group_leave(group);
        }];
    }
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        NSMutableArray *videos = [NSMutableArray new];
        for (NSUInteger row = 0; row < 6; row++) {
            for (NSArray *items in groups) {
                if ([items isKindOfClass:[NSArray class]] && row < items.count) [videos addObject:items[row]];
            }
        }
        NSTimeInterval elapsed = CFAbsoluteTimeGetCurrent() - started;
        NSLog(@"[RetroYT direct] home parsed %lu items in %.2fs",
              (unsigned long)videos.count, elapsed);
        if (!videos.count && firstError) done(nil, firstError);
        else done(videos, nil);
    });
}

+ (void)related:(NSString *)videoID title:(NSString *)title completion:(void (^)(NSArray *, NSError *))done {
    NSString *query = title.length ? title : @"YouTube";
    [self search:query page:1 completion:^(NSArray *items, NSError *error) {
        if (error) { done(nil, error); return; }
        NSMutableArray *related = [NSMutableArray new];
        for (RYTVideo *video in items) {
            if (![video.videoId isEqualToString:videoID]) [related addObject:video];
            if (related.count >= 24) break;
        }
        done(related, nil);
    }];
}

+ (void)resolvePlayer:(NSString *)videoID completion:(void (^)(NSDictionary *, NSError *))done {
    [self resolvePlayer:videoID clientVersionIndex:0 completion:done];
}

+ (void)resolvePlayer:(NSString *)videoID clientVersionIndex:(NSUInteger)versionIndex
           completion:(void (^)(NSDictionary *, NSError *))done {
    RYTInnerTubeClient *client = [self sharedClient];
    // Recent iOS playback replies can contain only SABR. Try embedded web and
    // downgraded TV profiles on-device as additional sources of AVPlayer media.
    NSString *iosUA = @"com.google.ios.youtube/21.26.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)";
    NSString *webUA = @"Mozilla/5.0 (iPad; CPU OS 16_7_10 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1,gzip(gfe)";
    NSString *tvUA = @"Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version";
    NSString *tvLatestUA = @"Mozilla/5.0 (ChromiumStylePlatform) Cobalt/25.lts.30.1034943-gold (unlike Gecko), Unknown_TV_Unknown_0/Unknown (Unknown, Unknown)";
    NSString *visionUA = @"Mozilla/5.0 (Macintosh; Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15";
    NSString *androidUA = @"com.google.android.youtube/21.26.364 (Linux; U; Android 11; en_US; Pixel 5 Build/RQ3A.210805.001.A1) gzip";
    NSArray *profiles = @[
        @{@"name": @"IOS", @"clientName": @"IOS", @"clientVersion": @"21.26.4", @"headerId": @"5", @"userAgent": iosUA},
        @{@"name": @"VISIONOS", @"clientName": @"VISIONOS", @"clientVersion": @"1.02", @"headerId": @"101", @"userAgent": visionUA, @"deviceMake": @"Apple", @"deviceModel": @"RealityDevice17,1", @"osName": @"visionOS", @"osVersion": @"26.5.23O471"},
        @{@"name": @"ANDROID", @"clientName": @"ANDROID", @"clientVersion": @"21.26.364", @"headerId": @"3", @"userAgent": androidUA, @"osName": @"Android", @"osVersion": @"11", @"androidSdkVersion": @30},
        @{@"name": @"WEB_EMBEDDED_PLAYER", @"clientName": @"WEB_EMBEDDED_PLAYER", @"clientVersion": @"2.20260708.00.00", @"headerId": @"56", @"userAgent": webUA},
        @{@"name": @"TVHTML5_downgraded", @"clientName": @"TVHTML5", @"clientVersion": @"5.20260707", @"headerId": @"7", @"userAgent": tvUA},
        @{@"name": @"TVHTML5_SIMPLY", @"clientName": @"TVHTML5_SIMPLY", @"clientVersion": @"1.0", @"headerId": @"75", @"userAgent": tvUA},
        @{@"name": @"TVHTML5", @"clientName": @"TVHTML5", @"clientVersion": @"7.20260707.07.00", @"headerId": @"7", @"userAgent": tvLatestUA},
    ];
    if (versionIndex >= profiles.count) versionIndex = profiles.count - 1;
    NSDictionary *profile = profiles[versionIndex];
    NSString *version = profile[@"clientVersion"];
    NSString *userAgent = profile[@"userAgent"];
    NSMutableDictionary *clientContext = [@{
        @"clientName": profile[@"clientName"], @"clientVersion": version,
        @"userAgent": userAgent, @"hl": @"es-419", @"gl": @"AR",
    } mutableCopy];
    for (NSString *key in @[@"deviceMake", @"deviceModel", @"osName", @"osVersion", @"androidSdkVersion"])
        if (profile[key]) clientContext[key] = profile[key];
    NSString *visitor = [[NSUserDefaults standardUserDefaults] stringForKey:@"rytInnerTubeVisitorData"];
    if (visitor.length) clientContext[@"visitorData"] = visitor;
    NSMutableDictionary *context = [@{@"client": clientContext} mutableCopy];
    if ([profile[@"clientName"] isEqualToString:@"WEB_EMBEDDED_PLAYER"])
        context[@"thirdParty"] = @{@"embedUrl": @"https://www.reddit.com/"};
    NSDictionary *payload = @{
        @"videoId": videoID, @"context": context,
        @"contentCheckOk": @YES, @"racyCheckOk": @YES,
        @"playbackContext": @{@"contentPlaybackContext": @{
            @"html5Preference": @"HTML5_PREF_WANTS", @"signatureTimestamp": @20746,
        }},
    };
    CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
    [client postEndpoint:@"player" payload:payload clientName:profile[@"headerId"]
           clientVersion:version userAgent:userAgent completion:^(NSDictionary *json, NSError *error) {
        if (error) {
            dispatch_async(dispatch_get_main_queue(), ^{ done(nil, error); });
            return;
        }
        NSDictionary *playability = json[@"playabilityStatus"] ?: @{};
        NSDictionary *video = json[@"videoDetails"] ?: @{};
        NSDictionary *stream = json[@"streamingData"] ?: @{};
        NSURL *hlsURL = RYTMediaURL(stream[@"hlsManifestUrl"]);
        if (![playability[@"status"] isEqualToString:@"OK"] || !hlsURL) {
            // AVPlayer on iOS 8 can consume a muxed H.264/AAC MP4 directly.
            // Some clients return one even when they omit HLS; use only an
            // already signed URL here, never a cipher that still needs JS.
            if ([playability[@"status"] isEqualToString:@"OK"] && !hlsURL) {
                NSDictionary *best = nil;
                for (NSDictionary *format in stream[@"formats"] ?: @[]) {
                    NSString *mime = format[@"mimeType"] ?: @"";
                    NSURL *url = RYTMediaURL(format[@"url"]);
                    NSInteger height = [format[@"height"] integerValue];
                    BOOL h264 = [mime containsString:@"video/mp4"] && [mime containsString:@"avc1"] &&
                        [mime containsString:@"mp4a"];
                    BOOL cipher = [format[@"signatureCipher"] length] || [format[@"cipher"] length];
                    if (h264 && url && !cipher && height > 0 && height <= 1080 &&
                        (!best || height > [best[@"height"] integerValue])) best = format;
                }
                if (best) {
                    NSDictionary *quality = @{@"height": best[@"height"],
                        @"bandwidth": best[@"bitrate"] ?: @0};
                    NSMutableDictionary *meta = [@{
                        @"hls": best[@"url"], @"title": video[@"title"] ?: @"",
                        @"channel": video[@"author"] ?: @"",
                        @"description": video[@"shortDescription"] ?: @"",
                        @"views": video[@"viewCount"] ?: @"",
                        @"uploadDate": video[@"publishDate"] ?: @"",
                        @"qualities": @[quality], @"duration": video[@"lengthSeconds"] ?: @"",
                        @"streamType": @"progressive-mp4",
                    } mutableCopy];
                    NSLog(@"[RetroYT direct] resolved %@ as progressive H.264 %@p using %@",
                          videoID, best[@"height"], profile[@"name"]);
                    dispatch_async(dispatch_get_main_queue(), ^{ done(meta, nil); });
                    return;
                }
            }
            if (versionIndex + 1 < profiles.count) {
                NSLog(@"[RetroYT direct] %@ has no HLS with %@; trying %@",
                      videoID, profile[@"name"], profiles[versionIndex + 1][@"name"]);
                [self resolvePlayer:videoID clientVersionIndex:versionIndex + 1 completion:done];
                return;
            }
            NSString *reason = playability[@"reason"] ?: [NSString stringWithFormat:
                @"YouTube no entregó un manifiesto HLS (estado %@).", playability[@"status"] ?: @"desconocido"];
            NSError *failure = RYTInnerTubeError(422, reason);
            dispatch_async(dispatch_get_main_queue(), ^{ done(nil, failure); });
            return;
        }
        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:hlsURL
            cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
        [request setValue:userAgent forHTTPHeaderField:@"User-Agent"];
        [[client.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *manifestError) {
            NSInteger status = [(NSHTTPURLResponse *)response statusCode];
            NSString *manifest = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"";
            if (manifestError || status < 200 || status >= 300 || ![manifest hasPrefix:@"#EXTM3U"]) {
                NSError *failure = manifestError ?: RYTInnerTubeError(status ?: -1,
                    [NSString stringWithFormat:@"No se pudo cargar el manifiesto HLS (HTTP %ld).", (long)status]);
                dispatch_async(dispatch_get_main_queue(), ^{ done(nil, failure); });
                return;
            }
            NSMutableDictionary *bestByHeight = [NSMutableDictionary new];
            NSArray *lines = [manifest componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
            NSRegularExpression *resolutionRegex = [NSRegularExpression regularExpressionWithPattern:@"RESOLUTION=([0-9]+)x([0-9]+)" options:0 error:nil];
            NSRegularExpression *bandwidthRegex = [NSRegularExpression regularExpressionWithPattern:@"(?:AVERAGE-BANDWIDTH|BANDWIDTH)=([0-9]+)" options:0 error:nil];
            for (NSString *line in lines) {
                if (![line hasPrefix:@"#EXT-X-STREAM-INF:"]) continue;
                NSTextCheckingResult *resolution = [resolutionRegex firstMatchInString:line options:0 range:NSMakeRange(0, line.length)];
                NSTextCheckingResult *bandwidth = [bandwidthRegex firstMatchInString:line options:0 range:NSMakeRange(0, line.length)];
                if (resolution.numberOfRanges > 2 && bandwidth.numberOfRanges > 1) {
                    NSInteger height = [[line substringWithRange:[resolution rangeAtIndex:2]] integerValue];
                    double rate = [[line substringWithRange:[bandwidth rangeAtIndex:1]] doubleValue];
                    NSString *codecs = @"";
                    NSRange codecStart = [line rangeOfString:@"CODECS=\""];
                    if (codecStart.location != NSNotFound) {
                        NSUInteger start = NSMaxRange(codecStart);
                        NSRange codecEnd = [line rangeOfString:@"\"" options:0 range:NSMakeRange(start, line.length - start)];
                        if (codecEnd.location != NSNotFound) codecs = [line substringWithRange:NSMakeRange(start, codecEnd.location - start)];
                    }
                    BOOL h264 = !codecs.length || [codecs containsString:@"avc1"] || [codecs containsString:@"avc3"];
                    // El mini 1 decodifica H.264 hasta 1080p; descarta 1440p/4K,
                    // AV1 y VP9 para no ofrecer variantes inútiles en este hardware.
                    if (height > 0 && height <= 1080 && rate > 0 && h264) {
                        NSDictionary *candidate = @{@"height": @(height), @"bandwidth": @(rate)};
                        if ([bestByHeight[@(height)][@"bandwidth"] doubleValue] < rate)
                            bestByHeight[@(height)] = candidate;
                    }
                }
            }
            NSArray *qualities = [[bestByHeight allValues] sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                return [b[@"height"] compare:a[@"height"]];
            }];
            NSMutableDictionary *meta = [@{
                @"hls": hlsURL.absoluteString,
                @"title": video[@"title"] ?: @"",
                @"channel": video[@"author"] ?: @"",
                @"description": video[@"shortDescription"] ?: @"",
                @"views": video[@"viewCount"] ?: @"",
                @"uploadDate": video[@"publishDate"] ?: @"",
                @"qualities": qualities,
                @"duration": video[@"lengthSeconds"] ?: @"",
            } mutableCopy];
            if ([video[@"isLiveContent"] boolValue]) meta[@"isLive"] = @YES;
            NSLog(@"[RetroYT direct] resolved %@ HLS in %.2fs; %lu qualities; manifest HTTP %ld",
                  videoID, CFAbsoluteTimeGetCurrent() - started, (unsigned long)qualities.count, (long)status);
            dispatch_async(dispatch_get_main_queue(), ^{ done(meta, nil); });
        }] resume];
    }];
}

- (void)postEndpoint:(NSString *)endpoint payload:(NSDictionary *)payload
          clientName:(NSString *)clientName clientVersion:(NSString *)clientVersion
           userAgent:(NSString *)userAgent completion:(void (^)(NSDictionary *, NSError *))done {
    NSString *escapedKey = [self.apiKey stringByAddingPercentEncodingWithAllowedCharacters:
                            [NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *query = escapedKey.length ? [NSString stringWithFormat:@"prettyPrint=false&key=%@", escapedKey] : @"prettyPrint=false";
    NSString *address = [NSString stringWithFormat:@"https://www.youtube.com/youtubei/v1/%@?%@", endpoint, query];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:address]
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:25];
    request.HTTPMethod = @"POST";
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [request setValue:userAgent forHTTPHeaderField:@"User-Agent"];
    [request setValue:@"https://www.youtube.com" forHTTPHeaderField:@"Origin"];
    [request setValue:clientName forHTTPHeaderField:@"X-YouTube-Client-Name"];
    [request setValue:clientVersion forHTTPHeaderField:@"X-YouTube-Client-Version"];
    [[self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        NSError *jsonError = nil;
        NSDictionary *json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError] : nil;
        if (error || status < 200 || status >= 300 || ![json isKindOfClass:[NSDictionary class]]) {
            NSError *failure = error ?: RYTInnerTubeError(status ?: -1,
                [NSString stringWithFormat:@"Player HTTP %ld: %@", (long)status,
                 jsonError.localizedDescription ?: @"respuesta no JSON"]);
            done(nil, failure);
            return;
        }
        done(json, nil);
    }] resume];
}

@end
