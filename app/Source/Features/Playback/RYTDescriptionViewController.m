#import "RYTDescriptionViewController.h"
#import "RYTTheme.h"
#import "RYTVideoFormat.h"

@interface RYTDescriptionViewController () <UITextViewDelegate>
@property (nonatomic, copy) NSString *videoTitle;
@property (nonatomic, copy) NSString *metadata;
@property (nonatomic, copy) NSString *videoDescription;
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UILabel *heading;
@property (nonatomic, strong) UILabel *details;
@property (nonatomic, strong) UITextView *body;
@end

@implementation RYTDescriptionViewController

- (instancetype)initWithVideoTitle:(NSString *)title metadata:(NSString *)metadata description:(NSString *)description {
    self = [super init];
    if (!self) return nil;
    self.videoTitle = title;
    self.metadata = metadata;
    self.videoDescription = description;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    if (!self.title.length) self.title = @"Descripción";
    self.view.backgroundColor = RYTBackground();
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Cerrar"
        style:UIBarButtonItemStyleDone target:self action:@selector(close)];
    self.scroll = [UIScrollView new];
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];

    self.heading = [UILabel new];
    self.heading.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    self.heading.textColor = RYTText();
    self.heading.text = self.videoTitle;
    self.heading.numberOfLines = 0;
    self.heading.accessibilityTraits |= UIAccessibilityTraitHeader;
    [self.scroll addSubview:self.heading];

    self.details = [UILabel new];
    self.details.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.details.textColor = RYTMuted();
    self.details.text = self.metadata;
    self.details.numberOfLines = 0;
    [self.scroll addSubview:self.details];

    self.body = [UITextView new];
    self.body.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    self.body.text = self.videoDescription.length ? self.videoDescription : @"Este video no tiene descripción.";
    self.body.textColor = RYTText();
    self.body.backgroundColor = [UIColor clearColor];
    self.body.editable = NO;
    self.body.selectable = YES;
    self.body.dataDetectorTypes = UIDataDetectorTypeLink;
    self.body.linkTextAttributes = @{NSForegroundColorAttributeName: RYTAccent(),
                                     NSUnderlineStyleAttributeName: @(NSUnderlineStyleSingle)};
    self.body.delegate = self;
    self.body.scrollEnabled = NO;
    self.body.textContainerInset = UIEdgeInsetsZero;
    self.body.textContainer.lineFragmentPadding = 0;
    [self.scroll addSubview:self.body];
}

- (BOOL)textView:(UITextView *)textView shouldInteractWithURL:(NSURL *)url inRange:(NSRange)range {
    NSString *videoID = RYTVideoIDFromURL(url);
    if (videoID.length) {
        [self dismissViewControllerAnimated:YES completion:^{
            [[UIApplication sharedApplication] openURL:[NSURL URLWithString:
                [@"retroyt://watch/" stringByAppendingString:videoID]]];
        }];
        return NO;
    }
    return [@[@"http", @"https"] containsObject:url.scheme.lowercaseString ?: @""];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    self.scroll.frame = self.view.bounds;
    CGFloat width = MIN(560, MAX(0, self.scroll.bounds.size.width - 40));
    CGFloat x = floor((self.scroll.bounds.size.width - width) / 2);
    CGSize limit = CGSizeMake(width, CGFLOAT_MAX);
    self.heading.frame = CGRectMake(x, 24, width, [self.heading sizeThatFits:limit].height);
    self.details.frame = CGRectMake(x, CGRectGetMaxY(self.heading.frame) + 8, width,
                                    [self.details sizeThatFits:limit].height);
    self.body.frame = CGRectMake(x, CGRectGetMaxY(self.details.frame) + 22, width,
                                 [self.body sizeThatFits:limit].height);
    self.scroll.contentSize = CGSizeMake(self.scroll.bounds.size.width, CGRectGetMaxY(self.body.frame) + 26);
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
@end
