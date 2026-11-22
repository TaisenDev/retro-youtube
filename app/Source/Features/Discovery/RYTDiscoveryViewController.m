#import "RYTDiscoveryViewController.h"
#import "RYTSearchHistoryViewController.h"
#import "RYTPlayerViewController.h"
#import "RYTVideoTile.h"
#import "RYTAPI.h"
#import "RYTYouTubeAuth.h"
#import "RYTLibraryStore.h"
#import "RYTTheme.h"
#import "RYTVideoFormat.h"

typedef NS_ENUM(NSUInteger, RYTDiscoveryFeed) {
    RYTDiscoveryStart, RYTDiscoverySearch, RYTDiscoveryChannel
};

static UITextField *RYTSearchField(UIView *view) {
    if ([view isKindOfClass:[UITextField class]]) return (UITextField *)view;
    for (UIView *child in view.subviews) {
        UITextField *field = RYTSearchField(child);
        if (field) return field;
    }
    return nil;
}

@interface RYTSearchBar : UISearchBar
@property (nonatomic) BOOL large;
@end

@implementation RYTSearchBar
- (void)layoutSubviews {
    [super layoutSubviews];
    UITextField *field = RYTSearchField(self);
    UIFont *body = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    if (field) field.font = self.large ? [UIFont systemFontOfSize:body.pointSize + 4] : body;
    if (field && self.large) {
        CGRect frame = field.frame;
        frame.origin.y = floor(CGRectGetMidY(frame) - 24);
        frame.size.height = 48;
        field.frame = frame;
    }
}
@end

@interface RYTDiscoveryViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UISearchBarDelegate>
@property (nonatomic, strong) RYTSearchBar *searchBar;
@property (nonatomic, strong) UISegmentedControl *filters;
@property (nonatomic, strong) UICollectionView *collection;
@property (nonatomic, strong) UILabel *heading;
@property (nonatomic, strong) UILabel *summary;
@property (nonatomic, strong) UIButton *more;
@property (nonatomic, strong) UIButton *resume;
@property (nonatomic, strong) UIRefreshControl *refresh;
@property (nonatomic, strong) RYTVideo *resumeVideo;
@property (nonatomic) CGFloat lastLayoutWidth;
@property (nonatomic, strong) RYTContentStateView *state;
@property (nonatomic, copy) NSArray<RYTVideo *> *videos;
@property (nonatomic, copy) NSString *query;
@property (nonatomic, assign) RYTDiscoveryFeed feed;
@property (nonatomic, assign) NSUInteger generation;
@property (nonatomic, assign) NSInteger page;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, assign) BOOL moreAvailable;
@end

@implementation RYTDiscoveryViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.edgesForExtendedLayout = UIRectEdgeNone;
    self.automaticallyAdjustsScrollViewInsets = NO;
    BOOL channel = self.channelBrowseID.length > 0;
    self.title = channel ? self.channelDisplayName : @"RetroYT";
    self.view.backgroundColor = RYTBackground();
    self.videos = @[];

    self.heading = [UILabel new];
    self.heading.font = [UIFont boldSystemFontOfSize:30];
    self.heading.textColor = RYTText();
    self.heading.adjustsFontSizeToFitWidth = YES;
    self.heading.minimumScaleFactor = 0.8;
    self.heading.accessibilityTraits |= UIAccessibilityTraitHeader;
    [self.view addSubview:self.heading];

    if (!channel) {
        self.searchBar = [[RYTSearchBar alloc] initWithFrame:CGRectZero];
        self.searchBar.barStyle = UIBarStyleBlack;
        self.searchBar.searchBarStyle = UISearchBarStyleProminent;
        self.searchBar.backgroundImage = [UIImage new];
        self.searchBar.tintColor = RYTAccent();
        self.searchBar.placeholder = @"Video, canal o enlace de YouTube";
        self.searchBar.accessibilityLabel = @"Buscar videos";
        self.searchBar.delegate = self;
        self.searchBar.returnKeyType = UIReturnKeySearch;
        self.searchBar.autocapitalizationType = UITextAutocapitalizationTypeNone;
        self.searchBar.autocorrectionType = UITextAutocorrectionTypeNo;
        [self.view addSubview:self.searchBar];

        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Recientes"
                  style:UIBarButtonItemStylePlain target:self action:@selector(openRecentSearches)];
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Explorar"
                  style:UIBarButtonItemStylePlain target:self action:@selector(showExploreMenu)];

        self.filters = [[UISegmentedControl alloc] initWithItems:@[@"Todo", @"Videos", @"Canales"]];
        self.filters.tintColor = RYTAccent();
        self.filters.selectedSegmentIndex = 0;
        [self.filters addTarget:self action:@selector(filterChanged) forControlEvents:UIControlEventValueChanged];
        [self.view addSubview:self.filters];

        self.resume = [UIButton buttonWithType:UIButtonTypeSystem];
        self.resume.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        self.resume.contentEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 16);
        self.resume.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        self.resume.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        self.resume.tintColor = RYTAccent();
        self.resume.backgroundColor = RYTSurface();
        self.resume.layer.cornerRadius = 8;
        [self.resume addTarget:self action:@selector(resumeLastVideo) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:self.resume];
    }

    self.summary = [UILabel new];
    self.summary.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.summary.textColor = RYTMuted();
    [self.view addSubview:self.summary];

    UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
    layout.minimumInteritemSpacing = 18;
    layout.minimumLineSpacing = 24;
    self.collection = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    self.collection.backgroundColor = RYTBackground();
    self.collection.dataSource = self;
    self.collection.delegate = self;
    self.collection.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.collection.alwaysBounceVertical = YES;
    [self.collection registerClass:[RYTVideoTile class] forCellWithReuseIdentifier:@"Video"];
    [self.view addSubview:self.collection];
    if (!channel) {
        self.refresh = [UIRefreshControl new];
        self.refresh.tintColor = RYTAccent();
        [self.refresh addTarget:self action:@selector(refreshHome) forControlEvents:UIControlEventValueChanged];
        [self.collection addSubview:self.refresh];
    }

    self.more = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.more setTitle:@"Ver más resultados" forState:UIControlStateNormal];
    self.more.backgroundColor = RYTSurface();
    self.more.tintColor = RYTAccent();
    [self.more addTarget:self action:@selector(loadNextPage) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.more];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(accountChanged)
                            name:RYTYouTubeAccountDidChangeNotification object:nil];
    [self startFeed:channel ? RYTDiscoveryChannel : RYTDiscoveryStart];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self updateResumeVideo];
    for (RYTVideoTile *tile in self.collection.visibleCells) [tile updateQueueButton];
}

- (void)resumeLastVideo {
    if (self.resumeVideo) [self openVideo:self.resumeVideo];
}

- (void)refreshHome {
    if (self.feed == RYTDiscoveryStart && [[RYTYouTubeAuth sharedAuth] isSignedIn]) {
        if (!self.loading) [self requestPage:1];
    } else [self.refresh endRefreshing];
}

- (void)updateResumeVideo {
    BOOL home = self.feed == RYTDiscoveryStart && [[RYTYouTubeAuth sharedAuth] isSignedIn];
    self.resumeVideo = home ? [RYTLibraryStore inProgress].firstObject : nil;
    self.resume.hidden = !self.resumeVideo;
    [self.resume setTitle:(self.resumeVideo ? [@"Continuar · " stringByAppendingString:self.resumeVideo.title ?: @"Video"] : nil)
                 forState:UIControlStateNormal];
    [self.view setNeedsLayout];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGSize size = self.view.bounds.size;
    CGFloat inset = size.width >= 600 ? 28 : 16;
    CGFloat width = MAX(0, size.width - inset * 2);
    BOOL guestHome = self.feed == RYTDiscoveryStart && ![[RYTYouTubeAuth sharedAuth] isSignedIn];
    self.heading.hidden = guestHome;
    self.collection.hidden = guestHome;
    self.summary.hidden = guestHome;
    self.searchBar.large = guestHome;
    [self.searchBar setNeedsLayout];
    if (guestHome) {
        CGFloat fieldWidth = MIN(width, 540);
        CGFloat center = size.height * (self.searchBar.isFirstResponder ? 0.33 : 0.46);
        self.searchBar.frame = CGRectMake((size.width - fieldWidth) / 2, MAX(12, center - 34), fieldWidth, 68);
        self.filters.hidden = YES;
        return;
    }
    CGFloat top = 14;
    if (self.searchBar) {
        BOOL showFilters = self.feed == RYTDiscoverySearch;
        self.filters.hidden = !showFilters;
        self.searchBar.frame = CGRectMake(inset - 8, top, width + 16, 54);
        top += 56;
        if (showFilters) {
            self.filters.frame = CGRectMake(inset, top, MIN(width, 310), 44);
            top += 52;
        }
    }
    if (self.resume && !self.resume.hidden) {
        self.resume.frame = CGRectMake(inset, top, width, 46);
        top += 60;
    }
    self.heading.frame = CGRectMake(inset, top, width, 42);
    top += 46;
    self.summary.frame = CGRectMake(inset, top, width, 21);
    top += self.summary.text.length ? 28 : 4;
    CGFloat footer = self.more.hidden ? 0 : 50;
    self.collection.frame = CGRectMake(0, top, size.width, MAX(0, size.height - top - footer));
    if (self.lastLayoutWidth != size.width) {
        self.lastLayoutWidth = size.width;
        ((UICollectionViewFlowLayout *)self.collection.collectionViewLayout).sectionInset =
            UIEdgeInsetsMake(4, inset, 18, inset);
        [self.collection.collectionViewLayout invalidateLayout];
    }
    self.more.frame = CGRectMake(0, size.height - footer, size.width, footer);
    self.state.frame = self.collection.frame;
}

- (void)showState:(NSString *)title message:(NSString *)message
      actionTitle:(NSString *)actionTitle action:(void (^)(void))action {
    [self.state removeFromSuperview];
    self.state = nil;
    if (!title) return;
    self.state = [[RYTContentStateView alloc] initWithTitle:title message:message actionTitle:actionTitle action:action];
    [self.view addSubview:self.state];
    [self.view setNeedsLayout];
}

- (void)updateHeader {
    switch (self.feed) {
        case RYTDiscoveryStart:
            self.heading.text = @"Descubrir";
            break;
        case RYTDiscoverySearch: self.heading.text = @"Resultados"; break;
        case RYTDiscoveryChannel: self.heading.text = self.channelDisplayName ?: @"Videos del canal"; break;
    }
    if (self.feed == RYTDiscoveryStart) {
        self.summary.text = @"Publicaciones recientes de tus suscripciones";
    } else if (self.videos.count) {
        self.summary.text = self.videos.count == 1 ? @"1 resultado" :
            [NSString stringWithFormat:@"%lu resultados", (unsigned long)self.videos.count];
    } else {
        self.summary.text = nil;
    }
    self.more.hidden = !self.moreAvailable;
    self.more.enabled = !self.loading;
    [self.more setTitle:(self.loading ? @"Cargando más…" : @"Ver más resultados") forState:UIControlStateNormal];
    [self.view setNeedsLayout];
}

- (void)startFeed:(RYTDiscoveryFeed)feed {
    self.feed = feed;
    [self.refresh endRefreshing];
    self.refresh.hidden = feed != RYTDiscoveryStart;
    self.generation++;
    self.videos = @[];
    self.page = 0;
    self.moreAvailable = NO;
    self.loading = NO;
    [self.collection reloadData];
    [self.collection setContentOffset:CGPointZero animated:NO];
    [self updateResumeVideo];
    [self updateHeader];
    [self showState:nil message:nil actionTitle:nil action:nil];
    if (feed == RYTDiscoveryStart && ![[RYTYouTubeAuth sharedAuth] isSignedIn]) return;
    [self requestPage:1];
}

- (void)requestPage:(NSInteger)page {
    NSUInteger generation = self.generation;
    self.loading = YES;
    [self updateHeader];
    if (page == 1 && !self.videos.count)
        [self showState:@"Cargando videos…" message:nil actionTitle:nil action:nil];

    __weak typeof(self) weakSelf = self;
    void (^done)(NSArray *, NSError *) = ^(NSArray *items, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.generation != generation) return;
        self.loading = NO;
        [self.refresh endRefreshing];
        if (error) {
            if (page == 1 && !self.videos.count) {
                __weak typeof(self) retryTarget = self;
                [self showState:@"No se pudieron cargar los videos" message:error.localizedDescription
                    actionTitle:@"Volver a intentar" action:^{ [retryTarget requestPage:1]; }];
            } else {
                UIAlertController *notice = [UIAlertController alertControllerWithTitle:@"No se pudieron cargar más videos"
                    message:error.localizedDescription preferredStyle:UIAlertControllerStyleAlert];
                [notice addAction:[UIAlertAction actionWithTitle:@"Aceptar" style:UIAlertActionStyleDefault handler:nil]];
                if (self.view.window) [self presentViewController:notice animated:YES completion:nil];
            }
            [self updateHeader];
            return;
        }
        self.page = page;
        NSMutableSet *identifiers = [NSMutableSet new];
        NSArray *existing = page == 1 ? @[] : self.videos;
        NSMutableArray *merged = [existing mutableCopy];
        for (RYTVideo *video in existing) {
            NSString *key = video.isChannel ? video.browseID : video.videoId;
            if (key.length) [identifiers addObject:key];
        }
        NSUInteger previousCount = merged.count;
        for (RYTVideo *video in items) {
            NSString *key = video.isChannel ? video.browseID : video.videoId;
            if (!key.length || [identifiers containsObject:key]) continue;
            [identifiers addObject:key];
            [merged addObject:video];
        }
        self.videos = merged;
        self.moreAvailable = (self.feed == RYTDiscoverySearch || self.feed == RYTDiscoveryChannel) &&
                             items.count >= 20 && merged.count > previousCount;
        [self.collection reloadData];
        if (merged.count) [self showState:nil message:nil actionTitle:nil action:nil];
        else [self showState:self.feed == RYTDiscoveryStart ? @"Todavía no hay publicaciones" : @"Sin resultados"
                     message:self.feed == RYTDiscoveryStart ? @"Aquí aparecerán videos de tus suscripciones." : @"Prueba otro nombre o un enlace de YouTube."
                     actionTitle:nil action:nil];
        [self updateHeader];
    };

    if (self.feed == RYTDiscoveryChannel) [RYTAPI browseChannel:self.channelBrowseID page:page completion:done];
    else if (self.feed == RYTDiscoveryStart) [RYTAPI home:done];
    else {
        NSString *filter = @[@"all", @"videos", @"channels"][MAX(0, self.filters.selectedSegmentIndex)];
        [RYTAPI search:self.query filter:filter page:page completion:done];
    }
}

- (void)openRecentSearches {
    [self.searchBar resignFirstResponder];
    [self.navigationController pushViewController:[RYTSearchHistoryViewController new] animated:YES];
}

- (void)showExploreMenu {
    [self.searchBar resignFirstResponder];
    UIAlertController *actions = [UIAlertController alertControllerWithTitle:@"Explorar"
        message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    if (self.feed != RYTDiscoveryStart) {
        NSString *home = [[RYTYouTubeAuth sharedAuth] isSignedIn] ? @"Descubrir" : @"Volver al inicio";
        [actions addAction:[UIAlertAction actionWithTitle:home style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *action) { [weakSelf search:@""]; }]];
    }
    for (NSString *topic in @[@"Música", @"Juegos", @"Noticias", @"Deportes", @"Tráilers", @"Tecnología", @"En vivo"]) {
        [actions addAction:[UIAlertAction actionWithTitle:topic style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *action) { [weakSelf search:topic]; }]];
    }
    [actions addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
    actions.popoverPresentationController.barButtonItem = self.navigationItem.leftBarButtonItem;
    [self presentViewController:actions animated:YES completion:nil];
}

- (void)loadNextPage {
    if (!self.loading && self.moreAvailable) [self requestPage:self.page + 1];
}

- (void)filterChanged {
    [self.searchBar resignFirstResponder];
    [self startFeed:RYTDiscoverySearch];
}

- (void)accountChanged {
    if (self.feed == RYTDiscoveryStart) [self startFeed:self.feed];
}

- (void)search:(NSString *)query {
    (void)self.view;
    self.query = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    self.searchBar.text = self.query;
    [self.searchBar resignFirstResponder];
    if (!self.query.length) {
        [self startFeed:RYTDiscoveryStart];
        return;
    }
    NSString *videoID = RYTVideoIDFromURL([NSURL URLWithString:self.query]);
    if (videoID.length) {
        RYTVideo *video = [RYTVideo new];
        video.videoId = videoID;
        [self.navigationController pushViewController:[RYTPlayerViewController playerForVideo:video] animated:YES];
        return;
    }
    self.filters.selectedSegmentIndex = 0;
    [RYTLibraryStore saveSearch:self.query];
    [self startFeed:RYTDiscoverySearch];
}

- (void)searchBarTextDidBeginEditing:(UISearchBar *)searchBar {
    [searchBar setShowsCancelButton:YES animated:YES];
    [self.view setNeedsLayout];
}

- (void)searchBarTextDidEndEditing:(UISearchBar *)searchBar {
    [searchBar setShowsCancelButton:NO animated:YES];
    [self.view setNeedsLayout];
}

- (void)searchBarCancelButtonClicked:(UISearchBar *)searchBar {
    searchBar.text = self.feed == RYTDiscoverySearch ? self.query : @"";
    [searchBar resignFirstResponder];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar { [self search:searchBar.text]; }

- (NSInteger)collectionView:(UICollectionView *)collection numberOfItemsInSection:(NSInteger)section {
    return self.videos.count;
}

- (CGSize)collectionView:(UICollectionView *)collection layout:(UICollectionViewLayout *)layout
 sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat width = collection.bounds.size.width;
    NSUInteger columns = width >= 880 ? 3 : (width >= 540 ? 2 : 1);
    UIEdgeInsets insets = ((UICollectionViewFlowLayout *)layout).sectionInset;
    CGFloat card = MAX(1, floor((width - insets.left - insets.right - 18 * (columns - 1)) / columns));
    CGFloat labels = 13 + 2 * [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline].lineHeight +
                     [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote].lineHeight;
    return CGSizeMake(card, ceil(card * 9 / 16 + labels));
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collection cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    RYTVideoTile *tile = [collection dequeueReusableCellWithReuseIdentifier:@"Video" forIndexPath:indexPath];
    RYTVideo *video = self.videos[indexPath.item];
    void (^queueAction)(void) = nil;
    if (!video.isChannel) {
        queueAction = ^{
            if ([RYTLibraryStore queueContainsVideoID:video.videoId]) [RYTLibraryStore removeFromQueue:video.videoId];
            else [RYTLibraryStore addToQueue:video];
        };
    }
    __weak typeof(self) weakSelf = self;
    [tile configureWithVideo:video openAction:^{ [weakSelf openVideo:video]; } queueAction:queueAction];
    return tile;
}

- (void)collectionView:(UICollectionView *)collection didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    [collection deselectItemAtIndexPath:indexPath animated:NO];
    [self openVideo:self.videos[indexPath.item]];
}

- (void)openVideo:(RYTVideo *)video {
    if (video.isChannel) {
        RYTDiscoveryViewController *channel = [RYTDiscoveryViewController new];
        channel.channelBrowseID = video.browseID;
        channel.channelDisplayName = video.title;
        [self.navigationController pushViewController:channel animated:YES];
    } else {
        [self.navigationController pushViewController:[RYTPlayerViewController playerForVideo:video] animated:YES];
    }
}

@end
