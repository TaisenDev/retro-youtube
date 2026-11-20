#import "RYTAppDelegate.h"
#import "RYTRootViewController.h"
#import "RYTVideoFormat.h"
#import "RYTTheme.h"

@implementation RYTAppDelegate

- (BOOL)handleIncomingURL:(NSURL *)url {
    if (![url.scheme.lowercaseString isEqualToString:@"retroyt"]) return NO;
    RYTRootViewController *root = (RYTRootViewController *)self.window.rootViewController;
    if (!root) return NO;
    (void)root.view; // crear tabs y navegación antes de enrutar un cold launch
    if ([url.host.lowercaseString isEqualToString:@"home"] ||
        [url.path.lowercaseString isEqualToString:@"/home"]) {
        [root selectTab:RYTTabDiscover];
        return YES;
    }
    NSString *videoId = RYTVideoIDFromURL(url);
    if (!videoId.length) return NO;
    [root openVideoID:videoId];
    return YES;
}

- (BOOL)application:(UIApplication *)application openURL:(NSURL *)url
  sourceApplication:(NSString *)sourceApplication annotation:(id)annotation {
    return [self handleIncomingURL:url];
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    [[UIBarButtonItem appearance] setTintColor:RYTAccent()];
    [[UITabBarItem appearance] setTitleTextAttributes:@{NSForegroundColorAttributeName:RYTMuted()}
                                             forState:UIControlStateNormal];
    [[UITabBarItem appearance] setTitleTextAttributes:@{NSForegroundColorAttributeName:RYTAccent()}
                                             forState:UIControlStateSelected];
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = RYTBackground();
    RYTRootViewController *root = [RYTRootViewController new];
    self.window.rootViewController = root;
    [self.window makeKeyAndVisible];
    NSURL *launchURL = options[UIApplicationLaunchOptionsURLKey];
    if (launchURL) [self handleIncomingURL:launchURL];
    return YES;
}

@end
