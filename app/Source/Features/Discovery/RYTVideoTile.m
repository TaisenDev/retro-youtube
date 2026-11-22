#import "RYTAPI.h"
#import "RYTVideoTile.h"
#import "RYTLibraryStore.h"
#import "RYTTheme.h"
#import "RYTIcons.h"
#import "RYTThumbnailView.h"
#import "RYTVideoFormat.h"

@interface RYTVideoTile ()
@property (nonatomic, strong) UIImageView *thumbnail;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *metadata;
@property (nonatomic, strong) UILabel *duration;
@property (nonatomic, strong) UIButton *queueButton;
@property (nonatomic, copy) void (^queueAction)(void);
@property (nonatomic, copy) void (^openAction)(void);
@property (nonatomic, copy) NSString *videoID;
@end

@implementation RYTVideoTile

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.thumbnail = [UIImageView new];
    self.thumbnail.contentMode = UIViewContentModeScaleAspectFill;
    self.thumbnail.backgroundColor = RYTSurface();
    self.thumbnail.clipsToBounds = YES;
    self.thumbnail.layer.cornerRadius = 5;
    [self.contentView addSubview:self.thumbnail];

    self.duration = [UILabel new];
    self.duration.textColor = UIColor.whiteColor;
    self.duration.backgroundColor = [UIColor colorWithWhite:0 alpha:0.82];
    self.duration.textAlignment = NSTextAlignmentCenter;
    self.duration.font = [UIFont boldSystemFontOfSize:12];
    self.duration.layer.cornerRadius = 3;
    self.duration.clipsToBounds = YES;
    [self.thumbnail addSubview:self.duration];

    self.titleLabel = [UILabel new];
    self.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    self.titleLabel.textColor = RYTText();
    self.titleLabel.numberOfLines = 2;
    [self.contentView addSubview:self.titleLabel];

    self.metadata = [UILabel new];
    self.metadata.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.metadata.textColor = RYTMuted();
    [self.contentView addSubview:self.metadata];

    self.queueButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.queueButton addTarget:self action:@selector(toggleQueue) forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:self.queueButton];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width;
    CGFloat thumbnailHeight = floor(width * 9 / 16);
    self.thumbnail.frame = CGRectMake(0, 0, width, thumbnailHeight);
    CGFloat durationWidth = MAX(40, ceil([self.duration sizeThatFits:CGSizeMake(width, 20)].width) + 12);
    self.duration.frame = CGRectMake(width - durationWidth - 7, thumbnailHeight - 25, durationWidth, 18);
    CGFloat titleWidth = width - (self.queueButton.hidden ? 0 : 48);
    self.titleLabel.frame = CGRectMake(0, thumbnailHeight + 8, MAX(0, titleWidth),
                                      ceil(self.titleLabel.font.lineHeight * 2));
    self.metadata.frame = CGRectMake(0, CGRectGetMaxY(self.titleLabel.frame) + 1, MAX(0, titleWidth),
                                    ceil(self.metadata.font.lineHeight + 3));
    self.queueButton.frame = CGRectMake(width - 44, thumbnailHeight + 6, 44, 44);
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [self.thumbnail ryt_cancelLoad];
    self.thumbnail.image = nil;
    self.videoID = nil;
    self.queueAction = nil;
    self.openAction = nil;
    self.accessibilityCustomActions = nil;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.thumbnail.alpha = highlighted ? 0.72 : 1;
}

- (void)updateQueueButton {
    BOOL saved = [RYTLibraryStore queueContainsVideoID:self.videoID];
    self.queueButton.tintColor = saved ? RYTAccent() : RYTMuted();
    [self.queueButton setImage:RYTIconImage(saved ? RYTIconCheck : RYTIconAdd) forState:UIControlStateNormal];
    self.queueButton.accessibilityLabel = saved ? @"Quitar de la cola" : @"Agregar a la cola";
    self.queueButton.accessibilityHint = self.titleLabel.text;
    self.accessibilityCustomActions = self.queueAction ? @[[[UIAccessibilityCustomAction alloc]
        initWithName:self.queueButton.accessibilityLabel target:self selector:@selector(accessibilityToggleQueue:)]] : nil;
}

- (void)configureWithVideo:(RYTVideo *)video openAction:(void (^)(void))openAction queueAction:(void (^)(void))queueAction {
    self.videoID = video.videoId;
    self.titleLabel.text = video.title.length ? video.title : @"Video";
    self.thumbnail.contentMode = video.isChannel ? UIViewContentModeScaleAspectFit : UIViewContentModeScaleAspectFill;
    NSString *views = RYTFormatViews(video.views);
    self.metadata.text = video.isChannel ? @"Canal" :
        (video.channel.length && views.length ? [NSString stringWithFormat:@"%@ · %@", video.channel, views] :
         (video.channel.length ? video.channel : views));
    self.duration.text = RYTFormatDuration(video.duration);
    self.duration.hidden = video.isChannel || !self.duration.text.length;
    [self.thumbnail ryt_loadURL:video.thumbURL fallback:(video.isChannel ? nil : [RYTAPI thumbnailForVideoID:video.videoId]) maxPixels:480];

    self.openAction = openAction;
    self.queueAction = queueAction;
    self.queueButton.hidden = !queueAction;
    [self updateQueueButton];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityLabel = self.titleLabel.text;
    self.accessibilityValue = self.metadata.text;
    self.accessibilityHint = video.isChannel ? @"Abrir canal" : @"Reproducir video";
    [self setNeedsLayout];
}

- (BOOL)accessibilityActivate {
    if (!self.openAction) return NO;
    self.openAction();
    return YES;
}

- (BOOL)accessibilityToggleQueue:(UIAccessibilityCustomAction *)action {
    if (!self.queueAction) return NO;
    [self toggleQueue];
    return YES;
}

- (void)toggleQueue {
    if (!self.queueAction) return;
    self.queueAction();
    [self updateQueueButton];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                    [RYTLibraryStore queueContainsVideoID:self.videoID] ?
                                    @"Video agregado a la cola" : @"Video quitado de la cola");
}

@end
