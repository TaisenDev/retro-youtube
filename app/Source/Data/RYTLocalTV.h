#import <Foundation/Foundation.h>

@interface RYTLocalTV : NSObject
+ (instancetype)sharedTV;
- (BOOL)pairWithAddress:(NSString *)address fingerprint:(NSString *)pin code:(NSString *)code;
- (BOOL)isPaired;
- (void)forget;
- (void)sendCommand:(NSDictionary *)command completion:(void (^)(NSError *))completion;
@end
