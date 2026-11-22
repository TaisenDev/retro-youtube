#import <Foundation/Foundation.h>

extern NSString * const RYTYouTubeAccountDidChangeNotification;

@interface RYTYouTubeAuth : NSObject
+ (instancetype)sharedAuth;
- (BOOL)isSignedIn;
- (void)beginSignInWithClientID:(NSString *)clientID secret:(NSString *)clientSecret
                          code:(void (^)(NSString *userCode, NSString *verificationURL, NSTimeInterval expiresIn, NSError *error))onCode
                 completion:(void (^)(NSError *error))completion;
- (void)cancelSignIn;
- (void)accessToken:(void (^)(NSString *token, NSError *error))completion;
- (void)signOut:(void (^)(NSError *error))completion;
@end
