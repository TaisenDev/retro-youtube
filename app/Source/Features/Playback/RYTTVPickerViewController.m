#import "RYTTVPickerViewController.h"
#import "RYTTheme.h"
#import <arpa/inet.h>

@interface RYTTVPickerViewController () <NSNetServiceBrowserDelegate, NSNetServiceDelegate>
@property (strong) NSNetServiceBrowser *browser;
@property (strong) NSMutableArray<NSNetService *> *services;
@property (strong) NSMutableArray<NSDictionary *> *devices;
@property (strong) UILabel *status;
@end

@implementation RYTTVPickerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Dispositivos de la red";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(close)];
    self.tableView.backgroundColor = RYTBackground();
    self.tableView.separatorColor = RYTDivider();
    self.tableView.rowHeight = 60;
    self.tableView.tableFooterView = [UIView new];
    self.status = [UILabel new];
    self.status.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    self.status.numberOfLines = 0;
    self.status.textAlignment = NSTextAlignmentCenter;
    self.status.textColor = RYTMuted();
    self.status.text = @"Buscando RetroYT TV…\nAbre la app en un televisor conectado a esta misma red.";
    self.tableView.backgroundView = self.status;
    self.services = [NSMutableArray array];
    self.devices = [NSMutableArray array];
    self.browser = [NSNetServiceBrowser new];
    self.browser.delegate = self;
    [self.browser searchForServicesOfType:@"_retroyt._tcp." inDomain:@"local."];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [self.browser stop];
    self.browser.delegate = nil;
    for (NSNetService *service in self.services) {
        [service stop];
        service.delegate = nil;
    }
}

- (void)netServiceBrowser:(NSNetServiceBrowser *)browser didFindService:(NSNetService *)service
             moreComing:(BOOL)moreComing {
    if ([self.services containsObject:service]) return;
    [self.services addObject:service];
    service.delegate = self;
    [service resolveWithTimeout:6];
}

- (void)netServiceBrowser:(NSNetServiceBrowser *)browser didNotSearch:(NSDictionary *)errorDict {
    self.status.text = @"No se pudo buscar en la red local. Comprueba la conexión Wi-Fi.";
}

- (void)netServiceBrowser:(NSNetServiceBrowser *)browser didRemoveService:(NSNetService *)service
             moreComing:(BOOL)moreComing {
    NSUInteger index = [self.services indexOfObject:service];
    if (index != NSNotFound) {
        NSNetService *removed = self.services[index];
        [removed stop];
        removed.delegate = nil;
        [self.services removeObjectAtIndex:index];
    }
    NSIndexSet *matches = [self.devices indexesOfObjectsPassingTest:^BOOL(NSDictionary *device, NSUInteger index, BOOL *stop) {
        return [device[@"name"] isEqualToString:service.name];
    }];
    [self.devices removeObjectsAtIndexes:matches];
    [self reloadDevices];
}

- (void)netServiceDidResolveAddress:(NSNetService *)service {
    if (service.port != 47737) return;
    NSData *txt = service.TXTRecordData;
    NSData *record = txt.length ? [NSNetService dictionaryFromTXTRecordData:txt][@"fingerprint"] : nil;
    NSString *fingerprint = record ? [[NSString alloc] initWithData:record encoding:NSASCIIStringEncoding] : nil;
    if (fingerprint.length != 32) return;
    for (NSData *address in service.addresses) {
        if (address.length < sizeof(struct sockaddr_in)) continue;
        const struct sockaddr_in *socket = address.bytes;
        if (socket->sin_family != AF_INET) continue;
        char ip[INET_ADDRSTRLEN];
        if (!inet_ntop(AF_INET, &socket->sin_addr, ip, sizeof(ip))) continue;
        [self.devices addObject:@{@"name": service.name, @"address": [NSString stringWithUTF8String:ip],
                                  @"fingerprint": fingerprint}];
        [self reloadDevices];
        break;
    }
}

- (void)reloadDevices {
    self.status.hidden = self.devices.count > 0;
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return self.devices.count; }

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:@"TV"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"TV"];
    RYTStyleCell(cell);
    cell.textLabel.text = self.devices[indexPath.row][@"name"];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *device = self.devices[indexPath.row];
    void (^select)(NSString *, NSString *, NSString *) = self.onSelectTV;
    [self dismissViewControllerAnimated:YES completion:^{
        if (select) select(device[@"name"], device[@"address"], device[@"fingerprint"]);
    }];
}
@end
