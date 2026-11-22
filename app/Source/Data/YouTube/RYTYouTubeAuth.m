#import "RYTYouTubeAuth.h"
#import <Security/Security.h>

NSString * const RYTYouTubeAccountDidChangeNotification = @"RYTYouTubeAccountDidChangeNotification";

static NSString *const RYTAuthService = @"com.taisen.retroyt.youtube.oauth2";
static NSString *const RYTAuthAccount = @"refresh-token";
static NSString *const RYTDeviceCodeURL = @"https://oauth2.googleapis.com/device/code";
static NSString *const RYTTokenURL = @"https://oauth2.googleapis.com/token";
static NSString *const RYTRevokeURL = @"https://oauth2.googleapis.com/revoke";
static NSString *const RYTDeviceScope = @"https://www.googleapis.com/auth/youtube";

static NSError *RYTAuthError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"RYTYouTubeAuth" code:code
                            userInfo:@{NSLocalizedDescriptionKey : message ?: @"No se pudo autenticar con YouTube."}];
}

static NSString *RYTFormValue(NSString *value) {
    NSString *allowed = @"-._~";
    NSMutableCharacterSet *set = [[NSCharacterSet alphanumericCharacterSet] mutableCopy];
    [set addCharactersInString:allowed];
    return [value ?: @"" stringByAddingPercentEncodingWithAllowedCharacters:set] ?: @"";
}

static NSData *RYTFormData(NSDictionary *values) {
    NSMutableArray *parts = [NSMutableArray new];
    for (NSString *key in values) {
        [parts addObject:[NSString stringWithFormat:@"%@=%@", RYTFormValue(key), RYTFormValue([values[key] description])]];
    }
    return [[parts componentsJoinedByString:@"&"] dataUsingEncoding:NSUTF8StringEncoding];
}

@interface RYTYouTubeAuth () <NSURLSessionTaskDelegate>
@property (strong) NSURLSession *session;
@property (copy) NSString *accessToken;
@property (strong) NSDate *accessTokenExpiry;
@property (assign) NSUInteger attempt;
@property (copy) NSString *pendingDeviceCode;
@property (copy) NSString *refreshToken;
@property (copy) NSString *clientID;
@property (copy) NSString *clientSecret;
@property (strong) NSMutableArray *refreshWaiters;
@property (assign) NSUInteger sessionGeneration;
@end

@implementation RYTYouTubeAuth

+ (instancetype)sharedAuth {
    static RYTYouTubeAuth *auth;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        auth = [RYTYouTubeAuth new];
        NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        configuration.HTTPCookieStorage = nil;
        configuration.URLCache = nil;
        configuration.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        configuration.timeoutIntervalForRequest = 20;
        configuration.HTTPShouldSetCookies = NO;
        configuration.URLCredentialStorage = nil;
        auth.session = [NSURLSession sessionWithConfiguration:configuration delegate:auth
                                               delegateQueue:[NSOperationQueue mainQueue]];
        [auth loadKeychainSession];
    });
    return auth;
}

- (BOOL)isSignedIn {
    return self.refreshToken.length > 0 && self.clientID.length > 0 && self.clientSecret.length > 0;
}

- (NSDictionary *)keychainQuery {
    return @{(__bridge id)kSecClass : (__bridge id)kSecClassGenericPassword,
             (__bridge id)kSecAttrService : RYTAuthService,
             (__bridge id)kSecAttrAccount : RYTAuthAccount};
}

- (void)loadKeychainSession {
    NSMutableDictionary *query = [[self keychainQuery] mutableCopy];
    query[(__bridge id)kSecReturnData] = @YES;
    query[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    if (status != errSecSuccess || !result) return;
    NSData *data = CFBridgingRelease(result);
    NSDictionary *saved = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![saved isKindOfClass:[NSDictionary class]]) return;
    self.refreshToken = [saved[@"refresh_token"] isKindOfClass:[NSString class]] ? saved[@"refresh_token"] : nil;
    self.clientID = [saved[@"client_id"] isKindOfClass:[NSString class]] ? saved[@"client_id"] : nil;
    self.clientSecret = [saved[@"client_secret"] isKindOfClass:[NSString class]] ? saved[@"client_secret"] : nil;
}

- (BOOL)saveKeychainSession:(NSError **)error {
    NSDictionary *saved = @{@"refresh_token" : self.refreshToken ?: @"",
                            @"client_id" : self.clientID ?: @"",
                            @"client_secret" : self.clientSecret ?: @""};
    NSData *data = [NSJSONSerialization dataWithJSONObject:saved options:0 error:error];
    if (!data) return NO;
    NSMutableDictionary *query = [[self keychainQuery] mutableCopy];
    OSStatus status = SecItemUpdate((__bridge CFDictionaryRef)query,
                                    (__bridge CFDictionaryRef)@{(__bridge id)kSecValueData : data});
    if (status == errSecItemNotFound) {
        query[(__bridge id)kSecValueData] = data;
        query[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly;
        status = SecItemAdd((__bridge CFDictionaryRef)query, NULL);
    }
    if (status != errSecSuccess) {
        if (error) *error = RYTAuthError(status, @"iOS no pudo guardar la sesión protegida en el llavero.");
        return NO;
    }
    return YES;
}

- (NSError *)deleteKeychainSession {
    self.sessionGeneration++;
    OSStatus status = SecItemDelete((__bridge CFDictionaryRef)[self keychainQuery]);
    self.refreshToken = nil;
    self.clientID = nil;
    self.clientSecret = nil;
    self.accessToken = nil;
    self.accessTokenExpiry = nil;
    if (status != errSecSuccess && status != errSecItemNotFound) {
        return RYTAuthError(status, @"iOS no pudo confirmar el borrado de la sesión local del llavero. Google igualmente recibió la solicitud de revocación.");
    }
    return nil;
}

- (NSMutableURLRequest *)postRequest:(NSString *)url form:(NSDictionary *)form {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:20];
    request.HTTPMethod = @"POST";
    request.HTTPBody = RYTFormData(form);
    [request setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [request setValue:@"RetroYT iOS" forHTTPHeaderField:@"User-Agent"];
    return request;
}

- (void)beginSignInWithClientID:(NSString *)clientID secret:(NSString *)clientSecret code:(void (^)(NSString *, NSString *, NSTimeInterval, NSError *))onCode
                 completion:(void (^)(NSError *))completion {
    [self cancelSignIn];
    NSUInteger attempt = self.attempt;
    __weak typeof(self) weakSelf = self;
    {
        RYTYouTubeAuth *strongSelf = weakSelf;
        if (!strongSelf || attempt != strongSelf.attempt) return;
        if (![clientID hasSuffix:@".apps.googleusercontent.com"] || !clientSecret.length) {
            completion(RYTAuthError(1, @"Ingresa el ID y el secreto de tu cliente OAuth de Google."));
            return;
        }
        NSMutableURLRequest *request = [strongSelf postRequest:RYTDeviceCodeURL form:@{
            @"client_id" : clientID, @"scope" : RYTDeviceScope
        }];
        [[strongSelf.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *requestError) {
            if (attempt != strongSelf.attempt) return;
            NSInteger status = [(NSHTTPURLResponse *)response statusCode];
            NSDictionary *json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
            NSString *deviceCode = [json[@"device_code"] isKindOfClass:[NSString class]] ? json[@"device_code"] : nil;
            NSString *userCode = [json[@"user_code"] isKindOfClass:[NSString class]] ? json[@"user_code"] : nil;
            id verification = json[@"verification_url"] ?: json[@"verification_uri"];
            NSString *verifyURL = [verification isKindOfClass:[NSString class]] ? verification : nil;
            NSTimeInterval expires = [json[@"expires_in"] respondsToSelector:@selector(doubleValue)] ? [json[@"expires_in"] doubleValue] : 0;
            NSTimeInterval interval = [json[@"interval"] respondsToSelector:@selector(doubleValue)] ? [json[@"interval"] doubleValue] : 5;
            NSURL *validatedURL = verifyURL ? [NSURL URLWithString:verifyURL] : nil;
            NSString *verificationHost = validatedURL.host.lowercaseString;
            BOOL trustedVerificationHost = [verificationHost isEqualToString:@"google.com"] ||
                [verificationHost hasSuffix:@".google.com"] || [verificationHost isEqualToString:@"youtube.com"] ||
                [verificationHost hasSuffix:@".youtube.com"];
            if (requestError || status < 200 || status >= 300 || !deviceCode.length || !userCode.length ||
                ![validatedURL.scheme.lowercaseString isEqualToString:@"https"] || !trustedVerificationHost || expires <= 0) {
                NSError *failure = requestError ?: RYTAuthError(status, [json[@"error_description"] isKindOfClass:[NSString class]] ? json[@"error_description"] : @"Google no pudo iniciar el proceso de autenticación.");
                dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(failure); });
                return;
            }
            strongSelf.pendingDeviceCode = deviceCode;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (attempt == strongSelf.attempt && onCode) onCode(userCode, validatedURL.absoluteString, expires, nil);
            });
            [strongSelf pollDeviceCode:deviceCode clientID:clientID clientSecret:clientSecret
                              interval:MAX(5, interval) deadline:[NSDate dateWithTimeIntervalSinceNow:expires]
                               attempt:attempt completion:completion];
        }] resume];
    }
}

- (void)pollDeviceCode:(NSString *)deviceCode clientID:(NSString *)clientID clientSecret:(NSString *)clientSecret
              interval:(NSTimeInterval)interval deadline:(NSDate *)deadline attempt:(NSUInteger)attempt
            completion:(void (^)(NSError *))completion {
    if (attempt != self.attempt || !self.pendingDeviceCode.length) return;
    if ([deadline timeIntervalSinceNow] <= 0) {
        self.pendingDeviceCode = nil;
        dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(RYTAuthError(5, @"El código venció. Inicia sesión otra vez para generar uno nuevo.")); });
        return;
    }
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(interval * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        RYTYouTubeAuth *strongSelf = weakSelf;
        if (!strongSelf || attempt != strongSelf.attempt || !strongSelf.pendingDeviceCode.length) return;
        if (deadline.timeIntervalSinceNow <= 0) {
            [strongSelf pollDeviceCode:deviceCode clientID:clientID clientSecret:clientSecret
                              interval:interval deadline:deadline attempt:attempt completion:completion];
            return;
        }
        NSMutableURLRequest *request = [strongSelf postRequest:RYTTokenURL form:@{
            @"client_id" : clientID, @"client_secret" : clientSecret,
            @"device_code" : deviceCode, @"grant_type" : @"urn:ietf:params:oauth:grant-type:device_code"
        }];
        [[strongSelf.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *requestError) {
            if (attempt != strongSelf.attempt || !strongSelf.pendingDeviceCode.length) return;
            NSDictionary *json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
            NSInteger status = [(NSHTTPURLResponse *)response statusCode];
            NSString *oauthError = [json[@"error"] isKindOfClass:[NSString class]] ? json[@"error"] : nil;
            if (!requestError && (status == 428 || [oauthError isEqualToString:@"authorization_pending"])) {
                [strongSelf pollDeviceCode:deviceCode clientID:clientID clientSecret:clientSecret interval:interval deadline:deadline attempt:attempt completion:completion];
                return;
            }
            if (!requestError && [oauthError isEqualToString:@"slow_down"]) {
                [strongSelf pollDeviceCode:deviceCode clientID:clientID clientSecret:clientSecret interval:interval + 5 deadline:deadline attempt:attempt completion:completion];
                return;
            }
            NSString *access = [json[@"access_token"] isKindOfClass:[NSString class]] ? json[@"access_token"] : nil;
            NSString *refresh = [json[@"refresh_token"] isKindOfClass:[NSString class]] ? json[@"refresh_token"] : nil;
            if (requestError || status < 200 || status >= 300 || !access.length || !refresh.length) {
                strongSelf.pendingDeviceCode = nil;
                NSString *message = [oauthError isEqualToString:@"access_denied"] ? @"Se rechazó el acceso a YouTube." :
                                    [oauthError isEqualToString:@"expired_token"] ? @"El código venció. Inicia sesión otra vez." :
                                    @"Google no pudo completar la autenticación.";
                NSError *failure = requestError ?: RYTAuthError(status, message);
                dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(failure); });
                return;
            }
            strongSelf.pendingDeviceCode = nil;
            strongSelf.refreshToken = refresh;
            strongSelf.clientID = clientID;
            strongSelf.clientSecret = clientSecret;
            strongSelf.accessToken = access;
            NSTimeInterval lifetime = [json[@"expires_in"] respondsToSelector:@selector(doubleValue)] ? [json[@"expires_in"] doubleValue] : 3600;
            strongSelf.accessTokenExpiry = [NSDate dateWithTimeIntervalSinceNow:lifetime];
            NSError *saveError = nil;
            if (![strongSelf saveKeychainSession:&saveError]) {
                strongSelf.refreshToken = nil;
                strongSelf.clientID = nil;
                strongSelf.clientSecret = nil;
                strongSelf.accessToken = nil;
                strongSelf.accessTokenExpiry = nil;
                [strongSelf loadKeychainSession];
                dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(saveError); });
                return;
            }
            dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(nil); });
        }] resume];
    });
}

- (void)cancelSignIn {
    self.attempt += 1;
    self.pendingDeviceCode = nil;
}

- (void)accessToken:(void (^)(NSString *, NSError *))completion {
    if (self.accessToken.length && [self.accessTokenExpiry timeIntervalSinceNow] > 60) {
        if (completion) completion(self.accessToken, nil);
        return;
    }
    if (![self isSignedIn]) {
        if (completion) completion(nil, RYTAuthError(6, @"No hay una cuenta de YouTube conectada."));
        return;
    }
    if (!completion) return;
    if (self.refreshWaiters) { [self.refreshWaiters addObject:[completion copy]]; return; }
    self.refreshWaiters = [NSMutableArray arrayWithObject:[completion copy]];
    NSUInteger generation = self.sessionGeneration;
    NSMutableURLRequest *request = [self postRequest:RYTTokenURL form:@{
        @"client_id" : self.clientID, @"client_secret" : self.clientSecret,
        @"refresh_token" : self.refreshToken, @"grant_type" : @"refresh_token"
    }];
    [[self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (generation != self.sessionGeneration) {
            [self finishRefresh:nil error:RYTAuthError(7, @"La sesión cambió.")];
            return;
        }
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        NSDictionary *json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSString *token = [json[@"access_token"] isKindOfClass:[NSString class]] ? json[@"access_token"] : nil;
        if (error || status < 200 || status >= 300 || !token.length) {
            NSString *oauthError = [json[@"error"] isKindOfClass:[NSString class]] ? json[@"error"] : nil;
            if ([oauthError isEqualToString:@"invalid_grant"]) {
                (void)[self deleteKeychainSession];
                [[NSNotificationCenter defaultCenter] postNotificationName:RYTYouTubeAccountDidChangeNotification object:nil];
            }
            NSError *failure = error ?: RYTAuthError(status, [oauthError isEqualToString:@"invalid_grant"] ?
                @"La autorización venció o fue revocada. Vuelve a conectar tu cuenta." : @"No se pudo renovar la sesión de YouTube.");
            [self finishRefresh:nil error:failure];
            return;
        }
        self.accessToken = token;
        NSTimeInterval lifetime = [json[@"expires_in"] respondsToSelector:@selector(doubleValue)] ? [json[@"expires_in"] doubleValue] : 3600;
        self.accessTokenExpiry = [NSDate dateWithTimeIntervalSinceNow:lifetime];
        [self finishRefresh:token error:nil];
    }] resume];
}

- (void)finishRefresh:(NSString *)token error:(NSError *)error {
    NSArray *waiters = self.refreshWaiters;
    self.refreshWaiters = nil;
    for (void (^reply)(NSString *, NSError *) in waiters) reply(token, error);
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
     willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
     completionHandler:(void (^)(NSURLRequest *))reply {
    reply(nil);
}

- (void)signOut:(void (^)(NSError *))completion {
    [self cancelSignIn];
    NSString *token = self.refreshToken;
    NSError *localError = [self deleteKeychainSession];
    if (!token.length) { if (completion) completion(localError); return; }
    NSMutableURLRequest *request = [self postRequest:RYTRevokeURL form:@{@"token" : token}];
    [[self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        NSError *failure = localError;
        if (!failure && (error || status < 200 || status >= 300)) {
            failure = RYTAuthError(status, @"La sesión se borró de este iPad. Google no confirmó la revocación remota; puedes quitar RetroYT desde la seguridad de tu cuenta de Google.");
        }
        if (completion) completion(failure);
    }] resume];
}

@end
