#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>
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
static const void *NPGPlatterScanPendingKey = &NPGPlatterScanPendingKey;
static const void *NPGPlatterScanScheduleTimeKey = &NPGPlatterScanScheduleTimeKey;
static const void *NPGHostingScanTimeKey = &NPGHostingScanTimeKey;
static const CFTimeInterval NPGMaterialRescanInterval = 1.50;
static const CFTimeInterval NPGPlatterScanScheduleInterval = 1.00;
static IMP NPGOrigPlatterLayout;
static IMP NPGOrigPlatterDidMove;
static IMP NPGOrigMaterialLayout;
static IMP NPGOrigHostingLayout;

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

static void NPGFindLiveActivityContent(UIView *root, BOOL *hasCustomContent, BOOL *hasActivityContent) {
    if (root == nil || (*hasCustomContent && *hasActivityContent)) return;
    NSString *className = NSStringFromClass(root.class);
    if ([className isEqualToString:@"PLPlatterCustomContentView"]) *hasCustomContent = YES;
    if ([className isEqualToString:@"CSActivityItemContentView"]) *hasActivityContent = YES;
    if (*hasCustomContent && *hasActivityContent) return;
    for (UIView *child in root.subviews) {
        NPGFindLiveActivityContent(child, hasCustomContent, hasActivityContent);
        if (*hasCustomContent && *hasActivityContent) return;
    }
}

// One subtree pass finds both classes, preserving the same exact activity test.
static BOOL NPGContainsLiveActivityContent(UIView *platter) {
    BOOL hasCustomContent = NO, hasActivityContent = NO;
    NPGFindLiveActivityContent(platter, &hasCustomContent, &hasActivityContent);
    return hasCustomContent && hasActivityContent;
}

// Live Activities and media-player notifications use a supplementary-hosting
// path rather than NCNotificationShortLookView. Keep the exception tied to the
// same cell, hosting view, and both activity-content classes.
static BOOL NPGIsLiveActivityPlatter(UIView *platter) {
    if (!NPGHasClassInAncestors(platter, @"NCNotificationListCell") ||
        !NPGHasClassInAncestors(platter, @"NCNotificationListSupplementaryHostingView")) return NO;
    return NPGContainsLiveActivityContent(platter);
}

static BOOL NPGIsPotentialLiveActivityPlatter(UIView *platter) {
    return NPGHasClassInAncestors(platter, @"NCNotificationListCell") &&
           NPGHasClassInAncestors(platter, @"NCNotificationListSupplementaryHostingView");
}

static BOOL NPGIsShortLookNotificationPlatter(UIView *platter) {
    return NPGHasClassInAncestors(platter, @"NCNotificationListCell") &&
           NPGHasClassInAncestors(platter, @"NCNotificationShortLookView");
}

static BOOL NPGIsTargetPlatter(UIView *platter) {
    return NPGIsShortLookNotificationPlatter(platter) || NPGIsLiveActivityPlatter(platter);
}

static BOOL NPGIsTargetMaterial(UIView *view) {
    if (![NSStringFromClass(view.class) isEqualToString:@"MTMaterialView"]) return NO;
    UIView *platter = NPGAncestorWithClass(view, @"PLPlatterView");
    if (!platter) return NO;
    BOOL liveActivity = NPGIsLiveActivityPlatter(platter);
    if (!liveActivity && !NPGIsShortLookNotificationPlatter(platter)) return NO;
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
    if (!NSThread.isMainThread) return;
    if (CGRectIsEmpty(material.bounds)) { NPGRestoreMaterial(material); return; }
    UIView *parent = material.superview;
    if (parent == nil) { NPGRestoreMaterial(material); return; }
    NPGGlassPlatterView *overlay = objc_getAssociatedObject(material, NPGOverlayKey);
    if (overlay && overlay.superview == parent && material.hidden &&
        [objc_getAssociatedObject(material, NPGMaterialValidatedKey) boolValue]) {
        UIView *host = NPGAncestorWithClass(material, @"PLPlatterView");
        BOOL confirmedShortLook = host &&
            NPGHasClassInAncestors(host, @"NCNotificationShortLookView") &&
            NPGHasClassInAncestors(host, @"NCNotificationListCell");
        if (confirmedShortLook) {
            NSUInteger materialIndex = [parent.subviews indexOfObjectIdenticalTo:material];
            NSUInteger overlayIndex = [parent.subviews indexOfObjectIdenticalTo:overlay];
            if (materialIndex != NSNotFound && overlayIndex != NSNotFound && overlayIndex == materialIndex + 1) {
                CGRect frame = [host convertRect:host.bounds toView:parent];
                CGFloat radius = host.layer.cornerRadius;
                if (radius <= 0) radius = material.layer.cornerRadius;
                if (radius <= 0) radius = MIN(frame.size.width, frame.size.height) * 0.24;
                if (!CGRectEqualToRect(overlay.frame, frame)) overlay.frame = frame;
                if (fabs(overlay.glassCornerRadius - radius) > 0.01) overlay.glassCornerRadius = radius;
                return;
            }
        }
    }
    if (!NPGIsTargetMaterial(material)) {
        NPGRestoreMaterial(material);
        return;
    }
    if (overlay && overlay.superview != parent) {
        [overlay removeFromSuperview];
        objc_setAssociatedObject(material, NPGOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        overlay = nil;
    }
    if ([objc_getAssociatedObject(material, NPGInstallingKey) boolValue]) return;
    UIView *platterHost = NPGAncestorWithClass(material, @"PLPlatterView");
    CGRect overlayFrame = platterHost
        ? [platterHost convertRect:platterHost.bounds toView:parent]
        : [material convertRect:material.bounds toView:parent];
    CGFloat radius = platterHost.layer.cornerRadius;
    if (radius <= 0) radius = material.layer.cornerRadius;
    if (radius <= 0) radius = MIN(overlayFrame.size.width, overlayFrame.size.height) * 0.24;
    NSUInteger materialIndex = [parent.subviews indexOfObjectIdenticalTo:material];
    if (materialIndex == NSNotFound) materialIndex = 0;
    NSUInteger overlayIndex = MIN(materialIndex + 1, parent.subviews.count);
    NSUInteger currentOverlayIndex = overlay ? [parent.subviews indexOfObjectIdenticalTo:overlay] : NSNotFound;
    if (overlay != nil && overlay.superview == parent && material.hidden &&
        currentOverlayIndex == overlayIndex && CGRectEqualToRect(overlay.frame, overlayFrame) &&
        fabs(overlay.glassCornerRadius - radius) < 0.01) return;
    objc_setAssociatedObject(material, NPGInstallingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (platterHost == nil) {
        platterHost = NPGAncestorWithClass(material, @"PLPlatterView");
        if (platterHost == nil) platterHost = parent;
    }
    if (overlay == nil) {
        overlay = [[NPGGlassPlatterView alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(material, NPGOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (overlay.superview != nil && overlay.superview != parent) {
        [overlay removeFromSuperview];
    }
    if (overlay.superview != parent || [parent.subviews indexOfObjectIdenticalTo:overlay] != overlayIndex) {
        if (overlay.superview == parent) [overlay removeFromSuperview];
        materialIndex = [parent.subviews indexOfObjectIdenticalTo:material];
        if (materialIndex == NSNotFound) materialIndex = 0;
        overlayIndex = MIN(materialIndex + 1, parent.subviews.count);
        [parent insertSubview:overlay atIndex:overlayIndex];
    }
    objc_setAssociatedObject(material, NPGMaterialValidatedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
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

static void NPGVisitMaterials(UIView *root, BOOL forceScan) {
    if (!NSThread.isMainThread) return;
    NSHashTable<UIView *> *cache = objc_getAssociatedObject(root, NPGMaterialCacheKey);
    CFTimeInterval now = CACurrentMediaTime();
    CFTimeInterval lastScan = [objc_getAssociatedObject(root, NPGMaterialScanTimeKey) doubleValue];
    BOOL needsScan = forceScan || cache == nil || now - lastScan >= NPGMaterialRescanInterval;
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

static void NPGSchedulePlatterScans(UIView *platter) {
    CFTimeInterval now = CACurrentMediaTime();
    CFTimeInterval lastScheduled = [objc_getAssociatedObject(platter, NPGPlatterScanScheduleTimeKey) doubleValue];
    if (now - lastScheduled < NPGPlatterScanScheduleInterval ||
        [objc_getAssociatedObject(platter, NPGPlatterScanPendingKey) boolValue]) return;
    objc_setAssociatedObject(platter, NPGPlatterScanScheduleTimeKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    {
        objc_setAssociatedObject(platter, NPGPlatterScanPendingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UIView *weakPlatter = platter;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *strongPlatter = weakPlatter;
            if (!strongPlatter) return;
            if (strongPlatter.window && NPGIsPotentialLiveActivityPlatter(strongPlatter))
                NPGVisitMaterials(strongPlatter, YES);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.30 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIView *finalPlatter = weakPlatter;
                if (!finalPlatter) return;
                if (finalPlatter.window && NPGIsPotentialLiveActivityPlatter(finalPlatter))
                    NPGVisitMaterials(finalPlatter, YES);
                objc_setAssociatedObject(finalPlatter, NPGPlatterScanPendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            });
        });
    }
}

static void NPGRestorePlatterCache(UIView *platter) {
    NSHashTable<UIView *> *cache = objc_getAssociatedObject(platter, NPGMaterialCacheKey);
    for (UIView *material in cache.allObjects) NPGRestoreMaterial(material);
    [cache removeAllObjects];
    objc_setAssociatedObject(platter, NPGMaterialCacheKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(platter, NPGMaterialScanTimeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void NPGPlatterLayout(id self, SEL cmd) {
    if (NPGOrigPlatterLayout) ((void (*)(id, SEL))NPGOrigPlatterLayout)(self, cmd);
    UIView *platter = (UIView *)self;
    if (NPGIsTargetPlatter(platter)) NPGVisitMaterials(platter, NO);
    else if (NPGIsPotentialLiveActivityPlatter(platter)) NPGSchedulePlatterScans(platter);
}

static void NPGPlatterDidMove(id self, SEL cmd) {
    if (NPGOrigPlatterDidMove) ((void (*)(id, SEL))NPGOrigPlatterDidMove)(self, cmd);
    UIView *platter = (UIView *)self;
    if (NPGIsTargetPlatter(platter)) NPGVisitMaterials(platter, YES);
    else if (NPGHasClassInAncestors(platter, @"NCNotificationListCell")) {
        NPGVisitMaterials(platter, YES);
        if (NPGIsPotentialLiveActivityPlatter(platter)) NPGSchedulePlatterScans(platter);
    } else NPGRestorePlatterCache(platter);
}

static void NPGScanHostingTree(UIView *root) {
    if ([NSStringFromClass(root.class) isEqualToString:@"PLPlatterView"]) {
        UIView *platter = root;
        if (NPGIsTargetPlatter(platter)) NPGVisitMaterials(platter, NO);
        else NPGRestorePlatterCache(platter);
        if (NPGIsPotentialLiveActivityPlatter(platter)) NPGSchedulePlatterScans(platter);
    }
    for (UIView *child in root.subviews) NPGScanHostingTree(child);
}

static void NPGHostingLayout(id self, SEL cmd) {
    if (NPGOrigHostingLayout) ((void (*)(id, SEL))NPGOrigHostingLayout)(self, cmd);
    UIView *hosting = (UIView *)self;
    CFTimeInterval now = CACurrentMediaTime();
    CFTimeInterval last = [objc_getAssociatedObject(hosting, NPGHostingScanTimeKey) doubleValue];
    if (now - last < 0.20) return;
    objc_setAssociatedObject(hosting, NPGHostingScanTimeKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NPGScanHostingTree(hosting);
}

static void NPGMaterialLayout(id self, SEL cmd) {
    if (NPGOrigMaterialLayout) ((void (*)(id, SEL))NPGOrigMaterialLayout)(self, cmd);
    UIView *material = (UIView *)self;
    UIView *platter = NPGAncestorWithClass(material, @"PLPlatterView");
    if (!platter) return;
    // Existing overlays need geometry/z-order refresh. New candidates are
    // inspected only inside a confirmed notification platter.
    if (objc_getAssociatedObject(material, NPGOverlayKey) || NPGIsTargetPlatter(platter))
        NPGUpdateMaterial(material);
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
        static BOOL actionsInstalled = NO;
        if (!actionsInstalled) {
            actionsInstalled = YES;
            NPGInstallActionGlassHooks();
        }
        static BOOL platterLayoutInstalled = NO;
        static BOOL platterDidMoveInstalled = NO;
        static BOOL hostingLayoutInstalled = NO;
        static BOOL materialLayoutInstalled = NO;
        Class platterClass = objc_getClass("PLPlatterView");
        if (platterClass != Nil) {
            if (!platterLayoutInstalled)
                platterLayoutInstalled = NPGInstallMethod(platterClass, @selector(layoutSubviews), (IMP)NPGPlatterLayout, &NPGOrigPlatterLayout);
            if (!platterDidMoveInstalled)
                platterDidMoveInstalled = NPGInstallMethod(platterClass, @selector(didMoveToWindow), (IMP)NPGPlatterDidMove, &NPGOrigPlatterDidMove);
        }
        Class hostingClass = objc_getClass("NCNotificationListSupplementaryHostingView");
        if (hostingClass != Nil && !hostingLayoutInstalled)
            hostingLayoutInstalled = NPGInstallMethod(hostingClass, @selector(layoutSubviews), (IMP)NPGHostingLayout, &NPGOrigHostingLayout);
        Class materialClass = objc_getClass("MTMaterialView");
        if (materialClass != Nil && !materialLayoutInstalled)
            materialLayoutInstalled = NPGInstallMethod(materialClass, @selector(layoutSubviews), (IMP)NPGMaterialLayout, &NPGOrigMaterialLayout);
    }
}
