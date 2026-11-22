#import "RYTSettingsViewController.h"
#import "RYTSearchHistoryViewController.h"
#import "RYTYouTubeAccountViewController.h"
#import "RYTYouTubeAuth.h"
#import "RYTLibraryStore.h"
#import "RYTTheme.h"

typedef NS_ENUM(NSUInteger, RYTSettingsSection) {
    RYTSettingsAccount, RYTSettingsPlayback, RYTSettingsPrivacy, RYTSettingsAbout
};

@implementation RYTSettingsViewController

- (instancetype)init { return [super initWithStyle:UITableViewStyleGrouped]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Ajustes";
    RYTStyleTable(self.tableView);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table { return 4; }

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return [@[@1, @3, @4, @1][section] integerValue];
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    NSString *title = @[@"Cuenta", @"Reproducción", @"Privacidad local", @"Acerca de"][section];
    return RYTSectionLabel(title, table.bounds.size.width);
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section { return 40; }
- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section { return 8; }

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return MAX(62, [UIFont preferredFontForTextStyle:UIFontTextStyleBody].lineHeight +
                   [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote].lineHeight + 22);
}

- (NSArray *)qualityValues { return @[@"auto", @"360", @"480", @"720", @"1080"]; }
- (NSArray *)qualityTitles { return @[@"Automática", @"360p", @"480p", @"720p", @"1080p"]; }

- (UISwitch *)toggle:(BOOL)on action:(SEL)action {
    UISwitch *toggle = [UISwitch new];
    toggle.on = on;
    toggle.onTintColor = RYTAccent();
    [toggle addTarget:self action:action forControlEvents:UIControlEventValueChanged];
    return toggle;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:@"Preference"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"Preference"];
    RYTStyleCell(cell);
    cell.textLabel.text = nil;
    cell.detailTextLabel.text = nil;
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;

    switch (indexPath.section) {
        case RYTSettingsAccount:
            cell.textLabel.text = @"Cuenta de YouTube";
            cell.detailTextLabel.text = [[RYTYouTubeAuth sharedAuth] isSignedIn] ?
                @"Conectada" : @"Opcional · para sugerencias";
            break;
        case RYTSettingsPlayback:
            if (indexPath.row == 0) {
                cell.textLabel.text = @"Calidad predeterminada";
                NSUInteger selection = [[self qualityValues] indexOfObject:[RYTLibraryStore defaultQuality]];
                cell.detailTextLabel.text = [self qualityTitles][selection == NSNotFound ? 0 : selection];
            } else if (indexPath.row == 1) {
                cell.textLabel.text = @"Reanudar videos";
                cell.detailTextLabel.text = @"Retoma desde la última posición guardada";
                cell.accessoryView = [self toggle:[RYTLibraryStore resumesPlayback] action:@selector(resumeChanged:)];
            } else {
                cell.textLabel.text = @"Reproducción en segundo plano";
                cell.detailTextLabel.text = @"Sigue escuchando al salir o bloquear el iPad";
                cell.accessoryView = [self toggle:[RYTLibraryStore continuesInBackground] action:@selector(backgroundChanged:)];
            }
            break;
        case RYTSettingsPrivacy:
            if (indexPath.row == 0) {
                cell.textLabel.text = @"Guardar historial";
                cell.detailTextLabel.text = @"Registra reproducciones en este iPad";
                cell.accessoryView = [self toggle:[RYTLibraryStore savesHistory] action:@selector(historyChanged:)];
            } else if (indexPath.row == 1) {
                cell.textLabel.text = @"Búsquedas recientes";
                cell.detailTextLabel.text = @"Ver o borrar consultas guardadas";
            } else {
                cell.textLabel.text = indexPath.row == 2 ? @"Borrar historial de videos" : @"Borrar posiciones guardadas";
                cell.textLabel.textColor = RYTDanger();
                cell.accessoryType = UITableViewCellAccessoryNone;
            }
            break;
        case RYTSettingsAbout:
            cell.textLabel.text = @"RetroYT";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · TaisenDev",
                [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @""];
            break;
    }

    if (cell.accessoryView) {
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessoryView.accessibilityLabel = cell.textLabel.text;
    }
    return cell;
}

- (void)resumeChanged:(UISwitch *)sender { [RYTLibraryStore setResumesPlayback:sender.on]; }
- (void)backgroundChanged:(UISwitch *)sender { [RYTLibraryStore setContinuesInBackground:sender.on]; }
- (void)historyChanged:(UISwitch *)sender { [RYTLibraryStore setSavesHistory:sender.on]; }

- (void)showOptions:(NSArray *)titles selection:(NSUInteger)selection title:(NSString *)title message:(NSString *)message
              atRow:(NSIndexPath *)indexPath action:(void (^)(NSUInteger index))perform {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:title message:message
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [titles enumerateObjectsUsingBlock:^(NSString *option, NSUInteger index, BOOL *stop) {
        NSString *label = index == selection ? [option stringByAppendingString:@" (actual)"] : option;
        [sheet addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            perform(index);
            [weakSelf.tableView reloadData];
        }]];
    }];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
    sheet.popoverPresentationController.sourceView = cell ?: self.view;
    sheet.popoverPresentationController.sourceRect = cell ? cell.bounds : self.view.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)confirm:(NSString *)title message:(NSString *)message action:(void (^)(void))perform {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Borrar" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        perform();
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)selectPrivacyRow:(NSIndexPath *)indexPath {
    if (indexPath.row == 1) {
        [self.navigationController pushViewController:[RYTSearchHistoryViewController new] animated:YES];
    } else if (indexPath.row == 2) {
        [self confirm:@"Borrar historial de videos" message:@"Quita las reproducciones de Historial."
               action:^{ [RYTLibraryStore clearHistory]; }];
    } else if (indexPath.row == 3) {
        [self confirm:@"Borrar posiciones guardadas" message:@"Los videos que abras volverán a comenzar desde el inicio."
               action:^{ [RYTLibraryStore clearAllPositions]; }];
    }
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [table deselectRowAtIndexPath:indexPath animated:YES];
    switch (indexPath.section) {
        case RYTSettingsAccount:
            [self.navigationController pushViewController:[RYTYouTubeAccountViewController new] animated:YES];
            break;
        case RYTSettingsPrivacy: [self selectPrivacyRow:indexPath]; break;
        case RYTSettingsPlayback:
            if (indexPath.row == 0) {
                NSArray *values = [self qualityValues];
                [self showOptions:[self qualityTitles] selection:[values indexOfObject:[RYTLibraryStore defaultQuality]]
                            title:@"Calidad predeterminada" message:@"Puedes cambiarla durante cada reproducción."
                            atRow:indexPath action:^(NSUInteger index) { [RYTLibraryStore setDefaultQuality:values[index]]; }];
            }
            break;
        case RYTSettingsAbout: {
            NSURL *url = [NSURL URLWithString:@"https://github.com/TaisenDev"];
            if ([[UIApplication sharedApplication] canOpenURL:url]) [[UIApplication sharedApplication] openURL:url];
            break;
        }
    }
}

@end
