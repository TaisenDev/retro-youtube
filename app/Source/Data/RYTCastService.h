#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface RYTCastService : NSObject
+ (instancetype)sharedService;
- (void)castURL:(NSURL *)URL
          title:(NSString *)title
         channel:(NSString *)channel
    thumbnailURL:(NSString *)thumbnailURL
            isHLS:(BOOL)isHLS
     startPosition:(NSTimeInterval)startPosition
      completion:(void (^)(NSError *error))completion;
@end
