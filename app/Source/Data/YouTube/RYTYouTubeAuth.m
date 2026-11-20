#import "RYTYouTubeAuth.h"
#import <Security/Security.h>

NSString * const RYTYouTubeAccountDidChangeNotification = @"RYTYouTubeAccountDidChangeNotification";

static NSString *const RYTAuthService = @"com.taisen.retroyt.youtube.session";
static NSString *const RYTAuthAccount = @"refresh-token";
static NSString *const RYTYouTubeBase = @"https://www.youtube.com";
static NSString *const RYTDeviceCodeURL = @"https://www.youtube.com/o/oauth2/device/code";
static NSString *const RYTTokenURL = @"https://www.youtube.com/o/oauth2/token";
static NSString *const RYTRevokeURL = @"https://oauth2.googleapis.com/revoke";
static NSString *const RYTDeviceScope = @"http://gdata.youtube.com https://www.googleapis.com/auth/youtube-paid-content";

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

@interface RYTYouTubeAuth ()
@property (strong) NSURLSession *session;
@property (copy) NSString *accessToken;
@property (strong) NSDate *accessTokenExpiry;
@property (assign) NSUInteger attempt;
@property (copy) NSString *pendingDeviceCode;
@property (copy) NSString *pendingClientID;
@property (copy) NSString *pendingClientSecret;
@property (copy) NSString *refreshToken;
@property (copy) NSString *clientID;
@property (copy) NSString *clientSecret;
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
        auth.session = [NSURLSession sessionWithConfiguration:configuration];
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

- (NSMutableURLRequest *)postJSONRequest:(NSString *)url body:(NSDictionary *)body {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:20];
    request.HTTPMethod = @"POST";
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [request setValue:@"Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version" forHTTPHeaderField:@"User-Agent"];
    return request;
}

- (void)discoverTVClient:(void (^)(NSString *, NSString *, NSError *))completion {
    NSMutableURLRequest *pageRequest = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://www.youtube.com/tv"]
                                                              cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                          timeoutInterval:20];
    [pageRequest setValue:@"Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version" forHTTPHeaderField:@"User-Agent"];
    [pageRequest setValue:@"en-US" forHTTPHeaderField:@"Accept-Language"];
    [[self.session dataTaskWithRequest:pageRequest completionHandler:^(NSData *pageData, NSURLResponse *pageResponse, NSError *pageError) {
        NSInteger pageStatus = [(NSHTTPURLResponse *)pageResponse statusCode];
        NSString *html = pageData ? [[NSString alloc] initWithData:pageData encoding:NSUTF8StringEncoding] : nil;
        if (pageError || pageStatus < 200 || pageStatus >= 300 || !html.length) {
            completion(nil, nil, pageError ?: RYTAuthError(pageStatus, @"No se pudo obtener la configuración segura de autenticación de YouTube."));
            return;
        }
        NSRegularExpression *scriptRegex = [NSRegularExpression regularExpressionWithPattern:@"<script\\s+id=\"base-js\"\\s+src=\"([^\"]+)\"[^>]*><\\/script>" options:0 error:nil];
        NSTextCheckingResult *scriptMatch = [scriptRegex firstMatchInString:html options:0 range:NSMakeRange(0, html.length)];
        if (!scriptMatch || [scriptMatch rangeAtIndex:1].location == NSNotFound) {
            completion(nil, nil, RYTAuthError(1, @"YouTube cambió la configuración de inicio de sesión. Actualiza RetroYT para continuar."));
            return;
        }
        NSString *scriptPath = [html substringWithRange:[scriptMatch rangeAtIndex:1]];
        NSURL *scriptURL = [NSURL URLWithString:scriptPath relativeToURL:[NSURL URLWithString:RYTYouTubeBase]].absoluteURL;
        NSString *scriptHost = scriptURL.host.lowercaseString;
        BOOL trustedHost = [scriptHost isEqualToString:@"youtube.com"] || [scriptHost hasSuffix:@".youtube.com"];
        if (![scriptURL.scheme.lowercaseString isEqualToString:@"https"] || !trustedHost) {
            completion(nil, nil, RYTAuthError(2, @"YouTube devolvió una dirección de autenticación no válida."));
            return;
        }
        NSMutableURLRequest *scriptRequest = [NSMutableURLRequest requestWithURL:scriptURL
                                                                    cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                                timeoutInterval:20];
        [scriptRequest setValue:@"Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version" forHTTPHeaderField:@"User-Agent"];
        [scriptRequest setValue:@"https://www.youtube.com/tv" forHTTPHeaderField:@"Referer"];
        [[self.session dataTaskWithRequest:scriptRequest completionHandler:^(NSData *scriptData, NSURLResponse *scriptResponse, NSError *scriptError) {
            NSInteger scriptStatus = [(NSHTTPURLResponse *)scriptResponse statusCode];
            NSString *javascript = scriptData ? [[NSString alloc] initWithData:scriptData encoding:NSUTF8StringEncoding] : nil;
            if (scriptError || scriptStatus < 200 || scriptStatus >= 300 || !javascript.length) {
                completion(nil, nil, scriptError ?: RYTAuthError(scriptStatus, @"YouTube no entregó la configuración de inicio de sesión."));
                return;
            }
            NSRegularExpression *identityRegex = [NSRegularExpression regularExpressionWithPattern:@"clientId:\"([^\"]+)\",[^\\n\\r]*?:\"([^\"]+)\"" options:0 error:nil];
            NSTextCheckingResult *identityMatch = [identityRegex firstMatchInString:javascript options:0 range:NSMakeRange(0, javascript.length)];
            if (!identityMatch || [identityMatch rangeAtIndex:2].location == NSNotFound) {
                completion(nil, nil, RYTAuthError(3, @"No se encontró una configuración válida de autenticación de YouTube."));
                return;
            }
            NSString *clientID = [javascript substringWithRange:[identityMatch rangeAtIndex:1]];
            NSString *clientSecret = [javascript substringWithRange:[identityMatch rangeAtIndex:2]];
            if (![clientID hasSuffix:@".apps.googleusercontent.com"] || clientSecret.length < 8) {
                completion(nil, nil, RYTAuthError(4, @"La configuración de autenticación de YouTube no pasó la validación."));
                return;
            }
            completion(clientID, clientSecret, nil);
        }] resume];
    }] resume];
}

- (void)beginSignInWithCode:(void (^)(NSString *, NSString *, NSTimeInterval, NSError *))onCode
                 completion:(void (^)(NSError *))completion {
    [self cancelSignIn];
    NSUInteger attempt = self.attempt;
    __weak typeof(self) weakSelf = self;
    [self discoverTVClient:^(NSString *clientID, NSString *clientSecret, NSError *error) {
        RYTYouTubeAuth *strongSelf = weakSelf;
        if (!strongSelf || attempt != strongSelf.attempt) return;
        if (error) { dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(error); }); return; }
        strongSelf.pendingClientID = clientID;
        strongSelf.pendingClientSecret = clientSecret;
        NSString *deviceID = [NSUUID UUID].UUIDString;
        NSMutableURLRequest *request = [strongSelf postJSONRequest:RYTDeviceCodeURL body:@{
            @"client_id" : clientID,
            @"scope" : RYTDeviceScope,
            @"device_id" : deviceID,
            @"device_model" : @"ytlr::"
        }];
        [[strongSelf.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *requestError) {
            if (attempt != strongSelf.attempt) return;
            NSInteger status = [(NSHTTPURLResponse *)response statusCode];
            NSDictionary *json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
            NSString *deviceCode = [json[@"device_code"] isKindOfClass:[NSString class]] ? json[@"device_code"] : nil;
            NSString *userCode = [json[@"user_code"] isKindOfClass:[NSString class]] ? json[@"user_code"] : nil;
            NSString *verifyURL = [json[@"verification_url"] isKindOfClass:[NSString class]] ? json[@"verification_url"] : nil;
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
    }];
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
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(interval * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        RYTYouTubeAuth *strongSelf = weakSelf;
        if (!strongSelf || attempt != strongSelf.attempt || !strongSelf.pendingDeviceCode.length) return;
        NSMutableURLRequest *request = [strongSelf postJSONRequest:RYTTokenURL body:@{
            @"client_id" : clientID, @"client_secret" : clientSecret,
            @"code" : deviceCode, @"grant_type" : @"http://oauth.net/grant_type/device/1.0"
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
    self.pendingClientID = nil;
    self.pendingClientSecret = nil;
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
    NSMutableURLRequest *request = [self postJSONRequest:RYTTokenURL body:@{
        @"client_id" : self.clientID, @"client_secret" : self.clientSecret,
        @"refresh_token" : self.refreshToken, @"grant_type" : @"refresh_token"
    }];
    [[self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        NSDictionary *json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSString *token = [json[@"access_token"] isKindOfClass:[NSString class]] ? json[@"access_token"] : nil;
        if (error || status < 200 || status >= 300 || !token.length) {
            NSString *oauthError = [json[@"error"] isKindOfClass:[NSString class]] ? json[@"error"] : nil;
            if ([oauthError isEqualToString:@"invalid_grant"]) (void)[self deleteKeychainSession];
            NSError *failure = error ?: RYTAuthError(status, [oauthError isEqualToString:@"invalid_grant"] ?
                @"La autorización venció o fue revocada. Vuelve a conectar tu cuenta." : @"No se pudo renovar la sesión de YouTube.");
            if (completion) completion(nil, failure);
            return;
        }
        self.accessToken = token;
        NSTimeInterval lifetime = [json[@"expires_in"] respondsToSelector:@selector(doubleValue)] ? [json[@"expires_in"] doubleValue] : 3600;
        self.accessTokenExpiry = [NSDate dateWithTimeIntervalSinceNow:lifetime];
        if (completion) completion(token, nil);
    }] resume];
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
