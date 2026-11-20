#import "RYTVideo.h"

NSString *RYTString(id value) {
    if ([value isKindOfClass:[NSString class]]) return value;
    if ([value isKindOfClass:[NSNumber class]]) return [value stringValue];
    return @"";
}

@implementation RYTVideo

+ (instancetype)videoFromDictionary:(NSDictionary *)dictionary {
    RYTVideo *video = [self new];
    video.videoId = RYTString(dictionary[@"id"]);
    video.title = RYTString(dictionary[@"title"]);
    video.channel = RYTString(dictionary[@"channel"]);
    video.duration = RYTString(dictionary[@"duration"]);
    video.views = RYTString(dictionary[@"views"]);
    id flag = dictionary[@"isChannel"];
    video.isChannel = [flag respondsToSelector:@selector(boolValue)] && [flag boolValue];
    video.browseID = RYTString(dictionary[@"browseID"]);
    video.thumbURL = RYTString(dictionary[@"thumbURL"]);
    return video;
}

- (NSDictionary *)localRecord {
    return @{@"id": self.videoId ?: @"", @"title": self.title ?: @"",
             @"channel": self.channel ?: @"", @"duration": self.duration ?: @""};
}

@end
