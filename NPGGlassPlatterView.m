#import "NPGGlassPlatterView.h"
#import <CoreFoundation/CoreFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <stdlib.h>

@interface NPGGlassPlatterView ()
@property(nonatomic,strong) UIView *platter;
@property(nonatomic,strong) UIVisualEffectView *dynamicBlurView;
@property(nonatomic,strong) UIView *overlapOcclusionView;
@property(nonatomic,strong) UIImageView *fixedMaterialView;
@property(nonatomic,strong) UIView *blurOpacityMaskView;
@property(nonatomic,strong) UIViewPropertyAnimator *blurAnimator;
@property(nonatomic,strong) CALayer *shadowLayer;
@property(nonatomic,strong) CALayer *edgeShadeLayer;
@property(nonatomic,strong) CALayer *edgeGlowLayer;
@property(nonatomic,strong) NSArray<NSNumber *> *edgeKey;
@property(nonatomic) CGSize shadowSize;
@property(nonatomic) CGFloat shadowCornerRadius;
@property(nonatomic) CGFloat shadowBrightness;
@property(nonatomic) CGFloat shadowThickness;
- (void)npg_setup;
- (void)npg_updateBlurStyle;
- (void)npg_updateFixedMaterialAppearance;
- (void)npg_updateEdgeAppearance;
- (void)npg_updateEdges;
- (void)npg_updateShadow;
- (CGRect)npg_chromeRect;
+ (CGImageRef)npg_makeEdgeImage:(CGSize)size body:(CGRect)body radius:(CGFloat)cornerRadius scale:(CGFloat)scale dark:(BOOL)dark brightness:(CGFloat)brightness thickness:(CGFloat)thickness antialias:(BOOL)aa glow:(BOOL)wantGlow;
@end

static CGFloat NPGCoverage(CGFloat distance, CGFloat nx, CGFloat ny);
static const CGFloat kBodyInset = 2.0/3.0;
static const CGFloat kChromeInset = 1.0/3.0;
static const CGFloat kChromeOutset = 1.0/6.0;
static const CGFloat kShadowSigma = 2.8;
static const CGFloat kShadowOffset = 8.03;
static const CGFloat kShadowOpacity = 0.015;
static const CGFloat kEdgeRimIntensity = 1.50;
static const CGFloat kRimMargin = 1.0;
static CFStringRef const kNPGPreferencesDomain = CFSTR("com.ning.notificationplatterglass");
static CFStringRef const kNPGBlurStyleKey = CFSTR("BlurStyleIndex");
static CFStringRef const kNPGBlurIntensityKey = CFSTR("BlurIntensityPercent");
static CFStringRef const kNPGBlurOpacityKey = CFSTR("BlurOpacityPercent");
static CFStringRef const kNPGEdgeBrightnessKey = CFSTR("EdgeBrightnessPercent");
static CFStringRef const kNPGEdgeThicknessKey = CFSTR("EdgeThicknessPercent");
static CFStringRef const kNPGPreferencesChanged = CFSTR("com.ning.notificationplatterglass.preferences-changed");

static UIBlurEffectStyle NPGBlurStyleForIndex(NSInteger index) {
    static const UIBlurEffectStyle styles[] = {
        UIBlurEffectStyleSystemUltraThinMaterial, UIBlurEffectStyleSystemThinMaterial,
        UIBlurEffectStyleSystemMaterial, UIBlurEffectStyleSystemThickMaterial,
        UIBlurEffectStyleSystemChromeMaterial,
        UIBlurEffectStyleSystemUltraThinMaterialLight, UIBlurEffectStyleSystemThinMaterialLight,
        UIBlurEffectStyleSystemMaterialLight, UIBlurEffectStyleSystemThickMaterialLight,
        UIBlurEffectStyleSystemChromeMaterialLight,
        UIBlurEffectStyleSystemUltraThinMaterialDark, UIBlurEffectStyleSystemThinMaterialDark,
        UIBlurEffectStyleSystemMaterialDark, UIBlurEffectStyleSystemThickMaterialDark,
        UIBlurEffectStyleSystemChromeMaterialDark,
        UIBlurEffectStyleExtraLight, UIBlurEffectStyleLight, UIBlurEffectStyleDark,
        UIBlurEffectStyleRegular, UIBlurEffectStyleProminent
    };
    return (index >= 0 && index < (NSInteger)(sizeof(styles) / sizeof(styles[0]))) ? styles[index] : styles[9];
}

static NSInteger NPGReadBlurStyle(void) {
    CFPropertyListRef value = CFPreferencesCopyAppValue(kNPGBlurStyleKey, kNPGPreferencesDomain);
    NSInteger index = 9;
    if (value && CFGetTypeID(value) == CFNumberGetTypeID()) CFNumberGetValue((CFNumberRef)value, kCFNumberNSIntegerType, &index);
    if (value) CFRelease(value);
    return (index >= 0 && index <= 20) ? index : 9;
}

static CGFloat NPGReadBlurIntensity(void) {
    CFPropertyListRef value = CFPreferencesCopyAppValue(kNPGBlurIntensityKey, kNPGPreferencesDomain);
    CGFloat percent = 100.0;
    if (value && CFGetTypeID(value) == CFNumberGetTypeID()) CFNumberGetValue((CFNumberRef)value, kCFNumberCGFloatType, &percent);
    if (value) CFRelease(value);
    return fmin(fmax(percent, 0.0), 100.0) / 100.0;
}

static CGFloat NPGReadBlurOpacity(void) {
    CFPropertyListRef value = CFPreferencesCopyAppValue(kNPGBlurOpacityKey, kNPGPreferencesDomain);
    CGFloat percent = 100.0;
    if (value && CFGetTypeID(value) == CFNumberGetTypeID()) CFNumberGetValue((CFNumberRef)value, kCFNumberCGFloatType, &percent);
    if (value) CFRelease(value);
    return fmin(fmax(percent, 0.0), 100.0) / 100.0;
}

static CGFloat NPGReadEdgeValue(CFStringRef key, CGFloat fallback) {
    CFPropertyListRef value = CFPreferencesCopyAppValue(key, kNPGPreferencesDomain);
    CGFloat percent = fallback;
    if (value && CFGetTypeID(value) == CFNumberGetTypeID()) CFNumberGetValue((CFNumberRef)value, kCFNumberCGFloatType, &percent);
    if (value) CFRelease(value);
    return fmin(fmax(percent, 0.0), 100.0) / 100.0;
}

static UIImage *NPGCreateFixedRegularImage(BOOL dark, CGFloat intensity) {
    const size_t width = 256, height = 256;
    NSMutableData *data = [NSMutableData dataWithLength:width * height * 4];
    uint8_t *pixels = data.mutableBytes;
    CGFloat strength = fmin(fmax(intensity, 0.0), 1.0);
    for (size_t y = 0; y < height; y++) {
        for (size_t x = 0; x < width; x++) {
            CGFloat u = ((CGFloat)x + 0.5) / width, v = ((CGFloat)y + 0.5) / height;
            CGFloat cloudA = sin((u * 1.7 + v * 1.2) * 2.0 * M_PI);
            CGFloat cloudB = cos((u * 1.1 - v * 1.9) * 2.0 * M_PI);
            CGFloat cloudC = sin((u * 2.4 + v * 0.6) * 2.0 * M_PI);
            CGFloat cloud = 0.48 * cloudA + 0.34 * cloudB + 0.18 * cloudC;
            uint32_t hash = (uint32_t)(x * 374761393u + y * 668265263u);
            hash = (hash ^ (hash >> 13)) * 1274126177u;
            CGFloat grain = ((CGFloat)(hash ^ (hash >> 16)) / 4294967295.0) - 0.5;
            CGFloat topSheen = pow(fmax(0.0, 1.0 - v), 2.0);
            CGFloat sideGlow = exp(-pow((u - 0.12) / 0.20, 2.0));
            CGFloat lowerShade = pow(v, 3.0);
            CGFloat base = dark ? 0.655 : 0.720;
            CGFloat haze = strength * (0.018 * cloud + 0.003 * grain);
            CGFloat sheen = 0.034 * topSheen + 0.014 * sideGlow;
            CGFloat values[3] = {
                base - 0.012 + sheen + haze - 0.010 * lowerShade,
                base + sheen + haze - 0.009 * lowerShade,
                base + 0.018 + 0.90 * sheen + haze - 0.007 * lowerShade
            };
            CGFloat alpha = fmin(fmax(0.84 + 0.09 * topSheen + 0.04 * sideGlow - 0.035 * lowerShade, 0.80), 0.98);
            size_t offset = (y * width + x) * 4;
            for (size_t channel = 0; channel < 3; channel++) {
                CGFloat premultiplied = fmin(fmax(values[channel], 0.0), 1.0) * alpha;
                pixels[offset + channel] = (uint8_t)lrint(premultiplied * 255.0);
            }
            pixels[offset + 3] = (uint8_t)lrint(alpha * 255.0);
        }
    }
    CGColorSpaceRef colorSpace = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef context = colorSpace ? CGBitmapContextCreate(pixels, width, height, 8, width * 4, colorSpace,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big) : NULL;
    CGImageRef cgImage = context ? CGBitmapContextCreateImage(context) : NULL;
    UIImage *image = cgImage ? [UIImage imageWithCGImage:cgImage scale:1.0 orientation:UIImageOrientationUp] : nil;
    if (cgImage) CGImageRelease(cgImage);
    if (context) CGContextRelease(context);
    if (colorSpace) CGColorSpaceRelease(colorSpace);
    return image;
}

static UIImage *NPGFixedRegularImage(BOOL dark, CGFloat intensity) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ cache = [NSCache new]; cache.countLimit = 32; });
    NSInteger level = (NSInteger)lrint(fmin(fmax(intensity, 0.0), 1.0) * 20.0);
    NSString *key = [NSString stringWithFormat:@"%@-%ld", dark ? @"dark" : @"light", (long)level];
    UIImage *image = [cache objectForKey:key];
    if (image == nil) {
        image = NPGCreateFixedRegularImage(dark, (CGFloat)level / 20.0);
        if (image) [cache setObject:image forKey:key];
    }
    return image;
}

static void NPGPreferencesDidChange(CFNotificationCenterRef center, void *observer, CFStringRef name,
                                    const void *object, CFDictionaryRef userInfo) {
    (void)center; (void)name; (void)object; (void)userInfo;
    __weak NPGGlassPlatterView *view = (__bridge NPGGlassPlatterView *)observer;
    dispatch_async(dispatch_get_main_queue(), ^{ [view npg_updateBlurStyle]; });
}

static CGFloat NPGCoverage(CGFloat distance, CGFloat nx, CGFloat ny) {
    CGFloat major = MAX(fabs(nx), fabs(ny)), minor = MIN(fabs(nx), fabs(ny));
    CGFloat outer = (major + minor) / 2.0, off = fabs(distance);
    if (off >= outer) return distance < 0 ? 1 : 0;
    if (off <= (major - minor) / 2.0 || minor < 0.0001) return MIN(MAX(0.5 - distance / major, 0), 1);
    CGFloat tail = outer - off, area = tail * tail / (2.0 * major * minor);
    return distance < 0 ? 1 - area : area;
}

static CGPathRef NPGCreateRoundedRectPath(CGRect rect, CGFloat radius) {
    return CGPathCreateWithRoundedRect(rect, radius, radius, NULL);
}

static CGImageRef NPGCachedEdgeImage(CGSize size, CGRect body, CGFloat radius, CGFloat scale,
                                     BOOL dark, CGFloat brightness, CGFloat thickness, BOOL glow) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ cache = [NSCache new]; cache.countLimit = 48; cache.totalCostLimit = 24 * 1024 * 1024; });
    NSString *key = [NSString stringWithFormat:@"%.2f:%.2f:%.2f:%.2f:%.2f:%.2f:%.2f:%.2f:%d:%.3f:%.3f:%d",
        size.width, size.height, body.origin.x, body.origin.y, body.size.width, body.size.height,
        radius, scale, dark, brightness, thickness, glow];
    UIImage *cached = [cache objectForKey:key];
    if (cached.CGImage) return cached.CGImage;
    CGImageRef image = [NPGGlassPlatterView npg_makeEdgeImage:size body:body radius:radius scale:scale
        dark:dark brightness:brightness thickness:thickness antialias:YES glow:glow];
    if (image) {
        cached = [UIImage imageWithCGImage:image scale:scale orientation:UIImageOrientationUp];
        [cache setObject:cached forKey:key cost:CGImageGetBytesPerRow(image) * CGImageGetHeight(image)];
        CGImageRelease(image);
    }
    return cached.CGImage;
}

@implementation NPGGlassPlatterView

+ (NSArray<NSNumber *> *)darkGlow { return @[@53,@38,@25,@10,@8,@7,@6,@5,@4,@4,@3,@3,@2,@2,@2,@1,@1]; }
+ (NSArray<NSNumber *> *)lightGlow { return @[@43,@30,@17,@6,@4,@3,@2,@2,@1,@1]; }

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self npg_setup];
    return self;
}

- (void)npg_setup {
    self.backgroundColor = UIColor.clearColor;
    self.opaque = NO;
    self.userInteractionEnabled = NO;
    self.blurStyleIndex = NPGReadBlurStyle();
    self.blurIntensity = NPGReadBlurIntensity();
    self.blurOpacity = NPGReadBlurOpacity();
    self.edgeBrightness = NPGReadEdgeValue(kNPGEdgeBrightnessKey, 100.0);
    self.edgeThickness = NPGReadEdgeValue(kNPGEdgeThicknessKey, 50.0);
    self.shadowBrightness = self.edgeBrightness;
    self.shadowThickness = self.edgeThickness;
    _platter = [UIView new];
    _platter.userInteractionEnabled = NO;
    _platter.clipsToBounds = YES;
    _dynamicBlurView = [[UIVisualEffectView alloc] initWithEffect:nil];
    _dynamicBlurView.userInteractionEnabled = NO;
    _dynamicBlurView.clipsToBounds = YES;
    _blurOpacityMaskView = [UIView new];
    _blurOpacityMaskView.backgroundColor = UIColor.whiteColor;
    _dynamicBlurView.maskView = _blurOpacityMaskView;
    [_platter addSubview:_dynamicBlurView];
    _overlapOcclusionView = [UIView new];
    _overlapOcclusionView.userInteractionEnabled = NO;
    _overlapOcclusionView.backgroundColor = [UIColor colorWithWhite:0.72 alpha:0.78];
    if (@available(iOS 13.0, *)) {
        _overlapOcclusionView.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
            return traits.userInterfaceStyle == UIUserInterfaceStyleDark
                ? [UIColor colorWithWhite:0.42 alpha:0.78]
                : [UIColor colorWithWhite:0.72 alpha:0.78];
        }];
    }
    [_platter addSubview:_overlapOcclusionView];
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    _fixedMaterialView = [[UIImageView alloc] initWithImage:NPGFixedRegularImage(dark, self.blurIntensity)];
    _fixedMaterialView.userInteractionEnabled = NO;
    _fixedMaterialView.contentMode = UIViewContentModeScaleToFill;
    _fixedMaterialView.hidden = YES;
    [_platter addSubview:_fixedMaterialView];
    _overlapOcclusionView.hidden = YES;
    [self addSubview:_platter];
    _shadowLayer = [CALayer layer];
    _shadowLayer.actions = @{ @"bounds": [NSNull null], @"position": [NSNull null], @"contents": [NSNull null] };
    [self.layer addSublayer:_shadowLayer];
    _edgeShadeLayer = [CALayer layer];
    _edgeGlowLayer = [CALayer layer];
    NSDictionary *actions = @{ @"bounds": [NSNull null], @"position": [NSNull null], @"contents": [NSNull null] };
    _edgeShadeLayer.actions = actions; _edgeGlowLayer.actions = actions;
    [_edgeGlowLayer setCompositingFilter:@"plusL"];
    [self.layer addSublayer:_edgeShadeLayer];
    [self.layer addSublayer:_edgeGlowLayer];
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge const void *)self,
        NPGPreferencesDidChange, kNPGPreferencesChanged, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    [self npg_updateBlurStyle];
    [self npg_updateEdgeAppearance];
}

- (void)setGlassCornerRadius:(CGFloat)glassCornerRadius {
    if (fabs(_glassCornerRadius - glassCornerRadius) < 0.001) return;
    _glassCornerRadius = glassCornerRadius;
    self.edgeKey = nil;
    self.shadowCornerRadius = 0;
    [self setNeedsLayout];
}

- (CGRect)npg_chromeRect { return CGRectInset(self.bounds, kChromeInset, -kChromeOutset); }

- (void)layoutSubviews {
    [super layoutSubviews];
    if (CGRectGetHeight(self.bounds) <= 2 || CGRectGetWidth(self.bounds) <= 2) return;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    CGRect body = CGRectInset([self npg_chromeRect], kBodyInset, kBodyInset);
    if (!CGRectEqualToRect(_platter.frame, body)) _platter.frame = body;
    CGFloat radius = self.glassCornerRadius > 0 ? self.glassCornerRadius : MIN(CGRectGetWidth(body), CGRectGetHeight(body)) / 2.0;
    if (fabs(_platter.layer.cornerRadius - radius) > 0.001) _platter.layer.cornerRadius = radius;
    if (![_platter.layer.cornerCurve isEqualToString:kCACornerCurveContinuous]) _platter.layer.cornerCurve = kCACornerCurveContinuous;
    CGRect materialBounds = _platter.bounds;
    if (!CGRectEqualToRect(_dynamicBlurView.frame, materialBounds)) _dynamicBlurView.frame = materialBounds;
    if (fabs(_dynamicBlurView.layer.cornerRadius - radius) > 0.001) _dynamicBlurView.layer.cornerRadius = radius;
    if (!CGRectEqualToRect(_overlapOcclusionView.frame, materialBounds)) _overlapOcclusionView.frame = materialBounds;
    if (fabs(_overlapOcclusionView.layer.cornerRadius - radius) > 0.001) _overlapOcclusionView.layer.cornerRadius = radius;
    if (![_overlapOcclusionView.layer.cornerCurve isEqualToString:kCACornerCurveContinuous]) _overlapOcclusionView.layer.cornerCurve = kCACornerCurveContinuous;
    if (![_dynamicBlurView.layer.cornerCurve isEqualToString:kCACornerCurveContinuous]) _dynamicBlurView.layer.cornerCurve = kCACornerCurveContinuous;
    if (!CGRectEqualToRect(_fixedMaterialView.frame, materialBounds)) _fixedMaterialView.frame = materialBounds;
    if (fabs(_fixedMaterialView.layer.cornerRadius - radius) > 0.001) _fixedMaterialView.layer.cornerRadius = radius;
    if (![_fixedMaterialView.layer.cornerCurve isEqualToString:kCACornerCurveContinuous]) _fixedMaterialView.layer.cornerCurve = kCACornerCurveContinuous;
    _blurOpacityMaskView.frame = _dynamicBlurView.bounds;
    [self npg_applyBlurOpacity];
    [self npg_updateEdges];
    [self npg_updateShadow];
    [CATransaction commit];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previous]) {
        [self npg_applyBlurOpacity];
        [self npg_updateEdgeAppearance];
        if (self.blurStyleIndex == 20) [self npg_updateFixedMaterialAppearance];
    }
}

- (void)npg_applyBlurOpacity {
    CGRect maskFrame = _dynamicBlurView.bounds;
    if (!CGRectEqualToRect(_blurOpacityMaskView.frame, maskFrame)) _blurOpacityMaskView.frame = maskFrame;
    CGFloat maskAlpha = self.blurOpacity;
    if (fabs(_blurOpacityMaskView.alpha - maskAlpha) > 0.001) _blurOpacityMaskView.alpha = maskAlpha;
    if (fabs(_dynamicBlurView.alpha - 1.0) > 0.001) _dynamicBlurView.alpha = 1.0;
    if (_dynamicBlurView.maskView != _blurOpacityMaskView) _dynamicBlurView.maskView = _blurOpacityMaskView;
    CGFloat veilAlpha = 0.65;
    if (fabs(_overlapOcclusionView.alpha - veilAlpha) > 0.001) _overlapOcclusionView.alpha = veilAlpha;
    if (fabs(_fixedMaterialView.alpha - self.blurOpacity) > 0.001) _fixedMaterialView.alpha = self.blurOpacity;
}

- (void)setBlurOpacity:(CGFloat)blurOpacity {
    _blurOpacity = fmin(fmax(blurOpacity, 0.0), 1.0);
    if (_blurOpacityMaskView) [self npg_applyBlurOpacity];
}

- (void)npg_updateBlurStyle {
    NSInteger nextStyle = NPGReadBlurStyle();
    CGFloat nextIntensity = NPGReadBlurIntensity();
    BOOL changedStyle = nextStyle != self.blurStyleIndex;
    BOOL changedIntensity = fabs(nextIntensity - self.blurIntensity) > 0.0001;
    self.blurStyleIndex = nextStyle;
    self.blurIntensity = nextIntensity;
    self.blurOpacity = NPGReadBlurOpacity();
    self.edgeBrightness = NPGReadEdgeValue(kNPGEdgeBrightnessKey, 100.0);
    self.edgeThickness = NPGReadEdgeValue(kNPGEdgeThicknessKey, 50.0);
    BOOL fixed = nextStyle == 20;
    _fixedMaterialView.hidden = !fixed;
    _dynamicBlurView.hidden = fixed;
    _overlapOcclusionView.hidden = fixed;
    if (fixed) {
        [self.blurAnimator stopAnimation:YES];
        self.blurAnimator = nil;
        _dynamicBlurView.effect = nil;
        if (changedStyle || changedIntensity || _fixedMaterialView.image == nil)
            [self npg_updateFixedMaterialAppearance];
        return;
    }
    if (changedStyle || self.blurAnimator == nil) {
        [self.blurAnimator stopAnimation:YES];
        UIBlurEffect *effect = [UIBlurEffect effectWithStyle:NPGBlurStyleForIndex(nextStyle)];
        __weak NPGGlassPlatterView *weakSelf = self;
        self.blurAnimator = [[UIViewPropertyAnimator alloc] initWithDuration:1.0 curve:UIViewAnimationCurveLinear animations:^{
            weakSelf.dynamicBlurView.effect = effect;
        }];
        [self.blurAnimator startAnimation];
        [self.blurAnimator pauseAnimation];
    }
    self.blurAnimator.fractionComplete = nextIntensity;
}

- (void)npg_updateFixedMaterialAppearance {
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    _fixedMaterialView.image = NPGFixedRegularImage(dark, self.blurIntensity);
}

- (void)setBlurIntensity:(CGFloat)blurIntensity {
    _blurIntensity = fmin(fmax(blurIntensity, 0.0), 1.0);
    if (self.blurStyleIndex == 20) [self npg_updateFixedMaterialAppearance];
    else if (self.blurAnimator) self.blurAnimator.fractionComplete = _blurIntensity;
}

- (void)npg_updateEdgeAppearance {
    self.edgeKey = nil;
    [self setNeedsLayout];
}

- (void)dealloc {
    // Swipe-to-dismiss can release this view while its blur animator is paused.
    // Stop it synchronously before releasing the animator to avoid UIKit's
    // active animator assertion during teardown.
    UIViewPropertyAnimator *animator = _blurAnimator;
    if (animator && animator.state != UIViewAnimatingStateStopped)
        [animator stopAnimation:YES];
    _blurAnimator = nil;
    CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge const void *)self,
                                       kNPGPreferencesChanged, NULL);
}

+ (CGImageRef)npg_makeEdgeImage:(CGSize)size body:(CGRect)body radius:(CGFloat)cornerRadius scale:(CGFloat)scale dark:(BOOL)dark brightness:(CGFloat)brightness thickness:(CGFloat)thickness antialias:(BOOL)aa glow:(BOOL)wantGlow {
    CGFloat widthScale = 0.50 + thickness;
    CGFloat lightScale = brightness;
    int w = (int)round(size.width * scale), h = (int)round(size.height * scale);
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (w <= 0 || h <= 0 || !space) { if (space) CGColorSpaceRelease(space); return nil; }
    NSMutableData *data = [NSMutableData dataWithLength:(NSUInteger)w * h * 4];
    uint8_t *bytes = data.mutableBytes;
    NSArray *profile = dark ? [self darkGlow] : [self lightGlow];
    CGFloat radius = MIN(cornerRadius, MIN(body.size.width, body.size.height) / 2) * scale;
    CGFloat cx = CGRectGetMidX(body) * scale, cy = CGRectGetMidY(body) * scale;
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
        CGFloat dx = x + 0.5 - cx, dy = y + 0.5 - cy;
        CGFloat halfW = body.size.width * scale / 2, halfH = body.size.height * scale / 2;
        CGFloat qx = fabs(dx) - (halfW - radius), qy = fabs(dy) - (halfH - radius);
        CGFloat ox = MAX(qx, 0), oy = MAX(qy, 0), len = sqrt(ox * ox + oy * oy);
        CGFloat dist = len + MIN(MAX(qx, qy), 0) - radius;
        CGFloat nx = 0, ny = dy < 0 ? -1 : 1;
        if (len > 0.0001) { nx = (dx < 0 ? -1 : 1) * ox / len; ny = (dy < 0 ? -1 : 1) * oy / len; }
        else if (qx > qy) { nx = dx < 0 ? -1 : 1; ny = 0; }
        CGFloat side = pow(nx * nx, 3), vertical = pow(ny * ny, 0.8), shade = 0, glow = 0;
        if (aa) {
            CGFloat inside = NPGCoverage(dist, nx, ny);
            CGFloat near = NPGCoverage(dist - widthScale, nx, ny);
            CGFloat far = NPGCoverage(dist - 2.0 * widthScale, nx, ny);
            CGFloat firstBand = dark ? (0.70 * side) : (0.12 + 0.23 * side);
            CGFloat secondBand = dark ? (0.34 * side) : (0.06 + 0.11 * side);
            shade = (near - inside) * firstBand + (far - near) * secondBand;
            if (inside > 0) {
                CGFloat depth = MAX(-dist, 0), p = depth / MAX(widthScale, 0.1) - 0.5, gl = 0;
                if (p < profile.count - 1) {
                    if (p <= 0) gl = [profile[0] doubleValue];
                    else { NSInteger i = (NSInteger)p; CGFloat f = p - i; gl = [profile[i] doubleValue] + ([profile[i + 1] doubleValue] - [profile[i] doubleValue]) * f; }
                }
                /* Preserve the original directional profile, scaled by the brightness slider. */
                glow = gl * vertical * inside * lightScale * kEdgeRimIntensity;
                if (ny < 0) shade += 0.016 * exp(-pow((depth - 33 * widthScale) / (18 * widthScale), 2)) * ny * ny * inside;
                shade += 0.021 * exp(-pow(depth / (35 * widthScale), 2)) * nx * nx * inside;
            }
        }
        NSUInteger off = ((NSUInteger)y * w + x) * 4;
        if (wantGlow) {
            uint8_t gb = (uint8_t)(MIN(MAX(glow, 0), 255));
            bytes[off + 3] = gb;
            bytes[off] = bytes[off + 1] = bytes[off + 2] = gb;
        } else {
            uint8_t sb = (uint8_t)(MIN(MAX(shade * lightScale * 1.15, 0), 1) * 255);
            bytes[off + 3] = sb;
        }
    }
    CGContextRef ctx = CGBitmapContextCreate(bytes, w, h, 8, w * 4, space,
        kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
    CGImageRef image = ctx ? CGBitmapContextCreateImage(ctx) : nil;
    if (ctx) CGContextRelease(ctx);
    CGColorSpaceRelease(space);
    return image;
}

- (void)npg_updateEdges {
    CGFloat scale = self.traitCollection.displayScale > 0 ? self.traitCollection.displayScale : UIScreen.mainScreen.scale;
    CGFloat radius = self.glassCornerRadius > 0 ? self.glassCornerRadius : MIN(self.bounds.size.width, self.bounds.size.height) / 2.0;
    CGRect chrome = [self npg_chromeRect], frame = CGRectInset(chrome, -kRimMargin, -kRimMargin);
    self.edgeShadeLayer.frame = frame; self.edgeGlowLayer.frame = frame;
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    NSArray *key = @[@(chrome.size.width), @(chrome.size.height), @(frame.size.width), @(frame.size.height), @(scale), @(dark), @(radius), @(self.edgeBrightness), @(self.edgeThickness)];
    if ([key isEqual:self.edgeKey]) return;
    self.edgeKey = key;
    CGRect body = CGRectOffset(CGRectInset(chrome, kBodyInset, kBodyInset), -frame.origin.x, -frame.origin.y);
    CGImageRef shade = NPGCachedEdgeImage(frame.size, body, radius, scale, dark, self.edgeBrightness, self.edgeThickness, NO);
    CGImageRef glow = NPGCachedEdgeImage(frame.size, body, radius, scale, dark, self.edgeBrightness, self.edgeThickness, YES);
    self.edgeShadeLayer.contentsScale = scale; self.edgeGlowLayer.contentsScale = scale;
    self.edgeShadeLayer.contents = shade ? (__bridge id)shade : nil;
    self.edgeGlowLayer.contents = glow ? (__bridge id)glow : nil;
}

- (void)npg_updateShadow {
    CGSize size = self.bounds.size;
    CGFloat radius = self.glassCornerRadius > 0 ? self.glassCornerRadius : size.height * 0.24;
    if (CGSizeEqualToSize(size, self.shadowSize) && fabs(radius - self.shadowCornerRadius) < 0.001 &&
        fabs(self.shadowBrightness - self.edgeBrightness) < 0.001 && fabs(self.shadowThickness - self.edgeThickness) < 0.001) return;
    self.shadowSize = size;
    self.shadowCornerRadius = radius;
    self.shadowBrightness = self.edgeBrightness;
    self.shadowThickness = self.edgeThickness;
    self.shadowLayer.frame = self.bounds;
    CGPathRef shadowPath = NPGCreateRoundedRectPath(self.bounds, radius);
    self.shadowLayer.shadowPath = shadowPath;
    CGPathRelease(shadowPath);
    self.shadowLayer.shadowColor = UIColor.blackColor.CGColor;
    self.shadowLayer.shadowOffset = CGSizeMake(0, kShadowOffset);
    self.shadowLayer.shadowRadius = kShadowSigma * (0.5 + self.edgeThickness);
    self.shadowLayer.shadowOpacity = (float)(kShadowOpacity * self.edgeBrightness);
}

- (void)setEdgeBrightness:(CGFloat)value {
    _edgeBrightness = fmin(fmax(value, 0.0), 1.0);
    self.edgeKey = nil;
    if (_edgeShadeLayer) [self setNeedsLayout];
}

- (void)setEdgeThickness:(CGFloat)value {
    _edgeThickness = fmin(fmax(value, 0.0), 1.0);
    self.edgeKey = nil;
    if (_edgeShadeLayer) [self setNeedsLayout];
}
@end
