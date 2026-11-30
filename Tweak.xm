#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import "NPGGlassPlatterView.h"

// Prototype scoped to the hierarchy observed on iOS 17.2.1:
// NCNotificationListCell -> ... -> NCNotificationShortLookView -> PLPlatterView
// -> MTMaterialView whose MTMaterialLayer recipe is the notification platters group.
static const void *NPGOverlayKey = &NPGOverlayKey;
static const void *NPGInstallingKey = &NPGInstallingKey;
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

static BOOL NPGIsTargetMaterial(UIView *view) {
    if (![NSStringFromClass(view.class) isEqualToString:@"MTMaterialView"]) return NO;
    if (!NPGHasClassInAncestors(view, @"PLPlatterView")) return NO;
    if (!NPGHasClassInAncestors(view, @"NCNotificationShortLookView")) return NO;
    if (!NPGHasClassInAncestors(view, @"NCNotificationListCell")) return NO;
    NSString *description = nil;
    @try { description = [view.layer description]; }
    @catch (__unused NSException *exception) { return NO; }
    return [description containsString:@"MTMaterialLayer"] &&
           [description containsString:@"NCNotification"] &&
           [description containsString:@"platters"];
}

static void NPGRestoreMaterial(UIView *material) {
    UIView *overlay = objc_getAssociatedObject(material, NPGOverlayKey);
    if (overlay == nil) return;
    [overlay removeFromSuperview];
    objc_setAssociatedObject(material, NPGOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    material.hidden = NO;
}

static void NPGUpdateMaterial(UIView *material) {
    NPGGlassPlatterView *oldOverlay = objc_getAssociatedObject(material, NPGOverlayKey);
    if (!NSThread.isMainThread || CGRectIsEmpty(material.bounds)) return;
    if (!NPGIsTargetMaterial(material) || material.superview == nil) {
        NPGRestoreMaterial(material);
        return;
    }
    if ([objc_getAssociatedObject(material, NPGInstallingKey) boolValue]) return;
    objc_setAssociatedObject(material, NPGInstallingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    UIView *parent = material.superview;
    UIView *platterHost = NPGAncestorWithClass(material, @"PLPlatterView");
    if (platterHost == nil) platterHost = parent;
    NPGGlassPlatterView *overlay = oldOverlay;
    NSUInteger materialIndex = [parent.subviews indexOfObjectIdenticalTo:material];
    if (materialIndex == NSNotFound) materialIndex = 0;
    NSUInteger overlayIndex = MIN(materialIndex + 1, parent.subviews.count);
    if (overlay == nil || overlay.superview != parent) {
        [overlay removeFromSuperview];
        overlay = [[NPGGlassPlatterView alloc] initWithFrame:CGRectZero];
        [parent insertSubview:overlay atIndex:overlayIndex];
        objc_setAssociatedObject(material, NPGOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if ([parent.subviews indexOfObjectIdenticalTo:overlay] != overlayIndex) {
        [parent insertSubview:overlay atIndex:overlayIndex];
    }

    // Keep the native material visible underneath; the opacity slider reveals
    // this blurred base instead of exposing an unblurred wallpaper.
    overlay.frame = [material convertRect:material.bounds toView:parent];
    CGFloat originalRadius = material.layer.cornerRadius;
    if (originalRadius <= 0) originalRadius = platterHost.layer.cornerRadius;
    if (originalRadius <= 0) originalRadius = MIN(material.bounds.size.width, material.bounds.size.height) * 0.24;
    overlay.glassCornerRadius = originalRadius;

    material.hidden = NO;
    objc_setAssociatedObject(material, NPGInstallingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void NPGVisitMaterials(UIView *root) {
    for (UIView *child in [root.subviews copy]) {
        if ([NSStringFromClass(child.class) isEqualToString:@"MTMaterialView"]) {
            NPGUpdateMaterial(child);
        } else if (![child isKindOfClass:UIVisualEffectView.class]) {
            NPGVisitMaterials(child);
        }
    }
}

static void NPGPlatterLayout(id self, SEL cmd) {
    if (NPGOrigPlatterLayout) ((void (*)(id, SEL))NPGOrigPlatterLayout)(self, cmd);
    UIView *platter = (UIView *)self;
    if (NPGHasClassInAncestors(platter, @"NCNotificationShortLookView") &&
        NPGHasClassInAncestors(platter, @"NCNotificationListCell")) NPGVisitMaterials(platter);
}

static void NPGPlatterDidMove(id self, SEL cmd) {
    if (NPGOrigPlatterDidMove) ((void (*)(id, SEL))NPGOrigPlatterDidMove)(self, cmd);
    UIView *platter = (UIView *)self;
    if (NPGHasClassInAncestors(platter, @"NCNotificationShortLookView") &&
        NPGHasClassInAncestors(platter, @"NCNotificationListCell")) NPGVisitMaterials(platter);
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
        static BOOL installed = NO;
        if (installed) return;
        Class platterClass = objc_getClass("PLPlatterView");
        if (platterClass == Nil) return;
        installed = YES;
        NPGInstallMethod(platterClass, @selector(layoutSubviews), (IMP)NPGPlatterLayout, &NPGOrigPlatterLayout);
        NPGInstallMethod(platterClass, @selector(didMoveToWindow), (IMP)NPGPlatterDidMove, &NPGOrigPlatterDidMove);
    }
}
