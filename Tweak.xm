#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import "NPGGlassPlatterView.h"
#import "NPGActionGlass.h"

// Notification-list glass targets are limited to two observed iOS 17.2.1 paths:
// (1) NCNotificationListCell -> NCNotificationShortLookView -> PLPlatterView;
// (2) NCNotificationListCell -> NCNotificationListSupplementaryHostingView ->
//     PLPlatterView containing PLPlatterCustomContentView/CSActivityItemContentView.

static const void *NPGOverlayKey = &NPGOverlayKey;
static const void *NPGInstallingKey = &NPGInstallingKey;
static const void *NPGMaterialCacheKey = &NPGMaterialCacheKey;
static const void *NPGMaterialScanTimeKey = &NPGMaterialScanTimeKey;
static const void *NPGMaterialValidatedKey = &NPGMaterialValidatedKey;
static const CFTimeInterval NPGMaterialRescanInterval = 1.50;
static IMP NPGOrigPlatterLayout;
static IMP NPGOrigPlatterDidMove;

static BOOL NPGHasClassInAncestors(UIView *view, NSString *name) {
    for (UIView *node = view.superview; node != nil; node = node.superview) {
        if ([NSStringFromClass(node.class) isEqualToString:name]) return YES;
    }
    return NO;
}

static UIView *NPGAncestorWithClass(UIView *view, NSString *name) {
    for (UIView *node = view.superview; node != nil; node = node.superview) {
        if ([NSStringFromClass(node.class) isEqualToString:name]) return node;
    }
    return nil;
}

static BOOL NPGContainsClassInSubtree(UIView *root, NSString *name) {
    if ([NSStringFromClass(root.class) isEqualToString:name]) return YES;
    for (UIView *child in root.subviews)
        if (NPGContainsClassInSubtree(child, name)) return YES;
    return NO;
}

// Live Activities and media-player notifications use a supplementary-hosting
// path rather than NCNotificationShortLookView. Keep this exception tied to
// both the notification-list cell and the specific activity content classes.
static BOOL NPGIsLiveActivityPlatter(UIView *platter) {
    if (!NPGHasClassInAncestors(platter, @"NCNotificationListCell") ||
        !NPGHasClassInAncestors(platter, @"NCNotificationListSupplementaryHostingView")) return NO;
    return NPGContainsClassInSubtree(platter, @"PLPlatterCustomContentView") &&
           NPGContainsClassInSubtree(platter, @"CSActivityItemContentView");
}

static BOOL NPGIsTargetPlatter(UIView *platter) {
    if (!NPGHasClassInAncestors(platter, @"NCNotificationListCell")) return NO;
    return NPGHasClassInAncestors(platter, @"NCNotificationShortLookView") ||
           NPGIsLiveActivityPlatter(platter);
}

static BOOL NPGIsTargetMaterial(UIView *view) {
    if (![NSStringFromClass(view.class) isEqualToString:@"MTMaterialView"]) return NO;
    UIView *platter = NPGAncestorWithClass(view, @"PLPlatterView");
    if (!platter || !NPGIsTargetPlatter(platter)) return NO;
    BOOL liveActivity = NPGIsLiveActivityPlatter(platter);
    NSString *description = nil;
    @try { description = [view.layer description]; }
    @catch (__unused NSException *exception) { return NO; }
    if (![description containsString:@"MTMaterialLayer"]) return NO;
    // In the supplied Live Activity tree, the full-card material is a direct
    // PLPlatterView child; inner activity materials must remain untouched.
    if (liveActivity) return view.superview == platter;
    return [description containsString:@"NCNotification"] &&
           [description containsString:@"platters"];
}

static void NPGRestoreMaterial(UIView *material) {
    UIView *overlay = objc_getAssociatedObject(material, NPGOverlayKey);
    if (overlay == nil) return;
    [overlay removeFromSuperview];
    objc_setAssociatedObject(material, NPGOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(material, NPGMaterialValidatedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    material.hidden = NO;
}

static void NPGUpdateMaterial(UIView *material) {
    if (!NSThread.isMainThread || CGRectIsEmpty(material.bounds)) return;
    if (![objc_getAssociatedObject(material, NPGMaterialValidatedKey) boolValue] && !NPGIsTargetMaterial(material)) {
        NPGRestoreMaterial(material);
        return;
    }
    UIView *parent = material.superview;
    if (parent == nil) { NPGRestoreMaterial(material); return; }
    NPGGlassPlatterView *overlay = objc_getAssociatedObject(material, NPGOverlayKey);
    if ([objc_getAssociatedObject(material, NPGInstallingKey) boolValue]) return;
    CGRect overlayFrame = [material convertRect:material.bounds toView:parent];
    CGFloat radius = material.layer.cornerRadius;
    UIView *platterHost = nil;
    if (radius <= 0) {
        platterHost = NPGAncestorWithClass(material, @"PLPlatterView");
        if (platterHost == nil) platterHost = parent;
        radius = platterHost.layer.cornerRadius;
    }
    if (radius <= 0) radius = MIN(material.bounds.size.width, material.bounds.size.height) * 0.24;
    if (overlay != nil && overlay.superview == parent && material.hidden &&
        CGRectEqualToRect(overlay.frame, overlayFrame) && fabs(overlay.glassCornerRadius - radius) < 0.01) return;
    objc_setAssociatedObject(material, NPGInstallingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (platterHost == nil) {
        platterHost = NPGAncestorWithClass(material, @"PLPlatterView");
        if (platterHost == nil) platterHost = parent;
    }
    NSUInteger materialIndex = [parent.subviews indexOfObjectIdenticalTo:material];
    if (materialIndex == NSNotFound) materialIndex = 0;
    NSUInteger overlayIndex = MIN(materialIndex + 1, parent.subviews.count);
    if (overlay == nil || overlay.superview != parent) {
        overlay = [[NPGGlassPlatterView alloc] initWithFrame:CGRectZero];
        [parent insertSubview:overlay atIndex:overlayIndex];
        objc_setAssociatedObject(material, NPGOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(material, NPGMaterialValidatedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if ([parent.subviews indexOfObjectIdenticalTo:overlay] != overlayIndex) {
        [parent insertSubview:overlay atIndex:overlayIndex];
    }
    if (!CGRectEqualToRect(overlay.frame, overlayFrame)) overlay.frame = overlayFrame;
    if (fabs(overlay.glassCornerRadius - radius) > 0.01) overlay.glassCornerRadius = radius;
    if (!material.hidden) material.hidden = YES;
    objc_setAssociatedObject(material, NPGInstallingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void NPGCollectMaterials(UIView *root, NSHashTable<UIView *> *materials) {
    for (UIView *child in root.subviews) {
        if ([NSStringFromClass(child.class) isEqualToString:@"MTMaterialView"]) {
            [materials addObject:child];
        } else if (![child isKindOfClass:UIVisualEffectView.class]) {
            NPGCollectMaterials(child, materials);
        }
    }
}

static void NPGVisitMaterials(UIView *root) {
    if (!NSThread.isMainThread) return;
    NSHashTable<UIView *> *cache = objc_getAssociatedObject(root, NPGMaterialCacheKey);
    CFTimeInterval now = CACurrentMediaTime();
    CFTimeInterval lastScan = [objc_getAssociatedObject(root, NPGMaterialScanTimeKey) doubleValue];
    BOOL needsScan = cache == nil || now - lastScan >= NPGMaterialRescanInterval;
    if (needsScan) {
        if (cache == nil) cache = [NSHashTable weakObjectsHashTable];
        for (UIView *material in cache.allObjects)
            objc_setAssociatedObject(material, NPGMaterialValidatedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        NPGCollectMaterials(root, cache);
        objc_setAssociatedObject(root, NPGMaterialCacheKey, cache, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(root, NPGMaterialScanTimeKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (UIView *material in cache.allObjects) {
        if (material.superview == nil || ![material isDescendantOfView:root]) {
            NPGRestoreMaterial(material);
            [cache removeObject:material];
            continue;
        }
        NPGUpdateMaterial(material);
    }
}

static void NPGPlatterLayout(id self, SEL cmd) {
    if (NPGOrigPlatterLayout) ((void (*)(id, SEL))NPGOrigPlatterLayout)(self, cmd);
    UIView *platter = (UIView *)self;
    if (NPGIsTargetPlatter(platter)) NPGVisitMaterials(platter);
}

static void NPGPlatterDidMove(id self, SEL cmd) {
    if (NPGOrigPlatterDidMove) ((void (*)(id, SEL))NPGOrigPlatterDidMove)(self, cmd);
    UIView *platter = (UIView *)self;
    if (NPGIsTargetPlatter(platter)) NPGVisitMaterials(platter);
}

static BOOL NPGInstallMethod(Class cls, SEL selector, IMP replacement, IMP *original) {
    Method method = class_getInstanceMethod(cls, selector);
    if (method == NULL) return NO;
    const char *types = method_getTypeEncoding(method);
    IMP inherited = method_getImplementation(method);
    if (class_addMethod(cls, selector, replacement, types)) {
        *original = inherited;
        return YES;
    }
    Method own = class_getInstanceMethod(cls, selector);
    if (own == NULL) return NO;
    *original = method_setImplementation(own, replacement);
    return *original != replacement;
}

__attribute__((constructor)) static void NPGInit(void) {
    @autoreleasepool {
        NPGInstallActionGlassHooks();
        static BOOL installed = NO;
        if (installed) return;
        Class platterClass = objc_getClass("PLPlatterView");
        if (platterClass == Nil) return;
        installed = YES;
        NPGInstallMethod(platterClass, @selector(layoutSubviews), (IMP)NPGPlatterLayout, &NPGOrigPlatterLayout);
        NPGInstallMethod(platterClass, @selector(didMoveToWindow), (IMP)NPGPlatterDidMove, &NPGOrigPlatterDidMove);
    }
}
