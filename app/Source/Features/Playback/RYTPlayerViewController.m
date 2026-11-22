#import "RYTPlayerViewController.h"
#import "RYTPlaybackCells.h"
#import "RYTDescriptionViewController.h"
#import "RYTCommentsViewController.h"
#import "RYTYouTubeAccountViewController.h"
#import "RYTYouTubeAuth.h"
#import "RYTYouTubeData.h"
#import "RYTLocalTV.h"
#import "RYTTVPickerViewController.h"
#import "RYTInnerTubeClient.h"
#import "RYTSavedVideoCell.h"
#import "RYTAPI.h"
#import "RYTLibraryStore.h"
#import "RYTVideoFormat.h"
#import "RYTTheme.h"
#import "RYTIcons.h"
#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>

@interface RYTPlayerViewController () <UITableViewDataSource, UITableViewDelegate>
@property (strong) UIActivityIndicatorView *spinner;
@property (strong) UILabel *statusLabel;
@property (strong) AVPlayerViewController *playerVC;
@property (strong) AVPlayer *avPlayer;
@property (strong) UIView *playerOptionsBar;
@property (strong) RYTSeekGestureSurface *playerGestureSurface;
@property (strong) MPVolumeView *airPlayButton;
@property (strong) UIButton *captionsButton;
@property (strong) UIButton *qualityButton;
@property (strong) UIButton *tvButton;
@property (copy) NSArray *availableQualities;
@property (copy) NSString *playerDisplayTitle;
@property (strong) MPMediaItemArtwork *nowPlayingArtwork;
@property (strong) NSURLSessionDataTask *artworkTask;
@property (assign) BOOL playingStarted;
@property (assign) BOOL playbackSessionActive;
@property (strong) AVMediaSelectionGroup *captionsGroup;
@property (weak) UIAlertController *captionsMenu;
@property (assign) BOOL captionsLoaded;
@property (assign) BOOL ratingBusy;
@property (assign) BOOL tvCommandPending;
@property (assign) BOOL streamIsHLS;
@property (strong) NSURL *streamURL;
@property (copy) NSString *streamUserAgent;
@property (weak) UIAlertController *qualityMenu;
@property (assign) BOOL loadingQualities;
@property (assign) BOOL attemptedQualities;
@property (assign) BOOL changedQuality;
@property (assign) BOOL receivingRemoteEvents;
@property (strong) id playCommandToken;
@property (strong) id pauseCommandToken;
@property (strong) id toggleCommandToken;
@property (strong) UITableView *table;
@property (nonatomic, strong) UIButton *retryButton;
@property (nonatomic, assign) NSUInteger resolutionGeneration;
@property (nonatomic, assign) BOOL resolving;
@property (nonatomic, assign) BOOL resumeResolutionOnReturn;
@property (nonatomic, strong) id progressObserver;
@property (nonatomic, copy) NSArray<RYTVideo *> *related;
@property (copy) NSString *metaLine;
@property (copy) NSString *boxHeader;
@property (copy) NSString *descriptionText;
- (void)showDescription;
- (void)setupRemoteControls;
- (void)activateAudioSession;
- (void)stopPlaybackAndReleaseAudio;
- (void)showPlayerOptions;
- (void)showCaptionsOptions;
- (void)seekByGesture:(UITapGestureRecognizer *)tap;
@end

@implementation RYTPlayerViewController

+ (instancetype)playerForVideo:(RYTVideo *)video {
    RYTPlayerViewController *player = [self new];
    player.videoId = video.videoId;
    player.title = video.title.length ? video.title : @"Reproductor";
    player.channel = video.channel;
    player.thumbURL = video.thumbURL;
    player.duration = video.duration;
    return player;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.automaticallyAdjustsScrollViewInsets = NO;
    self.edgesForExtendedLayout = UIRectEdgeNone;
    self.view.backgroundColor = RYTBackground();
    self.navigationItem.title = @"Reproductor";
    self.playerDisplayTitle = self.title;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Agregar a la cola"
        style:UIBarButtonItemStylePlain target:self action:@selector(toggleQueue)];
    [self updateQueueButton];

    CGFloat w = self.view.bounds.size.width;
    CGFloat videoH = w * 9.0 / 16.0;

    self.spinner = [[UIActivityIndicatorView alloc]
        initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    self.spinner.center = CGPointMake(w / 2, videoH / 2 - 14);
    [self.spinner startAnimating];
    [self.view addSubview:self.spinner];

    self.statusLabel = [UILabel new];
    self.statusLabel.font = [UIFont systemFontOfSize:13];
    self.statusLabel.textColor = RYTMuted();
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    self.statusLabel.numberOfLines = 2;
    self.statusLabel.text = @"Resolviendo el video…";
    self.statusLabel.frame = CGRectMake(12, videoH / 2 + 16, w - 24, 36);
    [self.view addSubview:self.statusLabel];
    self.retryButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.retryButton setTitle:@"Volver a intentar" forState:UIControlStateNormal];
    self.retryButton.tintColor = RYTAccent();
    self.retryButton.hidden = YES;
    [self.retryButton addTarget:self action:@selector(resolveAndPlay) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.retryButton];

    self.table = [[UITableView alloc] initWithFrame:CGRectMake(0, videoH, w,
                           self.view.bounds.size.height - videoH)
                                              style:UITableViewStylePlain];
    self.table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.table.backgroundColor = RYTBackground();
    self.table.opaque = YES;
    self.table.separatorColor = RYTDivider();
    self.table.dataSource = self;
    self.table.delegate = self;
    [self.table registerClass:[RYTTitleCell class] forCellReuseIdentifier:@"t"];
    [self.table registerClass:[RYTDescCell class] forCellReuseIdentifier:@"d"];
    [self.table registerClass:[RYTSavedVideoCell class] forCellReuseIdentifier:@"r"];
    self.table.tableFooterView = [UIView new];
    [self.view addSubview:self.table];

    self.related = @[];
    self.metaLine = self.channel ?: @"";
    self.boxHeader = @"";
    self.descriptionText = @"";
    self.availableQualities = @[];
    NSNotificationCenter *notifications = [NSNotificationCenter defaultCenter];
    [notifications addObserver:self selector:@selector(enterBackground)
                          name:UIApplicationDidEnterBackgroundNotification object:nil];
    [notifications addObserver:self selector:@selector(enterForeground)
                          name:UIApplicationWillEnterForegroundNotification object:nil];

    [self resolveAndPlay];
}

- (void)enterBackground {
    if (!self.view.window && !self.playbackSessionActive) return;
    [self savePosition];
    if ([RYTLibraryStore continuesInBackground]) {
        self.playerVC.player = nil;
    } else {
        [self stopPlaybackAndReleaseAudio];
    }
}

- (void)enterForeground {
    if (self.playerVC && !self.playerVC.player) self.playerVC.player = self.avPlayer;
    if (!self.view.window || self.navigationController.topViewController != self) return;
    if (self.resumeResolutionOnReturn) [self resolveAndPlay];
    else if (self.avPlayer && !self.playbackSessionActive &&
             self.avPlayer.currentItem.status != AVPlayerItemStatusFailed) {
        [self activateAudioSession];
        [self updateNowPlaying];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (self.resumeResolutionOnReturn) [self resolveAndPlay];
    else if (self.avPlayer) {
        [self activateAudioSession];
        [self updatePlayerStatus];
    }
    [self updateQueueButton];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];

    // No detener al bloquear la pantalla: UIKit mantiene este controlador
    // visible en segundo plano. Sí detener al hacer pop, cambiar de pestaña
    // o cubrirlo con otro video.
    BOOL leftWatchScreen = self.isMovingFromParentViewController ||
        (self.navigationController && self.navigationController.topViewController != self);
    if (leftWatchScreen) [self stopPlaybackAndReleaseAudio];
}

- (void)activateAudioSession {
    NSError *audioErr = nil;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryPlayback error:&audioErr];
    if (![session setActive:YES error:&audioErr]) {
        if (audioErr) [self showPlaybackError:audioErr.localizedDescription];
        return;
    }
    self.playbackSessionActive = YES;
    if (!self.receivingRemoteEvents) {
        [[UIApplication sharedApplication] beginReceivingRemoteControlEvents];
        self.receivingRemoteEvents = YES;
    }
    [self setupRemoteControls];
}

- (void)stopPlaybackAndReleaseAudio {
    if (self.resolving) {
        self.resolving = NO;
        self.resumeResolutionOnReturn = YES;
    }
    self.resolutionGeneration++;
    [self savePosition];
    if (!self.playbackSessionActive) return;
    self.playbackSessionActive = NO;
    [self.avPlayer pause];

    MPRemoteCommandCenter *cc = [MPRemoteCommandCenter sharedCommandCenter];
    if (self.playCommandToken) [cc.playCommand removeTarget:self.playCommandToken];
    if (self.pauseCommandToken) [cc.pauseCommand removeTarget:self.pauseCommandToken];
    if (self.toggleCommandToken) [cc.togglePlayPauseCommand removeTarget:self.toggleCommandToken];
    self.playCommandToken = nil;
    self.pauseCommandToken = nil;
    self.toggleCommandToken = nil;
    [self.artworkTask cancel];
    self.artworkTask = nil;
    self.nowPlayingArtwork = nil;

    if (self.receivingRemoteEvents) {
        [[UIApplication sharedApplication] endReceivingRemoteControlEvents];
        self.receivingRemoteEvents = NO;
    }
    [self clearNowPlaying];
    [[AVAudioSession sharedInstance]
        setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
}

- (void)stopPlayback {
    [self stopPlaybackAndReleaseAudio];
}

- (void)layoutForWidth:(CGFloat)w {
    CGSize size = self.view.bounds.size;
    BOOL landscapeTablet = size.width > size.height * 1.18;
    CGFloat playerW = landscapeTablet ? floor(size.width * 0.58) : w;
    CGFloat videoH = landscapeTablet ? size.height : playerW * 9.0 / 16.0;
    self.spinner.center = CGPointMake(playerW / 2, videoH / 2 - 14);
    self.statusLabel.frame = CGRectMake(16, MAX(8, videoH / 2 - 12), playerW - 32, 55);
    self.retryButton.frame = CGRectMake(MAX(0, (playerW - 180) / 2), videoH / 2 + 40, MIN(180, playerW), 44);
    if (self.playerVC) self.playerVC.view.frame = CGRectMake(0, 0, playerW, videoH);
    self.playerGestureSurface.frame = CGRectMake(0, 0, playerW, videoH);
    self.playerOptionsBar.frame = CGRectMake(MAX(0, playerW - 220), 8, 212, 44);
    self.airPlayButton.frame = CGRectMake(0, 0, 44, 44);
    self.captionsButton.frame = CGRectMake(44, 0, 44, 44);
    self.qualityButton.frame = CGRectMake(88, 0, 76, 44);
    self.tvButton.frame = CGRectMake(164, 0, 48, 44);
    if (landscapeTablet) {
        self.table.frame = CGRectMake(playerW, 0, size.width - playerW, size.height);
    } else {
        self.table.frame = CGRectMake(0, videoH, size.width, size.height - videoH);
    }
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    [self layoutForWidth:self.view.bounds.size.width];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

- (RYTVideo *)currentVideo {
    RYTVideo *video = [RYTVideo new];
    video.videoId = self.videoId;
    video.title = self.playerDisplayTitle;
    video.channel = self.channel;
    video.duration = self.duration;
    video.thumbURL = self.thumbURL;
    return video;
}

- (void)updateQueueButton {
    BOOL saved = [RYTLibraryStore queueContainsVideoID:self.videoId];
    self.navigationItem.rightBarButtonItem.title = saved ? @"En cola" : @"Agregar a la cola";
    self.navigationItem.rightBarButtonItem.accessibilityLabel = saved ? @"Quitar de la cola" : @"Agregar a la cola";
}

- (void)toggleQueue {
    if ([RYTLibraryStore queueContainsVideoID:self.videoId]) [RYTLibraryStore removeFromQueue:self.videoId];
    else [RYTLibraryStore addToQueue:[self currentVideo]];
    [self updateQueueButton];
}

- (void)resolveAndPlay {
    [self releasePlayer];
    self.streamURL = nil;
    self.attemptedQualities = NO;
    self.loadingQualities = NO;
    self.changedQuality = NO;
    self.resolving = YES;
    self.resumeResolutionOnReturn = NO;
    NSUInteger generation = ++self.resolutionGeneration;
    self.statusLabel.text = @"Preparando reproducción…";
    self.statusLabel.hidden = NO;
    self.retryButton.hidden = YES;
    [self.spinner startAnimating];

    __weak typeof(self) weakSelf = self;
    [RYTAPI resolve:self.videoId completion:^(NSDictionary *meta, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.resolutionGeneration != generation) return;
        self.resolving = NO;
        if (error) {
            [self showPlaybackError:error.localizedDescription];
            return;
        }
        NSString *title = RYTString(meta[@"title"]);
        if (title.length) self.playerDisplayTitle = title;
        NSString *channel = RYTString(meta[@"channel"]);
        if (channel.length) self.channel = channel;
        NSString *duration = RYTString(meta[@"duration"]);
        if (duration.length) self.duration = duration;
        if (!self.thumbURL.length) self.thumbURL = [RYTAPI thumbnailForVideoID:self.videoId];
        self.metaLine = self.channel ?: @"";
        self.descriptionText = RYTString(meta[@"description"]);
        NSString *views = RYTFormatViews(RYTString(meta[@"views"]));
        NSString *date = RYTFormatDate(RYTString(meta[@"uploadDate"]));
        self.boxHeader = [views length] && [date length] ? [NSString stringWithFormat:@"%@ · %@", views, date] :
            ([views length] ? views : ([date length] ? date : @"Detalles"));
        self.availableQualities = [meta[@"qualities"] isKindOfClass:[NSArray class]] ? meta[@"qualities"] : @[];
        if ([RYTLibraryStore queueContainsVideoID:self.videoId]) [RYTLibraryStore refreshQueueVideo:[self currentVideo]];
        [self.table reloadData];
        self.streamIsHLS = ![meta[@"streamType"] isEqualToString:@"progressive-mp4"];
        self.streamURL = [NSURL URLWithString:RYTString(meta[@"hls"])];
        self.streamUserAgent = RYTString(meta[@"streamUserAgent"]);
        [self playURL:self.streamURL];
    }];
}

- (void)loadRelatedAfterPlaybackStarts {
    NSUInteger generation = self.resolutionGeneration;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.resolutionGeneration != generation) return;
        [RYTAPI related:self.videoId title:self.playerDisplayTitle completion:^(NSArray *videos, NSError *error) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || self.resolutionGeneration != generation || !videos) return;
            self.related = videos;
            [self.table reloadData];
        }];
    });
}

#pragma mark Controles del sistema (lock screen / Centro de Control / AirPlay)

- (void)setupRemoteControls {
    MPRemoteCommandCenter *cc = [MPRemoteCommandCenter sharedCommandCenter];
    __weak typeof(self) wself = self;
    if (!self.playCommandToken) {
        self.playCommandToken = [cc.playCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) {
            __strong typeof(wself) sself = wself;
            if (!sself) return MPRemoteCommandHandlerStatusCommandFailed;
            dispatch_async(dispatch_get_main_queue(), ^{
                [sself activateAudioSession];
                [sself.avPlayer play];
            });
            return MPRemoteCommandHandlerStatusSuccess;
        }];
    }
    if (!self.pauseCommandToken) {
        self.pauseCommandToken = [cc.pauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) {
            __strong typeof(wself) sself = wself;
            if (!sself) return MPRemoteCommandHandlerStatusCommandFailed;
            dispatch_async(dispatch_get_main_queue(), ^{ [sself.avPlayer pause]; });
            return MPRemoteCommandHandlerStatusSuccess;
        }];
    }
    if (!self.toggleCommandToken) {
        self.toggleCommandToken = [cc.togglePlayPauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) {
            __strong typeof(wself) sself = wself;
            if (!sself) return MPRemoteCommandHandlerStatusCommandFailed;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (sself.avPlayer.rate == 0) {
                    [sself activateAudioSession];
                    [sself.avPlayer play];
                } else {
                    [sself.avPlayer pause];
                }
            });
            return MPRemoteCommandHandlerStatusSuccess;
        }];
    }
}

- (void)updateNowPlaying {
    if (!self.avPlayer || !self.playbackSessionActive) return;
    AVPlayerItem *item = self.avPlayer.currentItem;
    float dur = (float)CMTimeGetSeconds(item.duration);
    float elapsed = (float)CMTimeGetSeconds(item.currentTime);
    if (!isfinite(dur) || dur <= 0) dur = 0;
    if (!isfinite(elapsed) || elapsed < 0) elapsed = 0;
    NSMutableDictionary *info = [@{
        MPMediaItemPropertyTitle : self.playerDisplayTitle ?: self.navigationItem.title ?: @"RetroYT",
        MPMediaItemPropertyArtist : self.channel ?: @"",
        MPMediaItemPropertyPlaybackDuration : @(dur),
        MPNowPlayingInfoPropertyElapsedPlaybackTime : @(elapsed),
        MPNowPlayingInfoPropertyPlaybackRate : @(self.avPlayer.rate),
    } mutableCopy];
    if (self.nowPlayingArtwork) info[MPMediaItemPropertyArtwork] = self.nowPlayingArtwork;
    [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = info;
}

- (void)loadNowPlayingArtwork {
    [self.artworkTask cancel];
    NSString *urlString = [RYTAPI thumbnailForVideoID:self.videoId];
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) return;
    __weak typeof(self) weakSelf = self;
    self.artworkTask = [[RYTAPI session] dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error || !data) return;
        UIImage *image = [UIImage imageWithData:data];
        if (!image) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || !self.playbackSessionActive) return;
            self.nowPlayingArtwork = [[MPMediaItemArtwork alloc] initWithImage:image];
            [self updateNowPlaying];
        });
    }];
    [self.artworkTask resume];
}

- (void)clearNowPlaying {
    MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = nil;
}

#pragma mark Posición: retomar donde quedó

- (void)savePosition {
    AVPlayerItem *item = self.avPlayer.currentItem;
    if (!item || !self.playingStarted) return;
    [RYTLibraryStore savePosition:CMTimeGetSeconds(item.currentTime)
                        duration:CMTimeGetSeconds(item.duration) forVideoID:self.videoId];
}

- (void)playbackDidFinish:(NSNotification *)notification {
    if (notification.object == self.avPlayer.currentItem) {
        [RYTLibraryStore clearPositionForVideoID:self.videoId];
    }
}

- (void)playURL:(NSURL *)url {
    if (!url) {
        [self showPlaybackError:@"YouTube devolvió una URL de reproducción inválida."];
        return;
    }
    AVPlayer *player = [AVPlayer playerWithURL:url];
    self.avPlayer = player;
    self.playingStarted = NO;
    [self activateAudioSession];
    __weak typeof(self) weakSelf = self;
    self.progressObserver = [player addPeriodicTimeObserverForInterval:CMTimeMake(12, 1)
        queue:dispatch_get_main_queue() usingBlock:^(CMTime time) { [weakSelf savePosition]; }];
    [self applyDefaultQualityToCurrentItem];

    // forma canónica: KVO del status del item → play cuando está listo
    [player.currentItem addObserver:self
                         forKeyPath:@"status"
                            options:NSKeyValueObservingOptionNew
                            context:NULL];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(playbackDidFinish:)
        name:AVPlayerItemDidPlayToEndTimeNotification object:player.currentItem];
    // rate KVO → actualizar "Now Playing" (lock screen) al pausar/reanudar
    [player addObserver:self forKeyPath:@"rate" options:NSKeyValueObservingOptionNew context:NULL];

    self.playerVC = [AVPlayerViewController new];
    if ([UIApplication sharedApplication].applicationState != UIApplicationStateBackground)
        self.playerVC.player = player;
    self.playerVC.showsPlaybackControls = YES;
    CGFloat w = self.view.bounds.size.width;
    self.playerVC.view.frame = CGRectMake(0, 0, w, w * 9.0 / 16.0);
    self.playerVC.view.backgroundColor = [UIColor blackColor];
    [self addChildViewController:self.playerVC];
    [self.view insertSubview:self.playerVC.view atIndex:0];
    [self.playerVC didMoveToParentViewController:self];

    // La capa solo acepta toques dobles en los laterales del video; los toques
    // centrales y la zona inferior pasan al control nativo de AVPlayer.
    self.playerGestureSurface = [RYTSeekGestureSurface new];
    self.playerGestureSurface.backgroundColor = [UIColor clearColor];
    self.playerGestureSurface.opaque = NO;
    [self.view addSubview:self.playerGestureSurface];
    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self
                                                                                 action:@selector(seekByGesture:)];
    doubleTap.numberOfTapsRequired = 2;
    doubleTap.cancelsTouchesInView = NO;
    [self.playerGestureSurface addGestureRecognizer:doubleTap];

    // Opciones útiles que no expone el control mínimo de AVPlayer en iOS 8:
    // salida AirPlay, subtítulos y selección de calidad.
    self.playerOptionsBar = [UIView new];
    self.playerOptionsBar.backgroundColor = [UIColor colorWithWhite:0 alpha:0.62];
    self.playerOptionsBar.layer.cornerRadius = 7;
    self.playerOptionsBar.clipsToBounds = YES;
    self.airPlayButton = [[MPVolumeView alloc] initWithFrame:CGRectMake(0, 0, 36, 36)];
    self.airPlayButton.showsVolumeSlider = NO;
    [self.playerOptionsBar addSubview:self.airPlayButton];

    self.captionsButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.captionsButton setTitle:@"CC" forState:UIControlStateNormal];
    self.captionsButton.accessibilityLabel = @"Subtítulos";
    self.captionsButton.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [self.captionsButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [self.captionsButton addTarget:self action:@selector(showCaptionsOptions)
                  forControlEvents:UIControlEventTouchUpInside];
    [self.playerOptionsBar addSubview:self.captionsButton];

    self.qualityButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.qualityButton setTitle:@"Calidad" forState:UIControlStateNormal];
    self.qualityButton.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    [self.qualityButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [self.qualityButton addTarget:self action:@selector(showPlayerOptions)
                 forControlEvents:UIControlEventTouchUpInside];
    [self.playerOptionsBar addSubview:self.qualityButton];
    self.tvButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.tvButton setTitle:@"TV" forState:UIControlStateNormal];
    self.tvButton.tintColor = [UIColor whiteColor];
    self.tvButton.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    self.tvButton.accessibilityLabel = @"Enviar a un televisor";
    [self.tvButton addTarget:self action:@selector(showTV) forControlEvents:UIControlEventTouchUpInside];
    [self.playerOptionsBar addSubview:self.tvButton];
    [self.view addSubview:self.playerOptionsBar];
    [self loadCaptionsForItem:player.currentItem];
    [self.view setNeedsLayout];
    [self updatePlayerStatus];
}

- (void)applyDefaultQualityToCurrentItem {
    AVPlayerItem *item = self.avPlayer.currentItem;
    if (!item) return;
    NSInteger targetHeight = [[RYTLibraryStore defaultQuality] integerValue];
    if (targetHeight <= 0) {
        item.preferredPeakBitRate = 0;
        return;
    }
    NSDictionary *bestUnderTarget = nil;
    NSDictionary *lowestAvailable = nil;
    for (NSDictionary *quality in self.availableQualities) {
        NSInteger height = [quality[@"height"] integerValue];
        double bitrate = [quality[@"bandwidth"] doubleValue];
        if (height <= 0 || bitrate <= 0) continue;
        if (!lowestAvailable || height < [lowestAvailable[@"height"] integerValue]) lowestAvailable = quality;
        if (height <= targetHeight && (!bestUnderTarget || height > [bestUnderTarget[@"height"] integerValue])) {
            bestUnderTarget = quality;
        }
    }
    NSDictionary *selected = bestUnderTarget ?: lowestAvailable;
    double bitrate = [selected[@"bandwidth"] doubleValue];
    item.preferredPeakBitRate = bitrate > 0 ? bitrate * 1.2 + 150000 : 0;
}

- (void)loadMediaQualities {
    if (!self.streamIsHLS || self.attemptedQualities || !self.streamURL) return;
    self.attemptedQualities = YES;
    self.loadingQualities = YES;
    AVPlayerItem *item = self.avPlayer.currentItem;
    __weak typeof(self) weakSelf = self;
    [RYTInnerTubeClient qualitiesForManifest:self.streamURL userAgent:self.streamUserAgent completion:^(NSArray *qualities) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || item != self.avPlayer.currentItem) return;
        self.loadingQualities = NO;
        self.attemptedQualities = qualities != nil;
        self.availableQualities = qualities ?: @[];
        if (!self.changedQuality) [self applyDefaultQualityToCurrentItem];
        if (self.qualityMenu) [self populateQualityMenu:self.qualityMenu];
    }];
}

- (void)populateQualityMenu:(UIAlertController *)menu {
    menu.message = self.availableQualities.count ? nil : @"Por ahora solo está disponible la calidad automática.";
    __weak typeof(self) weakSelf = self;
    for (NSDictionary *quality in self.availableQualities) {
        NSInteger height = [quality[@"height"] integerValue];
        double bitrate = [quality[@"bandwidth"] doubleValue];
        if (height <= 0 || bitrate <= 0) continue;
        NSString *title = [NSString stringWithFormat:@"%ldp", (long)height];
        [menu addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            // La cifra del API es solo el video; la variante HLS suma audio y
            // overhead. Dejar margen evita que AVPlayer baje a la variante anterior.
            weakSelf.changedQuality = YES;
            weakSelf.avPlayer.currentItem.preferredPeakBitRate = bitrate * 1.2 + 150000;
        }]];
    }
}

- (void)showPlayerOptions {
    if (self.presentedViewController) return;
    [self loadMediaQualities];
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"Calidad"
        message:self.loadingQualities ? @"Cargando calidades…" : nil
        preferredStyle:UIAlertControllerStyleActionSheet];
    self.qualityMenu = menu;
    __weak typeof(self) weakSelf = self;
    [menu addAction:[UIAlertAction actionWithTitle:@"Automática" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) {
            weakSelf.changedQuality = YES;
            weakSelf.avPlayer.currentItem.preferredPeakBitRate = 0;
        }]];
    if (!self.loadingQualities) [self populateQualityMenu:menu];
    [menu addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
    UIPopoverPresentationController *pop = menu.popoverPresentationController;
    if (pop) { pop.sourceView = self.qualityButton; pop.sourceRect = self.qualityButton.bounds; }
    [self presentViewController:menu animated:YES completion:nil];
}

- (void)loadCaptionsForItem:(AVPlayerItem *)item {
    self.captionsLoaded = NO;
    self.captionsGroup = nil;
    AVAsset *asset = item.asset;
    NSString *key = @"availableMediaCharacteristicsWithMediaSelectionOptions";
    __weak typeof(self) weakSelf = self;
    [asset loadValuesAsynchronouslyForKeys:@[key] completionHandler:^{
        AVMediaSelectionGroup *group = nil;
        if ([asset statusOfValueForKey:key error:nil] == AVKeyValueStatusLoaded)
            group = [asset mediaSelectionGroupForMediaCharacteristic:AVMediaCharacteristicLegible];
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || item != self.avPlayer.currentItem) return;
            self.captionsLoaded = YES;
            self.captionsGroup = group;
            if (self.captionsMenu) [self populateCaptionsMenu:self.captionsMenu];
        });
    }];
}

- (void)populateCaptionsMenu:(UIAlertController *)menu {
    AVMediaSelectionGroup *group = self.captionsGroup;
    menu.message = group.options.count ? nil : @"No hay pistas de subtítulos disponibles.";
    if (!group.options.count) return;
    __weak AVPlayerItem *item = self.avPlayer.currentItem;
    if (group.allowsEmptySelection) {
        [menu addAction:[UIAlertAction actionWithTitle:@"Desactivados" style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *action) { [item selectMediaOption:nil inMediaSelectionGroup:group]; }]];
    }
    for (AVMediaSelectionOption *option in group.options) {
        [menu addAction:[UIAlertAction actionWithTitle:option.displayName ?: @"Subtítulos"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                [item selectMediaOption:option inMediaSelectionGroup:group];
            }]];
    }
}

- (void)showCaptionsOptions {
    if (self.presentedViewController) return;
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"Subtítulos"
        message:self.captionsLoaded ? nil : @"Cargando pistas…" preferredStyle:UIAlertControllerStyleActionSheet];
    self.captionsMenu = menu;
    if (self.captionsLoaded) [self populateCaptionsMenu:menu];
    [menu addAction:[UIAlertAction actionWithTitle:@"Cerrar" style:UIAlertActionStyleCancel handler:nil]];
    menu.popoverPresentationController.sourceView = self.captionsButton;
    menu.popoverPresentationController.sourceRect = self.captionsButton.bounds;
    [self presentViewController:menu animated:YES completion:nil];
}

- (void)seekByGesture:(UITapGestureRecognizer *)tap {
    if (tap.state != UIGestureRecognizerStateRecognized || !self.avPlayer.currentItem) return;
    CGPoint point = [tap locationInView:self.playerVC.view];
    double current = CMTimeGetSeconds(self.avPlayer.currentTime);
    double duration = CMTimeGetSeconds(self.avPlayer.currentItem.duration);
    double next = current + (point.x < self.playerVC.view.bounds.size.width / 2.0 ? -10.0 : 10.0);
    if (isfinite(duration) && duration > 0) next = MIN(duration, next);
    next = MAX(0, next);
    [self.avPlayer seekToTime:CMTimeMakeWithSeconds(next, 600)
              toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object
                        change:(NSDictionary *)change context:(void *)context {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if ([keyPath isEqualToString:@"rate"] && object == self.avPlayer) {
            if (self.playbackSessionActive) [self updateNowPlaying];
            if (self.avPlayer.rate == 0) [self savePosition];
        } else if ([keyPath isEqualToString:@"status"] && object == self.avPlayer.currentItem) {
            [self updatePlayerStatus];
        }
    });
}

- (void)updatePlayerStatus {
    AVPlayerItem *item = self.avPlayer.currentItem;
    if (item.status == AVPlayerItemStatusFailed) {
        [self showPlaybackError:@"No se pudo abrir la reproducción. Comprueba la conexión y vuelve a intentar."];
        return;
    }
    if (item.status != AVPlayerItemStatusReadyToPlay || self.playingStarted || !self.playbackSessionActive) return;
    self.playingStarted = YES;
    [self.spinner stopAnimating];
    self.statusLabel.hidden = YES;
    NSTimeInterval position = [RYTLibraryStore positionForVideoID:self.videoId];
    NSTimeInterval duration = CMTimeGetSeconds(item.duration);
    if (isfinite(duration) && duration > 0 && position > 0) {
        if (position >= duration - [RYTLibraryStore completionWindowForDuration:duration]) {
            [RYTLibraryStore clearPositionForVideoID:self.videoId];
        } else {
            [self.avPlayer seekToTime:CMTimeMakeWithSeconds(position, 600)
                      toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
        }
    }
    [RYTLibraryStore addToHistory:[self currentVideo]];
    [self.avPlayer play];
    [self updateNowPlaying];
    [self loadMediaQualities];
    [self loadNowPlayingArtwork];
    [self loadRelatedAfterPlaybackStarts];
}

- (void)showPlaybackError:(NSString *)message {
    [self.spinner stopAnimating];
    self.statusLabel.text = message;
    self.statusLabel.hidden = NO;
    self.retryButton.hidden = NO;
    [self.view bringSubviewToFront:self.statusLabel];
    [self.view bringSubviewToFront:self.retryButton];
}

- (void)showDescription {
    RYTDescriptionViewController *description = [[RYTDescriptionViewController alloc]
        initWithVideoTitle:self.playerDisplayTitle metadata:self.boxHeader description:self.descriptionText];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:description];
    nav.modalPresentationStyle = UIModalPresentationFormSheet;
    nav.navigationBar.barStyle = UIBarStyleBlack;
    nav.navigationBar.barTintColor = RYTBackground();
    nav.navigationBar.translucent = NO;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)showTVNotice:(NSString *)message {
    if (!self.view.window || self.presentedViewController) return;
    UIAlertController *notice = [UIAlertController alertControllerWithTitle:@"RetroYT TV"
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [notice addAction:[UIAlertAction actionWithTitle:@"Aceptar" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:notice animated:YES completion:nil];
}

- (void)sendTVAction:(NSString *)action {
    if (self.tvCommandPending) return;
    NSMutableDictionary *command = [@{@"action": action} mutableCopy];
    BOOL sendsVideo = [action isEqualToString:@"load"];
    if (sendsVideo) {
        if (!self.streamURL.absoluteString.length) {
            [self showTVNotice:@"Espera a que el video esté listo para enviarlo."];
            return;
        }
        double position = self.avPlayer ? CMTimeGetSeconds(self.avPlayer.currentTime) : 0;
        command[@"positionMs"] = @(isfinite(position) && position > 0 ? (long long)(position * 1000) : 0);
        command[@"url"] = self.streamURL.absoluteString;
        command[@"hls"] = @(self.streamIsHLS);
    }
    self.tvCommandPending = YES;
    __weak typeof(self) weakSelf = self;
    [[RYTLocalTV sharedTV] sendCommand:command completion:^(NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        self.tvCommandPending = NO;
        if (error) [self showTVNotice:error.localizedDescription];
        else if (sendsVideo) {
            [self.avPlayer pause];
            [self showTVNotice:@"Video enviado. La TV está cargando la reproducción."];
        }
    }];
}

- (void)showTVPairingForName:(NSString *)name address:(NSString *)address fingerprint:(NSString *)fingerprint {
    NSString *instruction = [NSString stringWithFormat:
        @"Comprueba que la huella coincida con la TV e introduce el código de su pantalla.\n\n%@\n%@",
        [fingerprint substringToIndex:16], [fingerprint substringFromIndex:16]];
    UIAlertController *pairing = [UIAlertController alertControllerWithTitle:name
        message:instruction
        preferredStyle:UIAlertControllerStyleAlert];
    [pairing addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Código de la TV";
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.secureTextEntry = YES;
    }];
    [pairing addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
    __weak UIAlertController *form = pairing;
    __weak typeof(self) weakSelf = self;
    [pairing addAction:[UIAlertAction actionWithTitle:@"Enviar video" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *selection) {
            if (![[RYTLocalTV sharedTV] pairWithAddress:address fingerprint:fingerprint code:form.textFields.firstObject.text]) {
                dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf showTVNotice:@"El código de la TV debe tener ocho dígitos."]; });
                return;
            }
            [weakSelf sendTVAction:@"load"];
        }]];
    [self presentViewController:pairing animated:YES completion:nil];
}

- (void)showTVPicker {
    RYTTVPickerViewController *picker = [RYTTVPickerViewController new];
    __weak typeof(self) weakSelf = self;
    picker.onSelectTV = ^(NSString *name, NSString *address, NSString *fingerprint) {
        [weakSelf showTVPairingForName:name address:address fingerprint:fingerprint];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
    nav.modalPresentationStyle = UIModalPresentationFormSheet;
    nav.navigationBar.barStyle = UIBarStyleBlack;
    nav.navigationBar.barTintColor = RYTBackground();
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)showTV {
    if (self.tvCommandPending || self.presentedViewController) return;
    if (![[RYTLocalTV sharedTV] isPaired]) { [self showTVPicker]; return; }
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"RetroYT TV"
        message:nil preferredStyle:UIAlertControllerStyleAlert];
    NSArray *titles = @[@"Enviar este video", @"Pausar en la TV", @"Continuar en la TV", @"Detener en la TV"];
    NSArray *actions = @[@"load", @"pause", @"play", @"stop"];
    __weak typeof(self) weakSelf = self;
    for (NSUInteger index = 0; index < titles.count; index++) {
        NSString *command = actions[index];
        [menu addAction:[UIAlertAction actionWithTitle:titles[index] style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *selection) { [weakSelf sendTVAction:command]; }]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:@"Buscar televisores" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *selection) { [weakSelf showTVPicker]; }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:menu animated:YES completion:nil];
}

- (void)showAccountRequirement:(NSString *)action {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:action
        message:@"Conecta tu cuenta de YouTube para usar esta opción." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Ir a la cuenta" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *selection) {
            [weakSelf.navigationController pushViewController:[RYTYouTubeAccountViewController new] animated:YES];
        }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showComments {
    if (![[RYTYouTubeAuth sharedAuth] isSignedIn]) {
        [self showAccountRequirement:@"Comentarios"];
        return;
    }
    [self.navigationController pushViewController:[[RYTCommentsViewController alloc] initWithVideoID:self.videoId]
                                          animated:YES];
}

- (void)showRatingMessage:(NSString *)message {
    if (!self.view.window || self.presentedViewController || self.navigationController.topViewController != self) return;
    UIAlertController *notice = [UIAlertController alertControllerWithTitle:@"Me gusta" message:message
        preferredStyle:UIAlertControllerStyleAlert];
    [notice addAction:[UIAlertAction actionWithTitle:@"Aceptar" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:notice animated:YES completion:nil];
}

- (void)showRating {
    if (![[RYTYouTubeAuth sharedAuth] isSignedIn]) {
        [self showAccountRequirement:@"Me gusta"];
        return;
    }
    if (self.ratingBusy) return;
    self.ratingBusy = YES;
    __weak typeof(self) weakSelf = self;
    [RYTYouTubeData ratingForVideo:self.videoId completion:^(BOOL liked, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        self.ratingBusy = NO;
        if (!self.view.window || self.presentedViewController || self.navigationController.topViewController != self) return;
        if (error) { [self showRatingMessage:error.localizedDescription]; return; }
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Me gusta"
            message:liked ? @"Ya marcaste este video." : nil preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:liked ? @"Quitar Me gusta" : @"Marcar Me gusta"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *selection) {
                self.ratingBusy = YES;
                [RYTYouTubeData rateVideo:self.videoId liked:!liked completion:^(NSError *failure) {
                    self.ratingBusy = NO;
                    [self showRatingMessage:failure ? failure.localizedDescription :
                        (liked ? @"Se quitó Me gusta." : @"Video marcado con Me gusta.")];
                }];
            }]];
        [self presentViewController:alert animated:YES completion:nil];
    }];
}

- (void)releasePlayer {
    AVPlayer *player = self.avPlayer;
    if (!player) return;
    [self savePosition];
    [player pause];
    if (self.progressObserver) [player removeTimeObserver:self.progressObserver];
    self.progressObserver = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self
        name:AVPlayerItemDidPlayToEndTimeNotification object:player.currentItem];
    [player.currentItem removeObserver:self forKeyPath:@"status"];
    [player removeObserver:self forKeyPath:@"rate"];
    self.avPlayer = nil;
    [self.playerVC willMoveToParentViewController:nil];
    [self.playerVC.view removeFromSuperview];
    [self.playerVC removeFromParentViewController];
    self.playerVC = nil;
    [self.playerOptionsBar removeFromSuperview];
    [self.playerGestureSurface removeFromSuperview];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self stopPlaybackAndReleaseAudio];
    [self releasePlayer];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self savePosition];
}

#pragma mark - Video details and recommendations

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table { return self.related.count ? 2 : 1; }

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? (self.descriptionText.length ? 4 : 3) : self.related.count;
}

- (BOOL)isDescriptionRow:(NSIndexPath *)indexPath {
    return indexPath.section == 0 && indexPath.row == 1 && self.descriptionText.length > 0;
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    return section == 1 ? 40 : 0.01;
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    if (section != 1) return nil;
    UIView *header = [UIView new];
    header.backgroundColor = RYTBackground();
    [header addSubview:RYTSectionLabel(@"Videos relacionados", table.bounds.size.width)];
    return header;
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self isDescriptionRow:indexPath]) return [RYTDescCell rowHeight];
    if (indexPath.section == 0 && indexPath.row > 0) return 50;
    CGFloat text = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline].lineHeight;
    CGFloat meta = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote].lineHeight;
    return indexPath.section == 0 ? MAX(100, ceil(3 * text + meta + 24)) : MAX(88, ceil(2 * text + meta + 22));
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0 && indexPath.row == 0) {
        RYTTitleCell *cell = [table dequeueReusableCellWithIdentifier:@"t" forIndexPath:indexPath];
        cell.titleLabel.text = self.playerDisplayTitle;
        cell.metaLabel.text = self.metaLine;
        return cell;
    }
    if ([self isDescriptionRow:indexPath]) {
        RYTDescCell *cell = [table dequeueReusableCellWithIdentifier:@"d" forIndexPath:indexPath];
        cell.headerLabel.text = self.boxHeader;
        cell.descLabel.text = self.descriptionText;
        return cell;
    }
    if (indexPath.section == 0) {
        UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:@"Action"];
        if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"Action"];
        RYTStyleCell(cell);
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.textLabel.text = indexPath.row == (self.descriptionText.length ? 2 : 1) ? @"Me gusta" : @"Comentarios";
        return cell;
    }
    RYTSavedVideoCell *cell = [table dequeueReusableCellWithIdentifier:@"r" forIndexPath:indexPath];
    RYTVideo *video = self.related[indexPath.row];
    [cell configureWithVideo:video position:[RYTLibraryStore positionForVideoID:video.videoId] annotation:nil];
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [table deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        if ([self isDescriptionRow:indexPath]) [self showDescription];
        else if (indexPath.row == (self.descriptionText.length ? 2 : 1)) [self showRating];
        else if (indexPath.row > 0) [self showComments];
    } else {
        [self stopPlayback];
        [self.navigationController pushViewController:[RYTPlayerViewController playerForVideo:self.related[indexPath.row]]
                                             animated:YES];
    }
}

@end
