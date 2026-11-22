#import "RYTCommentsViewController.h"
#import "RYTDescriptionViewController.h"
#import "RYTTheme.h"
#import "RYTYouTubeData.h"

@interface RYTCommentsViewController ()
@property (copy) NSString *videoID;
@property (copy) NSString *page;
@property (copy) NSString *message;
@property (strong) NSMutableArray *comments;
@property (assign) BOOL loading;
@end

@implementation RYTCommentsViewController

- (instancetype)initWithVideoID:(NSString *)videoID {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) _videoID = [videoID copy];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Comentarios";
    self.tableView.backgroundColor = RYTBackground();
    self.tableView.separatorColor = RYTDivider();
    self.tableView.tableFooterView = [UIView new];
    self.tableView.estimatedRowHeight = 92;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.comments = [NSMutableArray array];
    [self loadPage];
}

- (void)loadPage {
    if (self.loading) return;
    self.loading = YES;
    self.message = @"Cargando comentarios…";
    [self.tableView reloadData];
    __weak typeof(self) weakSelf = self;
    [RYTYouTubeData commentsForVideo:self.videoID page:self.page
        completion:^(NSArray *items, NSString *page, NSError *error) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            self.loading = NO;
            if (error) {
                self.message = error.localizedDescription;
            } else {
                [self.comments addObjectsFromArray:items];
                self.page = page;
                self.message = self.comments.count ? nil : @"No hay comentarios.";
            }
            [self.tableView reloadData];
        }];
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return self.comments.count + (self.page.length || self.message.length ? 1 : 0);
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:@"comment"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"comment"];
    RYTStyleCell(cell);
    cell.detailTextLabel.numberOfLines = 5;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    if (indexPath.row < self.comments.count) {
        NSDictionary *comment = self.comments[indexPath.row];
        cell.textLabel.text = comment[@"authorDisplayName"];
        cell.detailTextLabel.text = comment[@"textDisplay"];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else {
        cell.textLabel.text = self.loading ? self.message : (self.message ? @"Comentarios" : @"Cargar más");
        cell.detailTextLabel.text = self.loading ? nil : self.message;
        cell.selectionStyle = self.loading ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleDefault;
    }
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [table deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row == self.comments.count) { [self loadPage]; return; }
    NSDictionary *comment = self.comments[indexPath.row];
    NSString *likes = [NSString stringWithFormat:@"%@ Me gusta", comment[@"likeCount"] ?: @0];
    RYTDescriptionViewController *detail = [[RYTDescriptionViewController alloc]
        initWithVideoTitle:comment[@"authorDisplayName"] metadata:likes description:comment[@"textDisplay"]];
    detail.title = @"Comentario";
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:detail];
    nav.navigationBar.barStyle = UIBarStyleBlack;
    nav.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:nav animated:YES completion:nil];
}
@end
