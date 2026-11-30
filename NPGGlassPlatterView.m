#import "NPGGlassPlatterView.h"
#import <Accelerate/Accelerate.h>
#import <CoreFoundation/CoreFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <stdlib.h>

@interface NPGGlassPlatterView ()
@property(nonatomic,strong) UIView *platter;
@property(nonatomic,strong) UIVisualEffectView *dynamicBlurView;
@property(nonatomic,strong) UIImageView *fixedMaterialView;
@property(nonatomic,strong) UIView *blurOpacityMaskView;
@property(nonatomic,strong) UIViewPropertyAnimator *blurAnimator;
@property(nonatomic,strong) CALayer *shadowLayer;
@property(nonatomic,strong) CALayer *edgeShadeLayer;
@property(nonatomic,strong) CALayer *edgeGlowLayer;
@property(nonatomic,copy) NSArray<NSNumber *> *edgeKey;
@property(nonatomic) CGSize shadowSize;
@property(nonatomic) CGFloat shadowCornerRadius;
- (void)npg_setup;
- (void)npg_updateBlurStyle;
- (void)npg_updateFixedMaterialAppearance;
- (void)npg_updateEdgeAppearance;
- (void)npg_updateEdges;
- (void)npg_updateShadow;
- (CGRect)npg_chromeRect;
+ (CGImageRef)npg_makeEdgeImage:(CGSize)size body:(CGRect)body radius:(CGFloat)cornerRadius scale:(CGFloat)scale dark:(BOOL)dark antialias:(BOOL)aa glow:(BOOL)wantGlow;
+ (CGImageRef)npg_shadowImage:(CGSize)bar radius:(CGFloat)cornerRadius margin:(CGFloat)margin sigma:(CGFloat)sigma offset:(CGFloat)offset opacity:(CGFloat)opacity scale:(CGFloat)scale;
@end

static CGFloat NPGCoverage(CGFloat distance, CGFloat nx, CGFloat ny);
static const CGFloat kBodyInset = 2.0/3.0;
static const CGFloat kChromeInset = 1.0/3.0;
static const CGFloat kChromeOutset = 1.0/6.0;
static const CGFloat kShadowSigma = 2.8;
static const CGFloat kShadowOffset = 8.03;
static const CGFloat kShadowOpacity = 0.012;
static const CGFloat kRimMargin = 1.0;
static CFStringRef const kNPGPreferencesDomain = CFSTR("com.ning.notificationplatterglass");
static CFStringRef const kNPGBlurStyleKey = CFSTR("BlurStyleIndex");
static CFStringRef const kNPGBlurIntensityKey = CFSTR("BlurIntensityPercent");
static CFStringRef const kNPGBlurOpacityKey = CFSTR("BlurOpacityPercent");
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

static UIImage *NPGCreateFixedRegularImage(BOOL dark, CGFloat intensity) {
    const size_t width = 256, height = 256;
    NSMutableData *data = [NSMutableData dataWithLength:width * height * 4];
    uint8_t *pixels = data.mutableBytes;
    for (size_t y = 0; y < height; y++) {
        for (size_t x = 0; x < width; x++) {
            CGFloat u = (CGFloat)x / width, v = (CGFloat)y / height;
            CGFloat cloud = sin((u * 3.0 + v * 2.0) * 2.0 * M_PI) * 0.45 +
                            cos((u * 2.0 - v * 3.0) * 2.0 * M_PI) * 0.35 +
                            sin((u + v) * 2.0 * M_PI) * 0.20;
            uint32_t hash = (uint32_t)(x * 374761393u + y * 668265263u);
            hash = (hash ^ (hash >> 13)) * 1274126177u;
            CGFloat grain = ((CGFloat)(hash ^ (hash >> 16)) / 4294967295.0) - 0.5;
            CGFloat base = dark ? 0.17 : 0.92;
            CGFloat topLight = (1.0 - v) * (dark ? 0.012 : 0.018);
            CGFloat variation = intensity * ((dark ? 0.025 : 0.018) * cloud + (dark ? 0.022 : 0.016) * grain);
            CGFloat value = fmin(fmax(base + topLight + variation, 0.0), 1.0);
            size_t offset = (y * width + x) * 4;
            pixels[offset] = (uint8_t)lrint(value * 255.0);
            pixels[offset + 1] = (uint8_t)lrint(fmin(value + (dark ? 0.004 : 0.006), 1.0) * 255.0);
            pixels[offset + 2] = (uint8_t)lrint(fmin(value + (dark ? 0.012 : 0.018), 1.0) * 255.0);
            pixels[offset + 3] = 255;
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

static CGFloat NPGCoverage(CGFloat distance, CGFloat nx, CGFloat ny);

static void NPGPreferencesDidChange(CFNotificationCenterRef center, void *observer, CFStringRef name,
                                    const void *object, CFDictionaryRef userInfo) {
    (void)center; (void)name; (void)object; (void)userInfo;
    __weak NPGGlassPlatterView *view = (__bridge NPGGlassPlatterView *)observer;
    dispatch_async(dispatch_get_main_queue(), ^{ [view npg_updateBlurStyle]; });
}

static CGFloat NPGCoverage(CGFloat distance, CGFloat nx, CGFloat ny) {
    CGFloat major = MAX(fabs(nx), fabs(ny)), minor = MIN(fabs(nx), fabs(ny));
    CGFloat outer = (major + minor)/2.0, off = fabs(distance);
    if (off >= outer) return distance < 0 ? 1 : 0;
    if (off <= (major-minor)/2.0 || minor < .0001) return MIN(MAX(.5-distance/major,0),1);
    CGFloat tail = outer-off, area = tail*tail/(2*major*minor);
    return distance < 0 ? 1-area : area;
}

static CGImageRef NPGFixedEdgeImage(BOOL dark, BOOL glow) {
    static CGImageRef images[4] = { NULL, NULL, NULL, NULL };
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGFloat scale = MAX(UIScreen.mainScreen.scale, 1.0);
        CGSize size = CGSizeMake(192, 128);
        CGRect body = CGRectMake(1, 1, 190, 126);
        images[0] = [NPGGlassPlatterView npg_makeEdgeImage:size body:body radius:22 scale:scale dark:NO antialias:YES glow:NO];
        images[1] = [NPGGlassPlatterView npg_makeEdgeImage:size body:body radius:22 scale:scale dark:NO antialias:YES glow:YES];
        images[2] = [NPGGlassPlatterView npg_makeEdgeImage:size body:body radius:22 scale:scale dark:YES antialias:YES glow:NO];
        images[3] = [NPGGlassPlatterView npg_makeEdgeImage:size body:body radius:22 scale:scale dark:YES antialias:YES glow:YES];
    });
    return images[(dark ? 2 : 0) + (glow ? 1 : 0)];
}

static CGImageRef NPGFixedShadowImage(void) {
    static CGImageRef image;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGFloat scale = MAX(UIScreen.mainScreen.scale, 1.0);
        image = [NPGGlassPlatterView npg_shadowImage:CGSizeMake(158, 94) radius:22 margin:17
                                               sigma:kShadowSigma offset:kShadowOffset opacity:kShadowOpacity scale:scale];
    });
    return image;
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
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    _fixedMaterialView = [[UIImageView alloc] initWithImage:NPGFixedRegularImage(dark, self.blurIntensity)];
    _fixedMaterialView.userInteractionEnabled = NO;
    _fixedMaterialView.contentMode = UIViewContentModeScaleToFill;
    _fixedMaterialView.hidden = YES;
    [_platter addSubview:_fixedMaterialView];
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
    [self.layer insertSublayer:_shadowLayer above:_platter.layer];
    CGRect body = CGRectInset([self npg_chromeRect], kBodyInset, kBodyInset);
    _platter.frame = body;
    CGFloat radius = self.glassCornerRadius > 0 ? self.glassCornerRadius : MIN(CGRectGetWidth(body), CGRectGetHeight(body)) / 2.0;
    _platter.layer.cornerRadius = radius;
    _platter.layer.cornerCurve = kCACornerCurveContinuous;
    _dynamicBlurView.frame = _platter.bounds;
    _dynamicBlurView.layer.cornerRadius = radius;
    _dynamicBlurView.layer.cornerCurve = kCACornerCurveContinuous;
    _fixedMaterialView.frame = _platter.bounds;
    _fixedMaterialView.layer.cornerRadius = radius;
    _fixedMaterialView.layer.cornerCurve = kCACornerCurveContinuous;
    _blurOpacityMaskView.frame = _dynamicBlurView.bounds;
    [self npg_applyBlurOpacity];
    [self npg_updateEdges];
    [self npg_updateShadow];
    [CATransaction commit];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previous]) {
        [self npg_updateEdgeAppearance];
        if (self.blurStyleIndex == 20) [self npg_updateFixedMaterialAppearance];
    }
}

- (void)npg_applyBlurOpacity {
    _blurOpacityMaskView.frame = _dynamicBlurView.bounds;
    _blurOpacityMaskView.alpha = self.blurOpacity;
    _dynamicBlurView.maskView = _blurOpacityMaskView;
    _fixedMaterialView.alpha = self.blurOpacity;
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
    BOOL fixed = nextStyle == 20;
    _fixedMaterialView.hidden = !fixed;
    _dynamicBlurView.hidden = fixed;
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
    CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge const void *)self,
                                       kNPGPreferencesChanged, NULL);
}

+ (CGImageRef)npg_makeEdgeImage:(CGSize)size body:(CGRect)body radius:(CGFloat)cornerRadius scale:(CGFloat)scale dark:(BOOL)dark antialias:(BOOL)aa glow:(BOOL)wantGlow {
    int w=(int)round(size.width*scale), h=(int)round(size.height*scale);
    CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (w<=0 || h<=0 || !space) { if(space)CGColorSpaceRelease(space); return nil; }
    NSMutableData *data=[NSMutableData dataWithLength:(NSUInteger)w*h*4];
    uint8_t *bytes=data.mutableBytes;
    NSArray *profile=dark ? [self darkGlow] : [self lightGlow];
    CGFloat radius=MIN(cornerRadius, MIN(body.size.width,body.size.height)/2)*scale, cx=CGRectGetMidX(body)*scale, cy=CGRectGetMidY(body)*scale;
    for(int y=0;y<h;y++) for(int x=0;x<w;x++) {
        CGFloat dx=x+.5-cx, dy=y+.5-cy;
        CGFloat halfW=body.size.width*scale/2, halfH=body.size.height*scale/2;
        CGFloat qx=fabs(dx)-(halfW-radius), qy=fabs(dy)-(halfH-radius);
        CGFloat ox=MAX(qx,0), oy=MAX(qy,0), len=sqrt(ox*ox+oy*oy);
        CGFloat dist=len+MIN(MAX(qx,qy),0)-radius;
        CGFloat nx=0, ny=dy<0?-1:1;
        if(len>0.0001){ nx=(dx<0?-1:1)*ox/len; ny=(dy<0?-1:1)*oy/len; }
        else if(qx>qy){ nx=dx<0?-1:1; ny=0; }
        CGFloat side=pow(nx*nx,3), vertical=pow(ny*ny,.8), shade=0, glow=0;
        if(aa){ CGFloat inside=NPGCoverage(dist,nx,ny), near=NPGCoverage(dist-1,nx,ny), far=NPGCoverage(dist-2,nx,ny);
            CGFloat firstBand = dark ? (0.70 * side) : (0.12 + 0.23 * side);
            CGFloat secondBand = dark ? (0.34 * side) : (0.06 + 0.11 * side);
            shade = (near - inside) * firstBand + (far - near) * secondBand;
            if(inside>0){ CGFloat depth=MAX(-dist,0), p=depth-.5, gl=0;
                if(p<profile.count-1){ if(p<=0) gl=[profile[0] doubleValue]; else { NSInteger i=(NSInteger)p; CGFloat f=p-i; gl=[profile[i] doubleValue]+([profile[i+1] doubleValue]-[profile[i] doubleValue])*f; } }
                glow=gl*vertical*inside;
                if(ny<0) shade += .016*exp(-pow((depth-33)/18,2))*ny*ny*inside;
                shade += .021*exp(-pow(depth/35,2))*nx*nx*inside;
            }
        }
        NSUInteger off=((NSUInteger)y*w+x)*4; uint8_t sb=(uint8_t)(MIN(MAX(shade,0),1)*255); uint8_t gb=(uint8_t)(MIN(MAX(glow,0),255));
        bytes[off+3]=wantGlow?gb:sb; if(wantGlow){bytes[off]=gb;bytes[off+1]=gb;bytes[off+2]=gb;} 
    }
    CGContextRef ctx=CGBitmapContextCreate(bytes,w,h,8,w*4,space,kCGBitmapByteOrder32Little|kCGImageAlphaPremultipliedFirst);
    CGImageRef image=ctx?CGBitmapContextCreateImage(ctx):nil; if(ctx)CGContextRelease(ctx); CGColorSpaceRelease(space); return image;
}

- (void)npg_updateEdges {
    CGFloat scale=self.traitCollection.displayScale>0?self.traitCollection.displayScale:UIScreen.mainScreen.scale;
    CGRect chrome=[self npg_chromeRect], raw=CGRectInset(chrome,-kRimMargin,-kRimMargin), frame=raw;
    if(self.window){ CGRect iw=[self convertRect:raw toView:self.window]; CGFloat minx=floor(iw.origin.x*scale)/scale,miny=floor(iw.origin.y*scale)/scale,maxx=ceil(CGRectGetMaxX(iw)*scale)/scale,maxy=ceil(CGRectGetMaxY(iw)*scale)/scale; frame=CGRectMake(raw.origin.x+minx-iw.origin.x,raw.origin.y+miny-iw.origin.y,maxx-minx,maxy-miny); }
    self.edgeShadeLayer.frame=frame; self.edgeGlowLayer.frame=frame;
    BOOL dark=self.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark;
    NSArray *key=@[@(scale),@(dark)];
    if ([key isEqual:self.edgeKey]) return;
    self.edgeKey=key;
    self.edgeShadeLayer.contentsScale=scale; self.edgeGlowLayer.contentsScale=scale;
    self.edgeShadeLayer.contentsGravity=kCAGravityResize; self.edgeGlowLayer.contentsGravity=kCAGravityResize;
    self.edgeShadeLayer.contentsCenter=CGRectMake(23.0/192.0,23.0/128.0,146.0/192.0,82.0/128.0);
    self.edgeGlowLayer.contentsCenter=self.edgeShadeLayer.contentsCenter;
    self.edgeShadeLayer.contents=(__bridge id)NPGFixedEdgeImage(dark,NO);
    self.edgeGlowLayer.contents=(__bridge id)NPGFixedEdgeImage(dark,YES);
}

- (void)npg_updateShadow {
    CGSize size=self.bounds.size; CGFloat cornerRadius=self.glassCornerRadius>0?self.glassCornerRadius:size.height/2.0;
    if(CGSizeEqualToSize(size,self.shadowSize)&&fabs(cornerRadius-self.shadowCornerRadius)<0.001)return;
    self.shadowSize=size; self.shadowCornerRadius=cornerRadius;
    CGFloat margin=17.0; self.shadowLayer.frame=CGRectInset(self.bounds,-margin,-margin);
    CGFloat scale=self.traitCollection.displayScale>0?self.traitCollection.displayScale:UIScreen.mainScreen.scale;
    self.shadowLayer.contentsScale=scale; self.shadowLayer.contentsGravity=kCAGravityResize;
    self.shadowLayer.contentsCenter=CGRectMake(25.0/192.0,25.0/128.0,142.0/192.0,78.0/128.0);
    self.shadowLayer.contents=(__bridge id)NPGFixedShadowImage();
}

+ (CGImageRef)npg_shadowImage:(CGSize)bar radius:(CGFloat)cornerRadius margin:(CGFloat)margin sigma:(CGFloat)sigma offset:(CGFloat)offset opacity:(CGFloat)opacity scale:(CGFloat)scale {
    int w=(int)round((bar.width+2*margin)*scale), h=(int)round((bar.height+2*margin)*scale), rows=MAX((int)round(bar.height*scale),1); if(w<=0||h<=0)return nil;
    CGFloat spread=MAX(sigma*scale,.5)*sqrt(2), radius=MIN(cornerRadius,bar.height/2.0)*scale,left=margin*scale;
    NSMutableData *hd=[NSMutableData dataWithLength:(NSUInteger)rows*w*sizeof(float)], *vd=[NSMutableData dataWithLength:(NSUInteger)h*rows*sizeof(float)]; float *H=hd.mutableBytes,*V=vd.mutableBytes;
    for(int r=0;r<rows;r++){CGFloat y=fabs(r+.5-bar.height*scale/2.0), qy=MAX(y-radius,0), half=(bar.width*scale/2.0-radius)+sqrt(MAX(radius*radius-qy*qy,0)), start=left+bar.width*scale/2.0-half, end=left+bar.width*scale/2.0+half;for(int x=0;x<w;x++){CGFloat xx=x+.5;H[r*w+x]=(float)(.5*(erfc((xx-end)/spread)-erfc((xx-start)/spread)));}}
    CGFloat top=(margin+offset)*scale,norm=1/(MAX(sigma*scale,.5)*sqrt(2*M_PI)); for(int p=0;p<h;p++)for(int r=0;r<rows;r++){CGFloat d=(p-r-top)/MAX(sigma*scale,.5);V[p*rows+r]=(float)(norm*exp(-.5*d*d));}
    NSMutableData *out=[NSMutableData dataWithLength:(NSUInteger)h*w*4]; float *cov=calloc((size_t)h*w,sizeof(float)); vDSP_mmul(V,1,H,1,cov,1,h,w,rows); uint8_t *b=out.mutableBytes; for(int i=0;i<h*w;i++)b[i*4+3]=(uint8_t)(MIN(MAX(cov[i]*opacity,0),1)*255+.5); free(cov);
    CGColorSpaceRef sp=CGColorSpaceCreateWithName(kCGColorSpaceSRGB); CGContextRef c=CGBitmapContextCreate(b,w,h,8,w*4,sp,kCGImageAlphaPremultipliedLast); CGImageRef im=c?CGBitmapContextCreateImage(c):nil; if(c)CGContextRelease(c);CGColorSpaceRelease(sp);return im;
}
@end
