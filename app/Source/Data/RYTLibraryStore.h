#import "RYTVideo.h"

extern NSString * const RYTLibraryDidChangeNotification;

@interface RYTLibraryStore : NSObject
+ (NSArray<RYTVideo *> *)history;
+ (NSArray<RYTVideo *> *)inProgress;
+ (void)addToHistory:(RYTVideo *)video;
+ (void)clearHistory;
+ (BOOL)savesHistory;
+ (void)setSavesHistory:(BOOL)enabled;
+ (BOOL)resumesPlayback;
+ (void)setResumesPlayback:(BOOL)enabled;
+ (BOOL)continuesInBackground;
+ (void)setContinuesInBackground:(BOOL)enabled;
+ (NSTimeInterval)positionForVideoID:(NSString *)videoID;
+ (void)savePosition:(NSTimeInterval)position duration:(NSTimeInterval)duration forVideoID:(NSString *)videoID;
+ (void)clearPositionForVideoID:(NSString *)videoID;
+ (void)clearAllPositions;
+ (NSTimeInterval)completionWindowForDuration:(NSTimeInterval)duration;

+ (NSArray<RYTVideo *> *)queue;
+ (BOOL)queueContainsVideoID:(NSString *)videoID;
+ (void)addToQueue:(RYTVideo *)video;
+ (void)refreshQueueVideo:(RYTVideo *)video;
+ (void)removeFromQueue:(NSString *)videoID;
+ (void)moveQueueItemAtIndex:(NSUInteger)index toIndex:(NSUInteger)destination;

+ (NSString *)defaultQuality;
+ (void)setDefaultQuality:(NSString *)quality;
+ (void)saveSearch:(NSString *)query;
+ (NSArray<NSString *> *)searchHistory;
+ (void)clearSearchHistory;
@end
