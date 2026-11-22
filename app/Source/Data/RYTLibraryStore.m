#import "RYTLibraryStore.h"
#import "RYTAPI.h"
#import <math.h>

NSString * const RYTLibraryDidChangeNotification = @"RYTLibraryDidChangeNotification";

static NSString * const HistoryKey = @"rytHistory";
static NSString * const SearchKey = @"rytSearchHistory";
static NSString * const SaveHistoryKey = @"rytSaveHistory";
static NSString * const QualityKey = @"rytDefaultQuality";
static NSString * const ResumeKey = @"rytContinuePlayback";
static NSString * const QueueKey = @"rytWatchQueue";
static NSString * const PositionPrefix = @"rytpos.";

@implementation RYTLibraryStore

+ (NSUserDefaults *)defaults { return [NSUserDefaults standardUserDefaults]; }

+ (void)notifyChanged {
    [[NSNotificationCenter defaultCenter] postNotificationName:RYTLibraryDidChangeNotification object:nil];
}

+ (NSArray<NSDictionary *> *)recordsForKey:(NSString *)key {
    NSMutableArray *records = [NSMutableArray new];
    for (id entry in [[self defaults] arrayForKey:key]) {
        if ([entry isKindOfClass:[NSDictionary class]] && RYTString(entry[@"id"]).length) {
            [records addObject:entry];
        }
    }
    return records;
}

+ (NSArray<RYTVideo *> *)videosFromKey:(NSString *)key {
    NSMutableArray *videos = [NSMutableArray new];
    for (NSDictionary *record in [self recordsForKey:key]) {
        RYTVideo *video = [RYTVideo videoFromDictionary:record];
        video.thumbURL = [RYTAPI thumbnailForVideoID:video.videoId];
        [videos addObject:video];
    }
    return videos;
}

+ (void)writeRecords:(NSArray *)records forKey:(NSString *)key {
    [[self defaults] setObject:records forKey:key];
    [self notifyChanged];
}

+ (NSUInteger)indexOfVideoID:(NSString *)videoID inRecords:(NSArray<NSDictionary *> *)records {
    return [records indexOfObjectPassingTest:^BOOL(NSDictionary *record, NSUInteger index, BOOL *stop) {
        return [RYTString(record[@"id"]) isEqualToString:videoID];
    }];
}

+ (NSArray<RYTVideo *> *)history { return [self videosFromKey:HistoryKey]; }

+ (NSArray<RYTVideo *> *)inProgress {
    NSMutableArray *videos = [NSMutableArray new];
    for (RYTVideo *video in [self history]) {
        if ([self positionForVideoID:video.videoId] > 0) [videos addObject:video];
    }
    return videos;
}

+ (void)addToHistory:(RYTVideo *)video {
    if (![self savesHistory] || !video.videoId.length || video.isChannel) return;
    NSMutableArray *records = [[self recordsForKey:HistoryKey] mutableCopy];
    NSUInteger index = [self indexOfVideoID:video.videoId inRecords:records];
    if (index != NSNotFound) [records removeObjectAtIndex:index];
    [records insertObject:[video localRecord] atIndex:0];
    if (records.count > 50) [records removeLastObject];
    [self writeRecords:records forKey:HistoryKey];
}

+ (void)clearHistory {
    [[self defaults] removeObjectForKey:HistoryKey];
    [self notifyChanged];
}

+ (BOOL)savesHistory {
    id setting = [[self defaults] objectForKey:SaveHistoryKey];
    return setting ? [setting boolValue] : YES;
}

+ (void)setSavesHistory:(BOOL)enabled {
    [[self defaults] setBool:enabled forKey:SaveHistoryKey];
}

+ (BOOL)resumesPlayback {
    id setting = [[self defaults] objectForKey:ResumeKey];
    return setting ? [setting boolValue] : YES;
}

+ (void)setResumesPlayback:(BOOL)enabled {
    [[self defaults] setBool:enabled forKey:ResumeKey];
    [self notifyChanged];
}

+ (BOOL)continuesInBackground {
    return [[self defaults] boolForKey:@"rytBackgroundPlayback"];
}

+ (void)setContinuesInBackground:(BOOL)enabled {
    [[self defaults] setBool:enabled forKey:@"rytBackgroundPlayback"];
}

+ (NSString *)positionKeyForVideoID:(NSString *)videoID {
    return [PositionPrefix stringByAppendingString:videoID];
}

+ (NSTimeInterval)positionForVideoID:(NSString *)videoID {
    if (![self resumesPlayback] || !videoID.length) return 0;
    NSTimeInterval time = [[self defaults] doubleForKey:[self positionKeyForVideoID:videoID]];
    return isfinite(time) && time >= 5 ? time : 0;
}

+ (NSTimeInterval)completionWindowForDuration:(NSTimeInterval)duration {
    return MIN(30.0, MAX(2.0, duration * 0.05));
}

+ (void)savePosition:(NSTimeInterval)position duration:(NSTimeInterval)duration forVideoID:(NSString *)videoID {
    if (![self resumesPlayback] || !videoID.length || !isfinite(position) || position < 0) return;
    if (isfinite(duration) && duration > 0 &&
        position >= duration - [self completionWindowForDuration:duration]) {
        [self clearPositionForVideoID:videoID];
    } else if (position >= 5) {
        [[self defaults] setDouble:position forKey:[self positionKeyForVideoID:videoID]];
    }
}

+ (void)clearPositionForVideoID:(NSString *)videoID {
    if (videoID.length) [[self defaults] removeObjectForKey:[self positionKeyForVideoID:videoID]];
}

+ (void)clearAllPositions {
    NSUserDefaults *defaults = [self defaults];
    for (NSString *key in [defaults dictionaryRepresentation]) {
        if ([key hasPrefix:PositionPrefix]) [defaults removeObjectForKey:key];
    }
    [self notifyChanged];
}

+ (NSArray<RYTVideo *> *)queue { return [self videosFromKey:QueueKey]; }

+ (BOOL)queueContainsVideoID:(NSString *)videoID {
    return [self indexOfVideoID:videoID inRecords:[self recordsForKey:QueueKey]] != NSNotFound;
}

+ (void)addToQueue:(RYTVideo *)video {
    if (!video.videoId.length || video.isChannel) return;
    NSMutableArray *records = [[self recordsForKey:QueueKey] mutableCopy];
    if ([self indexOfVideoID:video.videoId inRecords:records] != NSNotFound) return;
    [records addObject:[video localRecord]];
    [self writeRecords:records forKey:QueueKey];
}

+ (void)refreshQueueVideo:(RYTVideo *)video {
    NSMutableArray *records = [[self recordsForKey:QueueKey] mutableCopy];
    NSUInteger index = [self indexOfVideoID:video.videoId inRecords:records];
    if (index != NSNotFound && ![records[index] isEqual:[video localRecord]]) {
        records[index] = [video localRecord];
        [self writeRecords:records forKey:QueueKey];
    }
}

+ (void)removeFromQueue:(NSString *)videoID {
    NSMutableArray *records = [[self recordsForKey:QueueKey] mutableCopy];
    NSUInteger index = [self indexOfVideoID:videoID inRecords:records];
    if (index == NSNotFound) return;
    [records removeObjectAtIndex:index];
    [self writeRecords:records forKey:QueueKey];
}

+ (void)moveQueueItemAtIndex:(NSUInteger)index toIndex:(NSUInteger)destination {
    NSMutableArray *records = [[self recordsForKey:QueueKey] mutableCopy];
    if (index >= records.count || destination >= records.count || index == destination) return;
    NSDictionary *record = records[index];
    [records removeObjectAtIndex:index];
    [records insertObject:record atIndex:destination];
    [self writeRecords:records forKey:QueueKey];
}

+ (NSString *)defaultQuality {
    NSString *quality = [[self defaults] stringForKey:QualityKey];
    return [@[@"360", @"480", @"720", @"1080"] containsObject:quality ?: @""] ? quality : @"auto";
}

+ (void)setDefaultQuality:(NSString *)quality {
    [[self defaults] setObject:quality ?: @"auto" forKey:QualityKey];
}

+ (NSArray<NSString *> *)searchHistory {
    NSMutableArray *history = [NSMutableArray new];
    for (id value in [[self defaults] arrayForKey:SearchKey]) {
        if ([value isKindOfClass:[NSString class]]) [history addObject:value];
    }
    return history;
}

+ (void)saveSearch:(NSString *)query {
    if (query.length < 2) return;
    NSMutableArray *history = [NSMutableArray arrayWithObject:query];
    for (NSString *term in [self searchHistory]) {
        if ([term caseInsensitiveCompare:query] != NSOrderedSame && history.count < 10) [history addObject:term];
    }
    [[self defaults] setObject:history forKey:SearchKey];
}

+ (void)clearSearchHistory { [[self defaults] removeObjectForKey:SearchKey]; }

@end
