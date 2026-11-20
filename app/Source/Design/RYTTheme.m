#import "RYTTheme.h"

static UIColor *RYTColor(NSUInteger hex) {
    return [UIColor colorWithRed:((hex >> 16) & 255) / 255.0
                           green:((hex >> 8) & 255) / 255.0
                            blue:(hex & 255) / 255.0 alpha:1];
}

UIColor *RYTBackground(void) { return RYTColor(0x171715); }
UIColor *RYTSurface(void) { return RYTColor(0x242420); }
UIColor *RYTText(void) { return RYTColor(0xF4F0E6); }
UIColor *RYTMuted(void) { return RYTColor(0xBBB4A5); }
UIColor *RYTAccent(void) { return RYTColor(0xF3BD69); }
UIColor *RYTDivider(void) { return RYTColor(0x403C32); }
UIColor *RYTDanger(void) { return RYTColor(0xFF9D90); }

void RYTStyleTable(UITableView *table) {
    table.backgroundColor = RYTBackground();
    table.separatorColor = RYTDivider();
    table.tintColor = RYTAccent();
    table.estimatedRowHeight = 0;
}

void RYTStyleCell(UITableViewCell *cell) {
    cell.backgroundColor = RYTSurface();
    cell.textLabel.textColor = RYTText();
    cell.detailTextLabel.textColor = RYTMuted();
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    cell.textLabel.adjustsFontSizeToFitWidth = YES;
    cell.textLabel.minimumScaleFactor = 0.8;
    cell.detailTextLabel.adjustsFontSizeToFitWidth = YES;
    cell.detailTextLabel.minimumScaleFactor = 0.85;
    if (!cell.selectedBackgroundView) {
        cell.selectedBackgroundView = [UIView new];
        cell.selectedBackgroundView.backgroundColor = RYTDivider();
    }
}

UILabel *RYTSectionLabel(NSString *title, CGFloat width) {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(20, 0, MAX(0, width - 40), 40)];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    label.textColor = RYTMuted();
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    label.text = title;
    label.accessibilityTraits |= UIAccessibilityTraitHeader;
    return label;
}

@interface RYTContentStateView ()
@property (nonatomic, strong) UILabel *heading;
@property (nonatomic, strong) UILabel *message;
@property (nonatomic, strong) UIButton *button;
@property (nonatomic, copy) void (^action)(void);
@end

@implementation RYTContentStateView

- (instancetype)initWithTitle:(NSString *)title message:(NSString *)message
                  actionTitle:(NSString *)actionTitle action:(void (^)(void))action {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    self.heading = [UILabel new];
    self.heading.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    self.heading.textColor = RYTText();
    self.heading.text = title;
    self.heading.numberOfLines = 0;
    self.heading.textAlignment = NSTextAlignmentCenter;
    self.heading.accessibilityTraits |= UIAccessibilityTraitHeader;
    [self addSubview:self.heading];
    self.message = [UILabel new];
    self.message.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    self.message.textColor = RYTMuted();
    self.message.text = message;
    self.message.numberOfLines = 0;
    self.message.textAlignment = NSTextAlignmentCenter;
    [self addSubview:self.message];
    self.action = action;
    if (actionTitle.length && action) {
        self.button = [UIButton buttonWithType:UIButtonTypeSystem];
        [self.button setTitle:actionTitle forState:UIControlStateNormal];
        self.button.tintColor = RYTAccent();
        self.button.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        [self.button addTarget:self action:@selector(performAction) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:self.button];
    }
    return self;
}

- (void)performAction { if (self.action) self.action(); }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = MIN(460, MAX(0, self.bounds.size.width - 40));
    CGFloat x = floor((self.bounds.size.width - width) / 2);
    CGSize bounds = CGSizeMake(width, CGFLOAT_MAX);
    CGFloat heading = ceil([self.heading sizeThatFits:bounds].height);
    CGFloat message = ceil([self.message sizeThatFits:bounds].height);
    CGFloat block = heading + message + (self.button ? 62 : 10);
    CGFloat y = MAX(16, floor((self.bounds.size.height - block) * 0.36));
    self.heading.frame = CGRectMake(x, y, width, heading);
    self.message.frame = CGRectMake(x, y + heading + 10, width, message);
    self.button.frame = CGRectMake(x, y + heading + message + 16, width, 46);
}

@end
