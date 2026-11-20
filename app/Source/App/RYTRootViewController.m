#import "RYTRootViewController.h"
#import "RYTDiscoveryViewController.h"
#import "RYTPlayerViewController.h"
#import "RYTSavedVideosViewController.h"
#import "RYTSettingsViewController.h"
#import "RYTIcons.h"
#import "RYTTheme.h"
#import "RYTVideoFormat.h"
#import "RYTLibraryStore.h"

@interface RYTRootViewController () <UITabBarControllerDelegate>
@property (nonatomic, strong) UITabBarController *tabs;
@property (nonatomic, copy) NSArray<UINavigationController *> *navigationControllers;
@property (nonatomic, assign) NSUInteger selectedIndexBeforeTap;
@end

@implementation RYTRootViewController

- (UINavigationController *)wrap:(UIViewController *)controller title:(NSString *)title icon:(RYTIcon)icon {
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:controller];
    nav.tabBarItem = [[UITabBarItem alloc] initWithTitle:title image:RYTIconImage(icon) selectedImage:RYTIconImage(icon)];
    nav.navigationBar.barStyle = UIBarStyleBlack;
    nav.navigationBar.translucent = NO;
    nav.navigationBar.barTintColor = RYTBackground();
    nav.navigationBar.tintColor = RYTAccent();
    nav.navigationBar.titleTextAttributes = @{NSForegroundColorAttributeName:RYTText()};
    return nav;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = RYTBackground();
    self.navigationControllers = @[
        [self wrap:[RYTDiscoveryViewController new] title:@"Buscar" icon:RYTIconSearch],
        [self wrap:[[RYTSavedVideosViewController alloc] initForQueue:YES] title:@"Cola" icon:RYTIconQueue],
        [self wrap:[[RYTSavedVideosViewController alloc] initForQueue:NO] title:@"Historial" icon:RYTIconHistory],
        [self wrap:[RYTSettingsViewController new] title:@"Ajustes" icon:RYTIconSettings]
    ];
    self.tabs = [UITabBarController new];
    self.tabs.tabBar.barStyle = UIBarStyleBlack;
    self.tabs.tabBar.barTintColor = RYTSurface();
    self.tabs.tabBar.tintColor = RYTAccent();
    self.tabs.tabBar.translucent = NO;
    self.tabs.delegate = self;
    self.tabs.viewControllers = self.navigationControllers;
    self.tabs.selectedIndex = RYTTabDiscover;
    self.tabs.view.frame = self.view.bounds;
    self.tabs.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addChildViewController:self.tabs];
    [self.view addSubview:self.tabs.view];
    [self.tabs didMoveToParentViewController:self];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateQueueBadge)
                            name:RYTLibraryDidChangeNotification object:nil];
    [self updateQueueBadge];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)updateQueueBadge {
    NSUInteger count = [RYTLibraryStore queue].count;
    self.navigationControllers[RYTTabQueue].tabBarItem.badgeValue =
        count ? [NSString stringWithFormat:@"%lu", (unsigned long)count] : nil;
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

- (void)stopPlaybackOutsideNavigation:(UINavigationController *)selected {
    for (UINavigationController *nav in self.navigationControllers) {
        if (nav == selected) continue;
        UIViewController *top = nav.topViewController;
        if ([top isKindOfClass:[RYTPlayerViewController class]]) {
            [(RYTPlayerViewController *)top stopPlayback];
        }
    }
}

- (BOOL)tabBarController:(UITabBarController *)tabs shouldSelectViewController:(UIViewController *)controller {
    self.selectedIndexBeforeTap = tabs.selectedIndex;
    return YES;
}

- (void)tabBarController:(UITabBarController *)tabs didSelectViewController:(UIViewController *)controller {
    UINavigationController *nav = (UINavigationController *)controller;
    [self stopPlaybackOutsideNavigation:nav];
    if (self.selectedIndexBeforeTap == tabs.selectedIndex && nav.viewControllers.count > 1) {
        [nav popToRootViewControllerAnimated:YES];
    }
}

- (void)selectTab:(RYTTab)tab {
    if (tab >= self.navigationControllers.count) return;
    [self stopPlaybackOutsideNavigation:self.navigationControllers[tab]];
    self.tabs.selectedIndex = tab;
}

- (void)openVideoID:(NSString *)videoID {
    if (!videoID.length) return;
    [self stopPlaybackOutsideNavigation:nil];
    [self selectTab:RYTTabDiscover];
    UINavigationController *nav = self.navigationControllers[RYTTabDiscover];
    [nav popToRootViewControllerAnimated:NO];
    RYTVideo *video = [RYTVideo new];
    video.videoId = videoID;
    [nav pushViewController:[RYTPlayerViewController playerForVideo:video] animated:YES];
}

@end
