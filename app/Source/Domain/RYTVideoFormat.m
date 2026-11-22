#import "RYTVideoFormat.h"

NSString *RYTFormatDuration(NSString *raw) {
    if (!raw.length || [raw isEqualToString:@"NA"]) return @"";
    long long s = [raw longLongValue];
    if (s <= 0) return @"";
    long h = s / 3600, m = (s % 3600) / 60, sec = s % 60;
    if (h > 0)
        return [NSString stringWithFormat:@"%ld:%02ld:%02ld", h, m, sec];
    return [NSString stringWithFormat:@"%ld:%02ld", m, sec];
}

NSString *RYTFormatViews(NSString *raw) {
    if (!raw.length || [raw isEqualToString:@"NA"]) return @"";
    double v = [raw doubleValue];
    if (v >= 1000000.0)
        return [NSString stringWithFormat:@"%.1f M vistas", v / 1000000.0];
    if (v >= 1000.0)
        return [NSString stringWithFormat:@"%.1f K vistas", v / 1000.0];
    if (v > 0)
        return [NSString stringWithFormat:@"%.0f vistas", v];
    return @"";
}

NSString *RYTFormatDate(NSString *raw) {
    if (raw.length != 8) return @"";
    return [NSString stringWithFormat:@"%@/%@/%@",
            [raw substringFromIndex:6], [raw substringWithRange:NSMakeRange(4, 2)],
            [raw substringToIndex:4]];
}


NSString *RYTVideoIDFromURL(NSURL *url) {
    if (!url) return nil;
    NSURLComponents *parts = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    NSString *host = parts.host.lowercaseString ?: @"";
    NSString *scheme = parts.scheme.lowercaseString ?: @"";
    BOOL retro = [scheme isEqualToString:@"retroyt"];
    BOOL web = [scheme isEqualToString:@"https"] || [scheme isEqualToString:@"http"];
    BOOL youtube = [@[@"youtube.com", @"www.youtube.com", @"m.youtube.com", @"youtube-nocookie.com",
                      @"www.youtube-nocookie.com"] containsObject:host];
    BOOL share = [@[@"youtu.be", @"www.youtu.be"] containsObject:host];
    if (!(retro || (web && (youtube || share)))) return nil;

    NSString *candidate = nil;
    if (retro && [host isEqualToString:@"open"]) {
        for (NSURLQueryItem *item in parts.queryItems) {
            if (![item.name isEqualToString:@"url"]) continue;
            NSURL *target = [NSURL URLWithString:item.value ?: @""];
            if ([@[@"https", @"http"] containsObject:target.scheme.lowercaseString]) return RYTVideoIDFromURL(target);
        }
        return nil;
    }
    if (retro || (youtube && [parts.path isEqualToString:@"/watch"])) {
        for (NSURLQueryItem *item in parts.queryItems) {
            if ([item.name isEqualToString:@"v"]) { candidate = item.value; break; }
        }
    }
    if (!candidate.length && share) candidate = parts.path.lastPathComponent;
    if (!candidate.length && youtube) {
        NSArray *components = [parts.path componentsSeparatedByString:@"/"];
        if (components.count > 2 && [@[@"embed", @"live", @"shorts"] containsObject:components[1]]) {
            candidate = components[2];
        }
    }
    if (!candidate.length && retro) {
        candidate = [host isEqualToString:@"watch"] ? parts.path.lastPathComponent : host;
    }
    if (candidate.length < 6 || candidate.length > 20) return nil;
    NSCharacterSet *valid = [NSCharacterSet characterSetWithCharactersInString:
        @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"];
    return [candidate rangeOfCharacterFromSet:valid.invertedSet].location == NSNotFound ? candidate : nil;
}
