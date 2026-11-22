#import "RYTYouTubeAccountViewController.h"
#import "RYTYouTubeAuth.h"
#import "RYTTheme.h"
#import <math.h>

@interface RYTYouTubeAccountViewController ()
@property (copy) NSString *userCode;
@property (copy) NSString *verificationURL;
@property (copy) NSString *statusMessage;
@property (assign) BOOL signInPending;
@property (assign) BOOL working;
- (void)beginSignIn;
@end

@implementation RYTYouTubeAccountViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Cuenta de YouTube";
    self.tableView.backgroundColor = RYTBackground();
    self.tableView.separatorColor = RYTDivider();
    self.statusMessage = @"Sesión guardada en este iPad.";
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.autoStartSignIn) {
        self.autoStartSignIn = NO;
        [self beginSignIn];
    }
}

- (void)dealloc {
    if (self.signInPending) [[RYTYouTubeAuth sharedAuth] cancelSignIn];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 2;
    return self.signInPending ? 2 : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"SESIÓN" : (self.signInPending ? @"AUTORIZAR EN GOOGLE" : @"PRIVACIDAD");
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(16, 0, tableView.bounds.size.width - 32, 30)];
    label.font = [UIFont boldSystemFontOfSize:12];
    label.textColor = RYTMuted();
    label.text = [self tableView:tableView titleForHeaderInSection:section];
    return label;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section { return 36; }
- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section { return 12; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *reuse = @"youtube-account";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
    cell.backgroundColor = RYTSurface();
    cell.textLabel.textColor = [UIColor whiteColor];
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.textLabel.textAlignment = NSTextAlignmentNatural;
    cell.detailTextLabel.textColor = RYTMuted();
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.numberOfLines = 0;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.accessoryView = nil;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;

    if (indexPath.section == 0 && indexPath.row == 0) {
        BOOL signedIn = [[RYTYouTubeAuth sharedAuth] isSignedIn];
        cell.textLabel.text = signedIn ? @"Conectado a YouTube" : @"Sin sesión";
        cell.detailTextLabel.text = signedIn ? @"RetroYT puede consultar tus suscripciones y Me gusta." : @"Conecta tu cuenta para ver tus suscripciones y marcar Me gusta.";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (indexPath.section == 0) {
        cell.textLabel.text = self.signInPending ? @"Cancelar inicio de sesión" :
            ([[RYTYouTubeAuth sharedAuth] isSignedIn] ? @"Desconectar cuenta" : @"Conectar con YouTube");
        cell.detailTextLabel.text = self.working ? @"Conectando de forma segura…" : @"La contraseña se escribe únicamente en la página de Google.";
        cell.textLabel.textColor = (self.signInPending || [[RYTYouTubeAuth sharedAuth] isSignedIn]) ? [UIColor colorWithRed:1 green:0.34 blue:0.32 alpha:1] : [UIColor whiteColor];
        cell.accessoryType = self.working ? UITableViewCellAccessoryNone : UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle = self.working ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleDefault;
    } else if (self.signInPending && indexPath.row == 0) {
        cell.textLabel.text = self.userCode ?: @"Esperando código…";
        cell.textLabel.font = [UIFont boldSystemFontOfSize:25];
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
        cell.detailTextLabel.text = @"Abre este enlace en Safari o en otro dispositivo e introduce el código. Luego vuelve a RetroYT.";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (self.signInPending) {
        cell.textLabel.text = @"Abrir página de Google";
        cell.detailTextLabel.text = self.statusMessage ?: self.verificationURL;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else {
        cell.textLabel.text = @"Autorización de Google";
        cell.detailTextLabel.text = @"Usa un cliente OAuth propio con YouTube Data API habilitada.";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    return cell;
}

- (void)showMessage:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Cuenta de YouTube"
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)beginSignIn {
    UIAlertController *consentInfo = [UIAlertController alertControllerWithTitle:@"Conectar con YouTube"
        message:@"Introduce el ID y el secreto del cliente OAuth de tipo TV o dispositivos de entrada limitada. La contraseña de Google se introduce únicamente en la página de Google."
        preferredStyle:UIAlertControllerStyleAlert];
    [consentInfo addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"ID de cliente";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [consentInfo addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Secreto del cliente";
        field.secureTextEntry = YES;
    }];
    __weak UIAlertController *weakConsent = consentInfo;
    [consentInfo addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [consentInfo addAction:[UIAlertAction actionWithTitle:@"Continuar" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        RYTYouTubeAccountViewController *strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.working = YES;
        strongSelf.signInPending = YES;
        strongSelf.statusMessage = @"Solicitando código a Google…";
        [strongSelf.tableView reloadData];
        UIAlertController *form = weakConsent;
        NSCharacterSet *whitespace = [NSCharacterSet whitespaceAndNewlineCharacterSet];
        NSString *clientID = [form.textFields.firstObject.text stringByTrimmingCharactersInSet:whitespace];
        NSString *secret = [form.textFields.lastObject.text stringByTrimmingCharactersInSet:whitespace];
        [[RYTYouTubeAuth sharedAuth] beginSignInWithClientID:clientID secret:secret code:^(NSString *userCode, NSString *verificationURL, NSTimeInterval expiresIn, NSError *error) {
            RYTYouTubeAccountViewController *controller = weakSelf;
            if (!controller) return;
            if (error) { controller.working = NO; controller.signInPending = NO; [controller.tableView reloadData]; [controller showMessage:error.localizedDescription]; return; }
            controller.working = NO;
            controller.signInPending = YES;
            controller.userCode = userCode;
            controller.verificationURL = verificationURL;
            controller.statusMessage = [NSString stringWithFormat:@"El código vence en %d minutos. Esperando aprobación…", (int)ceil(expiresIn / 60.0)];
            [controller.tableView reloadData];
        } completion:^(NSError *error) {
            RYTYouTubeAccountViewController *controller = weakSelf;
            if (!controller) return;
            controller.working = NO;
            controller.signInPending = NO;
            controller.userCode = nil;
            controller.verificationURL = nil;
            [controller.tableView reloadData];
            if (error) { [controller showMessage:error.localizedDescription]; return; }
            controller.statusMessage = @"Sesión protegida en el llavero.";
            [controller.tableView reloadData];
            [[NSNotificationCenter defaultCenter] postNotificationName:RYTYouTubeAccountDidChangeNotification object:nil];
            [controller showMessage:@"Cuenta conectada. Ya puedes ver tus suscripciones y marcar videos con Me gusta."];
        }];
    }]];
    [self presentViewController:consentInfo animated:YES completion:nil];
}

- (void)signOut {
    UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"Desconectar YouTube"
        message:@"Se borrará la sesión guardada en este iPad y se pedirá a Google que revoque el acceso de RetroYT. Tu historial local de RetroYT no se modifica."
        preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [confirm addAction:[UIAlertAction actionWithTitle:@"Desconectar" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        RYTYouTubeAccountViewController *strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.working = YES;
        [strongSelf.tableView reloadData];
        [[RYTYouTubeAuth sharedAuth] signOut:^(NSError *error) {
            RYTYouTubeAccountViewController *controller = weakSelf;
            if (!controller) return;
            controller.working = NO;
            controller.signInPending = NO;
            [controller.tableView reloadData];
            [[NSNotificationCenter defaultCenter] postNotificationName:RYTYouTubeAccountDidChangeNotification object:nil];
            if (error) [controller showMessage:error.localizedDescription];
        }];
    }]];
    [self presentViewController:confirm animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0 && indexPath.row == 1) {
        if (self.working) return;
        if (self.signInPending) {
            [[RYTYouTubeAuth sharedAuth] cancelSignIn];
            self.signInPending = NO;
            self.userCode = nil;
            self.verificationURL = nil;
            self.statusMessage = @"Inicio de sesión cancelado.";
            [self.tableView reloadData];
        } else if ([[RYTYouTubeAuth sharedAuth] isSignedIn]) [self signOut];
        else [self beginSignIn];
        return;
    }
    if (self.signInPending && indexPath.section == 1 && indexPath.row == 1) {
        NSURL *url = [NSURL URLWithString:self.verificationURL];
        if (url) [[UIApplication sharedApplication] openURL:url];
    }
}

@end
