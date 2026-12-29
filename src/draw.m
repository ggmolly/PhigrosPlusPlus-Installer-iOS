#import "draw.h"

// the tangent of the one angle everything leans at, 14 degrees
static const CGFloat LEAN = 0.25;

UIColor *argb(uint32_t colour) {
  return [UIColor colorWithRed:(colour >> 16 & 255) / 255.0
                         green:(colour >> 8 & 255) / 255.0
                          blue:(colour & 255) / 255.0
                         alpha:(colour >> 24) / 255.0];
}

static UIBezierPath *slanted(CGRect rect, CGFloat lean) {
  UIBezierPath *path = [UIBezierPath bezierPath];
  [path moveToPoint:CGPointMake(CGRectGetMinX(rect) + lean, CGRectGetMinY(rect))];
  [path addLineToPoint:CGPointMake(CGRectGetMaxX(rect), CGRectGetMinY(rect))];
  [path addLineToPoint:CGPointMake(CGRectGetMaxX(rect) - lean, CGRectGetMaxY(rect))];
  [path addLineToPoint:CGPointMake(CGRectGetMinX(rect), CGRectGetMaxY(rect))];
  [path closePath];
  return path;
}

NSData *badged(UIImage *icon, CGFloat size) {
  // the tab in its own units: 60 wide, 40 high, leaning 12, with a + centred at (23, 20) and (42, 20)
  const CGFloat width = 60, height = 40, lean = 12, arm = 8, bar = 2.5, k = 0.52 * size / width;
  const CGRect tab = {{0.94 * size - width * k, 0.94 * size - height * k}, {width * k, height * k}};
  UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat new];
  format.scale = 1;
  format.opaque = YES;
  UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size) format:format];
  return [renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *context) {
    [icon drawInRect:CGRectMake(0, 0, size, size)];
    [argb(0x80000000) setFill];
    [slanted(CGRectOffset(tab, 0.02 * size, 0.02 * size), lean * k) fill];
    [argb(0xFFF4F2F6) setFill];
    [slanted(tab, lean * k) fill];
    [argb(0xFF0D0A0E) setFill];
    for (NSNumber *plus in @[ @23, @42 ]) {
      CGFloat x = tab.origin.x + plus.doubleValue * k, y = CGRectGetMidY(tab);
      [context fillRect:CGRectMake(x - arm * k, y - bar * k, 2 * arm * k, 2 * bar * k)];
      [context fillRect:CGRectMake(x - bar * k, y - arm * k, 2 * bar * k, 2 * arm * k)];
    }
  }];
}

@implementation Slant

+ (Class)layerClass {
  return CAShapeLayer.class;
}

- (instancetype)initWithColour:(uint32_t)colour outline:(uint32_t)outline {
  self = [super init];
  CAShapeLayer *shape = (CAShapeLayer *)self.layer;
  shape.fillColor = argb(colour).CGColor;
  shape.strokeColor = argb(outline).CGColor;
  shape.lineWidth = 1 / UIScreen.mainScreen.scale;
  return self;
}

- (void)layoutSubviews {
  [super layoutSubviews];
  ((CAShapeLayer *)self.layer).path = slanted(self.bounds, self.bounds.size.height * LEAN).CGPath;
}

@end

@implementation Bar {
  CAShapeLayer *_track, *_fill, *_band;
}

- (instancetype)init {
  self = [super init];
  self.backgroundColor = argb(0x24FFFFFF);
  _track = [CAShapeLayer layer];
  _fill = [CAShapeLayer layer];
  _band = [CAShapeLayer layer];
  _fill.fillColor = _band.fillColor = UIColor.whiteColor.CGColor;
  _band.hidden = YES;
  self.layer.mask = _track;
  [self.layer addSublayer:_fill];
  [self.layer addSublayer:_band];
  return self;
}

// the fill is as long as the track and slides in from its left, a lean longer so it meets the track's slanted start
- (void)layoutSubviews {
  [super layoutSubviews];
  CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
  [CATransaction begin];
  CATransaction.disableActions = YES;
  _track.path = slanted(self.bounds, h).CGPath;
  _fill.path = slanted(CGRectMake(-w - 2 * h, 0, w + 2 * h, h), h).CGPath;
  _fill.position = CGPointMake(_fraction * (w + h), 0);
  _band.path = slanted(CGRectMake(0, 0, 0.3 * w, h), h).CGPath;
  [CATransaction commit];
}

- (void)setFraction:(CGFloat)fraction {
  _fraction = fraction;
  [CATransaction begin];
  CATransaction.animationDuration = 0.25;
  _fill.position = CGPointMake(fraction * (self.bounds.size.width + self.bounds.size.height), 0);
  [CATransaction commit];
}

- (void)setSweeping:(BOOL)sweeping {
  if (sweeping == _sweeping) return;
  _sweeping = sweeping;
  _fill.opacity = sweeping ? 0.35 : 1;
  _band.hidden = !sweeping;
  [_band removeAllAnimations];
  if (!sweeping) return;
  CABasicAnimation *sweep = [CABasicAnimation animationWithKeyPath:@"position.x"];
  sweep.fromValue = @(-0.3 * self.bounds.size.width);
  sweep.toValue = @(self.bounds.size.width);
  sweep.duration = 1.2;
  sweep.repeatCount = HUGE_VALF;
  sweep.removedOnCompletion = NO;
  sweep.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
  [_band addAnimation:sweep forKey:nil];
}

@end

// the title screen's colours, a 3x3 grid read row by row
static const uint32_t COLOURS[] = {0xFF3D4450, 0xFF2A2433, 0xFF2C5356, 0xFF4A3A3C, 0xFF55303A,
                                   0xFF3A2C40, 0xFF35505A, 0xFF4A1C4C, 0xFF3F5A58};
// each colour's glow, back to front: its index, centre and radii as fractions of the screen
static const struct { int colour; CGFloat x, y, rx, ry; } SPOTS[] = {
    {8, 1, 1, .55, .6}, {6, 0, 1, .55, .6}, {2, 1, 0, .55, .6}, {0, 0, 0, .55, .6}, {5, 1.04, .5, .45, .55},
    {3, -.04, .5, .45, .55}, {7, .5, 1.06, .5, .5}, {1, .5, -.06, .5, .5}, {4, .5, .45, .55, .5}};
// the lights: where, as fractions of the screen, and their radius
static const struct { CGFloat x, y, r; } LIGHTS[] = {
    {.07, .74, 30}, {.31, .9, 18}, {.86, .11, 15}, {.95, .46, 27}, {.51, .03, 13}, {.12, .18, 23}, {.64, .62, 11}};
static const int DRIFT_STEPS = 48;

@implementation Fog {
  CGSize _painted;
}

// the colours are painted once, small: stretched over the screen they blur by themselves
- (void)paint:(CGSize)size {
  CGSize small = {192, MAX(1, round(192 * size.height / size.width))};
  UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat new];
  format.scale = 1;
  format.opaque = YES;
  UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:small format:format];
  self.layer.contents = (id)[renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
    CGContextRef canvas = context.CGContext;
    [[argb(COLOURS[4]) colorWithAlphaComponent:0.72] setFill];
    [context fillRect:context.format.bounds];
    for (size_t i = 0; i < sizeof SPOTS / sizeof *SPOTS; i++) {
      UIColor *colour = argb(COLOURS[SPOTS[i].colour]);
      NSArray *colours = @[ (id)colour.CGColor, (id)[colour colorWithAlphaComponent:0].CGColor ];
      CGGradientRef glow = CGGradientCreateWithColors(NULL, (__bridge CFArrayRef)colours, (CGFloat[]){0, .72});
      CGContextSaveGState(canvas);
      CGContextTranslateCTM(canvas, SPOTS[i].x * small.width, SPOTS[i].y * small.height);
      CGContextScaleCTM(canvas, SPOTS[i].rx * small.width, SPOTS[i].ry * small.height);
      CGContextDrawRadialGradient(canvas, glow, CGPointZero, 0, CGPointZero, 1, 0);
      CGContextRestoreGState(canvas);
      CGGradientRelease(glow);
    }
  }].CGImage;
}

// a light is a soft disc inside a fading halo half as wide again, each somewhere else along the same path
- (void)light:(size_t)i over:(CGSize)size {
  CAGradientLayer *light = [CAGradientLayer layer];
  light.type = kCAGradientLayerRadial;
  light.startPoint = CGPointMake(.5, .5);
  light.endPoint = CGPointMake(1, 1);
  light.colors = @[ (id)argb(0x3DFFFFFF).CGColor, (id)argb(0x3DFFFFFF).CGColor, (id)argb(0x16FFFFFF).CGColor, (id)argb(0x00FFFFFF).CGColor ];
  light.locations = @[ @0, @.63, @.69, @1 ];
  light.bounds = CGRectMake(0, 0, 3 * LIGHTS[i].r, 3 * LIGHTS[i].r);
  NSMutableArray *path = [NSMutableArray array];
  for (int step = 0; step <= DRIFT_STEPS; step++) {
    CGFloat at = fabs(fmod((CGFloat)step / DRIFT_STEPS + i * .37, 2) - 1);
    [path addObject:@(CGPointMake(LIGHTS[i].x * size.width + at * 40, LIGHTS[i].y * size.height - at * 60))];
  }
  CAKeyframeAnimation *drift = [CAKeyframeAnimation animationWithKeyPath:@"position"];
  drift.values = path;
  drift.duration = 24;
  drift.autoreverses = YES;
  drift.repeatCount = HUGE_VALF;
  drift.removedOnCompletion = NO;
  [light addAnimation:drift forKey:nil];
  [self.layer addSublayer:light];
}

- (void)layoutSubviews {
  [super layoutSubviews];
  CGSize size = self.bounds.size;
  if (CGSizeEqualToSize(size, _painted) || !size.width) return;
  _painted = size;
  [self paint:size];
  self.layer.sublayers = nil;
  for (size_t i = 0; i < sizeof LIGHTS / sizeof *LIGHTS; i++) [self light:i over:size];
}

@end
