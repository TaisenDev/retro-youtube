#import "RYTAPI.h"
#import "RYTSavedVideoCell.h"
#import "RYTVideo.h"
#import "RYTTheme.h"
#import "RYTThumbnailView.h"
#import "RYTVideoFormat.h"

@interface RYTSavedVideoCell ()
@property (nonatomic, strong) UIImageView *thumbnail;
@property (nonatomic, strong) UILabel *videoTitle;
@property (nonatomic, strong) UILabel *detail;
@property (nonatomic, strong) UIProgressView *progress;
@end

@implementation RYTSavedVideoCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuse {
    self = [super initWithStyle:style reuseIdentifier:reuse];
    if (!self) return nil;
    RYTStyleCell(self);
    self.backgroundColor = RYTBackground();
    self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    self.thumbnail = [UIImageView new];
    self.thumbnail.contentMode = UIViewContentModeScaleAspectFill;
    self.thumbnail.clipsToBounds = YES;
    self.thumbnail.backgroundColor = RYTSurface();
    self.thumbnail.layer.cornerRadius = 4;
    [self.contentView addSubview:self.thumbnail];
    self.videoTitle = [UILabel new];
    self.videoTitle.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    self.videoTitle.textColor = RYTText();
    self.videoTitle.numberOfLines = 2;
    [self.contentView addSubview:self.videoTitle];
    self.detail = [UILabel new];
    self.detail.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.detail.textColor = RYTMuted();
    self.detail.adjustsFontSizeToFitWidth = YES;
    self.detail.minimumScaleFactor = 0.85;
    [self.contentView addSubview:self.detail];
    self.progress = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.progress.progressTintColor = RYTAccent();
    self.progress.trackTintColor = RYTDivider();
    [self.contentView addSubview:self.progress];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityHint = @"Reproducir video";
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width;
    CGFloat height = self.contentView.bounds.size.height;
    CGFloat thumbnailWidth = width >= 450 ? 128 : 84;
    CGFloat thumbnailHeight = thumbnailWidth * 9 / 16;
    self.thumbnail.frame = CGRectMake(16, floor((height - thumbnailHeight) / 2), thumbnailWidth, thumbnailHeight);
    self.progress.frame = CGRectMake(16, CGRectGetMaxY(self.thumbnail.frame) - 3, thumbnailWidth, 3);
    CGFloat x = CGRectGetMaxX(self.thumbnail.frame) + 14;
    CGFloat labelsWidth = MAX(0, width - x - 12);
    CGFloat titleHeight = ceil(self.videoTitle.font.lineHeight * 2);
    CGFloat detailHeight = ceil(self.detail.font.lineHeight);
    CGFloat y = MAX(2, floor((height - titleHeight - detailHeight) / 2));
    self.videoTitle.frame = CGRectMake(x, y, labelsWidth, titleHeight);
    self.detail.frame = CGRectMake(x, y + titleHeight + 2, labelsWidth, detailHeight);
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [self.thumbnail ryt_cancelLoad];
    self.thumbnail.image = nil;
}

- (void)configureWithVideo:(RYTVideo *)video position:(NSTimeInterval)position
                annotation:(NSString *)annotation {
    self.videoTitle.text = video.title.length ? video.title : @"Video";
    [self.thumbnail ryt_loadURL:video.thumbURL fallback:(video.isChannel ? nil : [RYTAPI thumbnailForVideoID:video.videoId]) maxPixels:192];
    NSMutableArray *labels = [NSMutableArray array];
    if (annotation.length) [labels addObject:annotation];
    if (position > 0) {
        NSString *time = RYTFormatDuration([@((NSInteger)position) stringValue]);
        [labels addObject:[@"Continuar desde " stringByAppendingString:time]];
    } else if (video.channel.length) {
        [labels addObject:video.channel];
    }
    self.detail.text = [labels componentsJoinedByString:@" · "];
    NSTimeInterval duration = video.duration.doubleValue;
    self.progress.hidden = position <= 0 || duration <= 0;
    self.progress.progress = duration > 0 ? MIN(1, position / duration) : 0;
    self.accessibilityLabel = self.videoTitle.text;
    self.accessibilityValue = self.detail.text;
}

@end
