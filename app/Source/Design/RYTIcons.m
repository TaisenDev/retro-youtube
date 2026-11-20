#import "RYTIcons.h"

static void Line(UIBezierPath *path, CGFloat x, CGFloat y, CGFloat endX, CGFloat endY) {
    [path moveToPoint:CGPointMake(x, y)];
    [path addLineToPoint:CGPointMake(endX, endY)];
}

UIImage *RYTIconImage(RYTIcon type) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(26, 26), NO, 0);
    [[UIColor whiteColor] setStroke];
    UIBezierPath *path = [UIBezierPath bezierPath];
    path.lineWidth = 1.8;
    path.lineCapStyle = kCGLineCapRound;
    path.lineJoinStyle = kCGLineJoinRound;

    switch (type) {
        case RYTIconSearch:
            [path appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(4, 4, 13, 13)]];
            Line(path, 15.5, 15.5, 22, 22);
            break;
        case RYTIconQueue:
            Line(path, 4, 6, 21, 6);
            Line(path, 4, 13, 21, 13);
            Line(path, 4, 20, 14, 20);
            break;
        case RYTIconHistory:
            [path appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(3.5, 3.5, 19, 19)]];
            [path moveToPoint:CGPointMake(13, 7)];
            [path addLineToPoint:CGPointMake(13, 13)];
            [path addLineToPoint:CGPointMake(17.5, 15.5)];
            break;
        case RYTIconSettings:
            for (NSUInteger i = 0; i < 3; i++) {
                CGFloat y = 6 + i * 7;
                CGFloat x = i == 1 ? 16 : 9;
                Line(path, 4, y, x - 2.5, y);
                Line(path, x + 2.5, y, 22, y);
                [path appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - 2.5, y - 2.5, 5, 5)]];
            }
            break;
        case RYTIconAdd:
            Line(path, 7, 13, 19, 13);
            Line(path, 13, 7, 13, 19);
            break;
        case RYTIconCheck:
            [path moveToPoint:CGPointMake(6.5, 13)];
            [path addLineToPoint:CGPointMake(11, 17.5)];
            [path addLineToPoint:CGPointMake(20, 8.5)];
            break;
    }
    [path stroke];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}
