#import "RYTSavedVideosViewController.h"
#import "RYTSavedVideoCell.h"
#import "RYTLibraryStore.h"
#import "RYTPlayerViewController.h"
#import "RYTRootViewController.h"
#import "RYTTheme.h"

@interface RYTSavedVideosViewController ()
@property (nonatomic, assign) BOOL queue;
@property (nonatomic, strong) UISegmentedControl *filter;
@property (nonatomic, copy) NSArray<RYTVideo *> *videos;
@end

@implementation RYTSavedVideosViewController

- (instancetype)initForQueue:(BOOL)queue {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) self.queue = queue;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.queue ? @"Cola" : @"Historial";
    RYTStyleTable(self.tableView);
    self.tableView.tableFooterView = [UIView new];
    [self.tableView registerClass:[RYTSavedVideoCell class] forCellReuseIdentifier:@"SavedVideo"];

    if (self.queue) {
        self.navigationItem.rightBarButtonItem = self.editButtonItem;
        self.editButtonItem.title = @"Editar";
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
            initWithTitle:@"Reproducir primero" style:UIBarButtonItemStylePlain target:self action:@selector(playFirst)];
    } else {
        self.filter = [[UISegmentedControl alloc] initWithItems:@[@"Todo", @"En curso"]];
        self.filter.selectedSegmentIndex = 0;
        self.filter.tintColor = RYTAccent();
        [self.filter addTarget:self action:@selector(reloadVideos) forControlEvents:UIControlEventValueChanged];
        self.navigationItem.titleView = self.filter;
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Borrar"
            style:UIBarButtonItemStylePlain target:self action:@selector(confirmClearHistory)];
    }
    [self reloadVideos];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadVideos];
}

- (void)reloadVideos {
    if (self.queue) self.videos = [RYTLibraryStore queue];
    else self.videos = self.filter.selectedSegmentIndex == 1 ? [RYTLibraryStore inProgress] : [RYTLibraryStore history];

    NSUInteger count = self.queue ? self.videos.count : [RYTLibraryStore history].count;
    self.navigationItem.rightBarButtonItem.enabled = count > 0;
    self.navigationItem.leftBarButtonItem.enabled = count > 0 && !self.editing;
    self.tableView.backgroundView = nil;
    if (!self.videos.count) {
        __weak typeof(self) weakSelf = self;
        if (self.queue) {
            self.tableView.backgroundView = [[RYTContentStateView alloc] initWithTitle:@"Tu cola está vacía"
                message:@"Usa el botón de agregar en los resultados o en el reproductor. Puedes cambiar el orden desde Editar."
                actionTitle:@"Buscar videos" action:^{ [weakSelf showDiscovery]; }];
        } else if (self.filter.selectedSegmentIndex == 1) {
            self.tableView.backgroundView = [[RYTContentStateView alloc] initWithTitle:@"Nada por reanudar"
                message:@"Los videos que quedaron a medias aparecen aquí cuando está activado «Reanudar videos»."
                actionTitle:nil action:nil];
        } else {
            self.tableView.backgroundView = [[RYTContentStateView alloc] initWithTitle:@"Todavía no hay reproducciones"
                message:([RYTLibraryStore savesHistory] ? @"Los videos aparecerán aquí al comenzar a reproducirse." :
                         @"Puedes volver a guardar tus reproducciones desde Ajustes.")
                actionTitle:@"Buscar videos" action:^{ [weakSelf showDiscovery]; }];
        }
    }
    [self.tableView reloadData];
}

- (void)showDiscovery {
    UITabBarController *tabs = self.tabBarController;
    UINavigationController *search = tabs.viewControllers[RYTTabDiscover];
    [search popToRootViewControllerAnimated:NO];
    tabs.selectedIndex = RYTTabDiscover;
}

- (void)playFirst {
    if (!self.videos.count) return;
    [self.navigationController pushViewController:[RYTPlayerViewController playerForVideo:self.videos.firstObject]
                                         animated:YES];
}

- (void)setEditing:(BOOL)editing animated:(BOOL)animated {
    [super setEditing:editing animated:animated];
    self.editButtonItem.title = editing ? @"Listo" : @"Editar";
    self.navigationItem.leftBarButtonItem.enabled = !editing && self.videos.count > 0;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return self.videos.count; }

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat line = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline].lineHeight;
    return MAX(92, ceil(2 * line + [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote].lineHeight + 22));
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    RYTSavedVideoCell *cell = [table dequeueReusableCellWithIdentifier:@"SavedVideo" forIndexPath:indexPath];
    RYTVideo *video = self.videos[indexPath.row];
    NSString *annotation = nil;
    if (self.queue) annotation = indexPath.row == 0 ? @"Primero" :
        [NSString stringWithFormat:@"%ld en la cola", (long)indexPath.row + 1];
    [cell configureWithVideo:video position:[RYTLibraryStore positionForVideoID:video.videoId] annotation:annotation];
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [table deselectRowAtIndexPath:indexPath animated:YES];
    if (self.editing) return;
    [self.navigationController pushViewController:[RYTPlayerViewController playerForVideo:self.videos[indexPath.row]]
                                         animated:YES];
}

- (BOOL)tableView:(UITableView *)table canEditRowAtIndexPath:(NSIndexPath *)indexPath { return self.queue; }
- (BOOL)tableView:(UITableView *)table canMoveRowAtIndexPath:(NSIndexPath *)indexPath { return self.queue; }

- (void)tableView:(UITableView *)table moveRowAtIndexPath:(NSIndexPath *)source toIndexPath:(NSIndexPath *)destination {
    [RYTLibraryStore moveQueueItemAtIndex:source.row toIndex:destination.row];
    self.videos = [RYTLibraryStore queue];
    dispatch_async(dispatch_get_main_queue(), ^{ [self.tableView reloadData]; });
}

- (NSString *)tableView:(UITableView *)table titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)indexPath {
    return @"Quitar";
}

- (void)tableView:(UITableView *)table commitEditingStyle:(UITableViewCellEditingStyle)style
 forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete || indexPath.row >= self.videos.count) return;
    [RYTLibraryStore removeFromQueue:self.videos[indexPath.row].videoId];
    if (![RYTLibraryStore queue].count) [self setEditing:NO animated:NO];
    [self reloadVideos];
}

- (void)confirmClearHistory {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Borrar historial"
        message:@"Se quitarán los videos del historial. La cola y las posiciones guardadas se conservan."
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Borrar" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [RYTLibraryStore clearHistory];
        [weakSelf reloadVideos];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
