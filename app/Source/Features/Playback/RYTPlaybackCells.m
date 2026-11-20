#import "RYTPlaybackCells.h"
#import "RYTTheme.h"

@implementation RYTTitleCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuse {
    self = [super initWithStyle:style reuseIdentifier:reuse];
    if (!self) return nil;
    self.backgroundColor = RYTBackground();
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _titleLabel = [UILabel new];
    _titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    _titleLabel.textColor = RYTText();
    _titleLabel.numberOfLines = 3;
    _titleLabel.accessibilityTraits |= UIAccessibilityTraitHeader;
    [self.contentView addSubview:_titleLabel];
    _metaLabel = [UILabel new];
    _metaLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    _metaLabel.textColor = RYTMuted();
    [self.contentView addSubview:_metaLabel];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = MAX(0, self.contentView.bounds.size.width - 36);
    CGFloat titleHeight = MIN(self.titleLabel.font.lineHeight * 3,
                              [self.titleLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
    self.titleLabel.frame = CGRectMake(18, 14, width, ceil(titleHeight));
    self.metaLabel.frame = CGRectMake(18, CGRectGetMaxY(self.titleLabel.frame) + 5,
                                      width, ceil(self.metaLabel.font.lineHeight + 2));
}

@end

@implementation RYTDescCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuse {
    self = [super initWithStyle:style reuseIdentifier:reuse];
    if (!self) return nil;
    RYTStyleCell(self);
    self.backgroundColor = RYTBackground();
    _headerLabel = [UILabel new];
    _headerLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    _headerLabel.textColor = RYTMuted();
    [self.contentView addSubview:_headerLabel];
    _descLabel = [UILabel new];
    _descLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _descLabel.textColor = RYTText();
    _descLabel.numberOfLines = 3;
    [self.contentView addSubview:_descLabel];
    _moreLabel = [UILabel new];
    _moreLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    _moreLabel.textColor = RYTAccent();
    _moreLabel.text = @"Ver descripción completa";
    [self.contentView addSubview:_moreLabel];
    return self;
}

+ (CGFloat)rowHeight {
    CGFloat footnote = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote].lineHeight;
    CGFloat body = [UIFont preferredFontForTextStyle:UIFontTextStyleBody].lineHeight;
    return ceil(3 * body + 2 * footnote + 36);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = MAX(0, self.contentView.bounds.size.width - 36);
    self.headerLabel.frame = CGRectMake(18, 10, width, ceil(self.headerLabel.font.lineHeight));
    CGFloat top = CGRectGetMaxY(self.headerLabel.frame) + 5;
    self.descLabel.frame = CGRectMake(18, top, width, ceil(self.descLabel.font.lineHeight * 3));
    self.moreLabel.frame = CGRectMake(18, CGRectGetMaxY(self.descLabel.frame) + 5, width, ceil(self.moreLabel.font.lineHeight));
}

@end

@implementation RYTSeekGestureSurface
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height;
    BOOL side = point.x < width * 0.28 || point.x > width * 0.72;
    BOOL middleBand = point.y > height * 0.22 && point.y < height * 0.76;
    return side && middleBand;
}
@end
