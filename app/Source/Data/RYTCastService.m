#import "RYTCastService.h"
#import <GoogleCast/GoogleCast.h>

@interface RYTCastService () <GCKSessionManagerListener, GCKRequestDelegate>
@property (nonatomic, strong) GCKMediaInformation *pendingMedia;
@property (nonatomic, assign) NSTimeInterval pendingPosition;
@property (nonatomic, copy) void (^pendingCompletion)(NSError *error);
@property (nonatomic, strong) GCKRequest *activeRequest;
@property (nonatomic, assign) NSUInteger pendingGeneration;
@end

@implementation RYTCastService

+ (instancetype)sharedService {
    static RYTCastService *service;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ service = [RYTCastService new]; });
    return service;
}

- (void)ensureCastContext {
    if ([GCKCastContext isSharedInstanceInitialized]) return;

    GCKDiscoveryCriteria *criteria = [[GCKDiscoveryCriteria alloc]
        initWithApplicationID:kGCKDefaultMediaReceiverApplicationID];
    GCKCastOptions *options = [[GCKCastOptions alloc] initWithDiscoveryCriteria:criteria];
    options.disableDiscoveryAutostart = YES;
    options.disableAnalyticsLogging = YES;
    [GCKCastContext setSharedInstanceWithOptions:options];
    [[GCKCastContext sharedInstance].sessionManager addListener:self];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(castDialogDidHide:)
        name:kGCKUICastDialogDidHideNotification object:nil];
}

- (void)castDialogDidHide:(NSNotification *)notification {
    if (!self.pendingMedia) return;
    NSUInteger generation = self.pendingGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        GCKSessionManager *sessions = [GCKCastContext sharedInstance].sessionManager;
        if (generation == self.pendingGeneration && self.pendingMedia && !sessions.hasConnectedCastSession) {
            [self finishPendingWithError:[self errorWithCode:2
                description:@"No se conectó una TV Google Cast. Comprueba que esté encendida y en la misma Wi-Fi."]];
        }
    });
}

- (void)castURL:(NSURL *)URL
          title:(NSString *)title
        channel:(NSString *)channel
    thumbnailURL:(NSString *)thumbnailURL
          isHLS:(BOOL)isHLS
   startPosition:(NSTimeInterval)startPosition
     completion:(void (^)(NSError *))completion {
    if (![URL.scheme.lowercaseString isEqualToString:@"https"] || !URL.host.length) {
        if (completion) completion([self errorWithCode:1 description:@"El enlace de video no es seguro o está vacío."]);
        return;
    }

    [self ensureCastContext];
    GCKMediaMetadata *metadata = [[GCKMediaMetadata alloc] initWithMetadataType:GCKMediaMetadataTypeMovie];
    if (title.length) [metadata setString:title forKey:kGCKMetadataKeyTitle];
    if (channel.length) [metadata setString:channel forKey:kGCKMetadataKeyStudio];
    NSURL *imageURL = [NSURL URLWithString:thumbnailURL ?: @""];
    if ([imageURL.scheme.lowercaseString isEqualToString:@"https"] && imageURL.host.length) {
        [metadata addImage:[[GCKImage alloc] initWithURL:imageURL width:480 height:270]];
    }

    GCKMediaInformationBuilder *builder = [[GCKMediaInformationBuilder alloc] initWithContentID:URL.absoluteString];
    builder.contentType = isHLS ? @"application/x-mpegURL" : @"video/mp4";
    builder.streamType = GCKMediaStreamTypeBuffered;
    builder.metadata = metadata;

    self.pendingMedia = [builder build];
    self.pendingPosition = isfinite(startPosition) && startPosition > 0 ? startPosition : 0;
    self.pendingCompletion = [completion copy];
    NSUInteger generation = ++self.pendingGeneration;

    GCKCastContext *context = [GCKCastContext sharedInstance];
    GCKSessionManager *sessions = context.sessionManager;
    if (sessions.hasConnectedCastSession) {
        [self loadPendingMediaInSession:sessions.currentCastSession];
        return;
    }

    [context.discoveryManager startDiscovery];
    [context presentCastDialog];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(90 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (generation != self.pendingGeneration || !self.pendingMedia) return;
        if (![GCKCastContext sharedInstance].sessionManager.hasConnectedCastSession) {
            [self finishPendingWithError:[self errorWithCode:2
                description:@"No se inició Cast. Comprueba que el televisor tenga Google Cast integrado y esté en la misma Wi-Fi."]];
        }
    });
}

- (void)sessionManager:(GCKSessionManager *)sessionManager didStartCastSession:(GCKCastSession *)session {
    [[GCKCastContext sharedInstance].discoveryManager stopDiscovery];
    [self loadPendingMediaInSession:session];
}

- (void)sessionManager:(GCKSessionManager *)sessionManager didResumeCastSession:(GCKCastSession *)session {
    [[GCKCastContext sharedInstance].discoveryManager stopDiscovery];
    [self loadPendingMediaInSession:session];
}

- (void)loadPendingMediaInSession:(GCKCastSession *)session {
    if (!self.pendingMedia || !session.remoteMediaClient) return;
    GCKMediaLoadOptions *options = [GCKMediaLoadOptions new];
    options.autoplay = YES;
    options.playPosition = self.pendingPosition;
    self.activeRequest = [session.remoteMediaClient loadMedia:self.pendingMedia withOptions:options];
    self.activeRequest.delegate = self;
}

- (void)requestDidComplete:(GCKRequest *)request {
    if (request != self.activeRequest) return;
    self.activeRequest = nil;
    [self finishPendingWithError:nil];
}

- (void)request:(GCKRequest *)request didFailWithError:(GCKError *)error {
    if (request != self.activeRequest) return;
    self.activeRequest = nil;
    [self finishPendingWithError:[self errorWithCode:3
        description:@"La TV recibió el video, pero no pudo abrir este formato o enlace. Prueba otro video."]];
}

- (void)request:(GCKRequest *)request didAbortWithReason:(GCKRequestAbortReason)abortReason {
    if (request != self.activeRequest) return;
    self.activeRequest = nil;
    [self finishPendingWithError:[self errorWithCode:4 description:@"La solicitud de Cast se interrumpió."]];
}

- (void)finishPendingWithError:(NSError *)error {
    void (^completion)(NSError *) = self.pendingCompletion;
    self.pendingGeneration++;
    self.pendingMedia = nil;
    self.pendingCompletion = nil;
    self.pendingPosition = 0;
    if (error && [GCKCastContext isSharedInstanceInitialized] &&
        ![GCKCastContext sharedInstance].sessionManager.hasConnectedCastSession) {
        [[GCKCastContext sharedInstance].discoveryManager stopDiscovery];
    }
    if (completion) completion(error);
}

- (NSError *)errorWithCode:(NSInteger)code description:(NSString *)description {
    return [NSError errorWithDomain:@"RYTCastService" code:code
        userInfo:@{NSLocalizedDescriptionKey: description ?: @"No se pudo enviar el video a la TV."}];
}

@end
