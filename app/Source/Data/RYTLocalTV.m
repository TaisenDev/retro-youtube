#import "RYTLocalTV.h"
#import <CommonCrypto/CommonDigest.h>
#import <Security/Security.h>
#import <arpa/inet.h>

@interface RYTLocalTV () <NSURLSessionDelegate, NSURLSessionTaskDelegate>
@property (copy) NSString *address;
@property (copy) NSString *pin;
@property (copy) NSString *code;
@property (strong) NSURLSession *session;
@end

@implementation RYTLocalTV
+ (instancetype)sharedTV {
    static RYTLocalTV *tv;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ tv = [RYTLocalTV new]; });
    return tv;
}

- (BOOL)pairWithAddress:(NSString *)address fingerprint:(NSString *)pin code:(NSString *)code {
    NSCharacterSet *space = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    address = [address stringByTrimmingCharactersInSet:space];
    pin = [[[pin componentsSeparatedByCharactersInSet:space] componentsJoinedByString:@""] uppercaseString];
    code = [code stringByTrimmingCharactersInSet:space];
    struct in_addr ip;
    if (inet_pton(AF_INET, address.UTF8String, &ip) != 1) return NO;
    uint32_t bits = ntohl(ip.s_addr);
    BOOL local = (bits >> 24) == 10 || (bits >> 20) == 0xac1 || (bits >> 16) == 0xc0a8;
    NSCharacterSet *hex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789ABCDEF"];
    NSCharacterSet *digits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"];
    if (!local || pin.length != 32 || [pin rangeOfCharacterFromSet:hex.invertedSet].location != NSNotFound ||
        code.length != 8 || [code rangeOfCharacterFromSet:digits.invertedSet].location != NSNotFound) return NO;
    [self forget];
    self.address = address;
    self.pin = pin;
    self.code = code;
    NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    configuration.HTTPShouldSetCookies = NO;
    configuration.URLCredentialStorage = nil;
    configuration.TLSMinimumSupportedProtocol = kTLSProtocol12;
    configuration.timeoutIntervalForResource = 8;
    self.session = [NSURLSession sessionWithConfiguration:configuration delegate:self
                                           delegateQueue:[NSOperationQueue mainQueue]];
    return YES;
}

- (BOOL)isPaired { return self.session != nil; }

- (void)forget {
    [self.session invalidateAndCancel];
    self.session = nil;
    self.address = nil;
    self.pin = nil;
    self.code = nil;
}

- (void)sendCommand:(NSDictionary *)command completion:(void (^)(NSError *))completion {
    if (!self.session) return;
    NSURLSession *session = self.session;
    NSString *address = [NSString stringWithFormat:@"https://%@:47737/control", self.address];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:address]];
    request.HTTPMethod = @"POST";
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:command options:0 error:nil];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:self.code forHTTPHeaderField:@"X-RetroYT-Code"];
    [[session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (session != self.session) return;
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        if (status != 202 || error) {
            NSString *message = @"Comprueba la dirección y la huella, y deja RetroYT TV abierto en la misma red.";
            if (status == 403) message = @"El código cambió. Vuelve a vincular la TV.";
            else if (status == 429) message = @"Espera 30 segundos antes de volver a intentar.";
            else if (status == 400) message = @"Este video no se puede enviar a RetroYT TV.";
            error = [NSError errorWithDomain:@"RYTLocalTV" code:status userInfo:@{NSLocalizedDescriptionKey: message}];
        }
        completion(error);
    }] resume];
}

- (void)URLSession:(NSURLSession *)session didReceiveChallenge:(NSURLAuthenticationChallenge *)challenge
 completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential *))reply {
    SecTrustRef trust = challenge.protectionSpace.serverTrust;
    if (session == self.session && trust &&
        [challenge.protectionSpace.authenticationMethod isEqualToString:NSURLAuthenticationMethodServerTrust] &&
        [challenge.protectionSpace.host isEqualToString:self.address]) {
        SecCertificateRef certificate = SecTrustGetCertificateAtIndex(trust, 0);
        NSData *data = certificate ? CFBridgingRelease(SecCertificateCopyData(certificate)) : nil;
        unsigned char digest[CC_SHA256_DIGEST_LENGTH];
        if (data.length) {
            CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
            NSMutableString *fingerprint = [NSMutableString stringWithCapacity:32];
            for (NSUInteger index = 0; index < 16; index++) [fingerprint appendFormat:@"%02X", digest[index]];
            if ([fingerprint isEqualToString:self.pin]) {
                reply(NSURLSessionAuthChallengeUseCredential, [NSURLCredential credentialForTrust:trust]);
                return;
            }
        }
    }
    reply(NSURLSessionAuthChallengeCancelAuthenticationChallenge, nil);
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest *))reply {
    reply(nil);
}
@end
