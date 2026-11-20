#import <UIKit/UIKit.h>

typedef NS_ENUM(NSUInteger, RYTIcon) {
    RYTIconSearch, RYTIconQueue, RYTIconHistory, RYTIconSettings,
    RYTIconAdd, RYTIconCheck
};

UIImage *RYTIconImage(RYTIcon type);
