#import "RYTSearchHistoryViewController.h"
#import "RYTDiscoveryViewController.h"
#import "RYTLibraryStore.h"
#import "RYTTheme.h"

@implementation RYTSearchHistoryViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Búsquedas recientes";
    self.tableView.backgroundColor = RYTBackground();
    self.tableView.separatorColor = RYTDivider();
    self.tableView.rowHeight = 54;
    self.tableView.tableFooterView = [UIView new];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Borrar"
        style:UIBarButtonItemStylePlain target:self action:@selector(confirmClear)];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.navigationItem.rightBarButtonItem.enabled = [RYTLibraryStore searchHistory].count > 0;
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [RYTLibraryStore searchHistory].count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *reuse = @"recent-search";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuse];
    RYTStyleCell(cell);
    cell.textLabel.text = [RYTLibraryStore searchHistory][indexPath.row];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSArray *queries = [RYTLibraryStore searchHistory];
    if (indexPath.row >= queries.count) return;
    NSString *query = queries[indexPath.row];
    UITabBarController *tabs = self.tabBarController;
    UINavigationController *homeNav = tabs.viewControllers.firstObject;
    [homeNav popToRootViewControllerAnimated:NO];
    RYTDiscoveryViewController *home = (RYTDiscoveryViewController *)homeNav.viewControllers.firstObject;
    tabs.selectedIndex = 0;
    [home search:query];
}

- (void)confirmClear {
    if (![RYTLibraryStore searchHistory].count) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Borrar búsquedas"
        message:@"Se eliminarán las búsquedas recientes de este iPad."
        preferredStyle:UIAlertControllerStyleActionSheet];
    [alert addAction:[UIAlertAction actionWithTitle:@"Borrar historial" style:UIAlertActionStyleDestructive
        handler:^(UIAlertAction *action) { [RYTLibraryStore clearSearchHistory]; self.navigationItem.rightBarButtonItem.enabled = NO; [self.tableView reloadData]; }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
    if (alert.popoverPresentationController) {
        alert.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItem;
    }
    [self presentViewController:alert animated:YES completion:nil];
}

- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section {
    if ([RYTLibraryStore searchHistory].count) return [UIView new];
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(20, 0, tableView.bounds.size.width - 40, 70)];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    label.text = @"Tus búsquedas recientes aparecerán aquí.";
    label.textColor = RYTMuted();
    label.font = [UIFont systemFontOfSize:14];
    label.textAlignment = NSTextAlignmentCenter;
    return label;
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    return [RYTLibraryStore searchHistory].count ? 1 : 80;
}

@end
