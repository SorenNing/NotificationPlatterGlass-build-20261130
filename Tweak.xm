#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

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
    UIVisualEffectView *overlay = objc_getAssociatedObject(material, NPGOverlayKey);
    if (overlay == nil) return;
    [overlay removeFromSuperview];
    objc_setAssociatedObject(material, NPGOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    material.hidden = NO;
}

static void NPGUpdateMaterial(UIView *material) {
    UIVisualEffectView *oldOverlay = objc_getAssociatedObject(material, NPGOverlayKey);
    if (!NSThread.isMainThread || CGRectIsEmpty(material.bounds)) return;
    if (!NPGIsTargetMaterial(material) || material.superview == nil) {
        NPGRestoreMaterial(material);
        return;
    }
    if ([objc_getAssociatedObject(material, NPGInstallingKey) boolValue]) return;
    objc_setAssociatedObject(material, NPGInstallingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    UIView *parent = material.superview;
    UIVisualEffectView *overlay = oldOverlay;
    if (overlay == nil || overlay.superview != parent) {
        [overlay removeFromSuperview];
        overlay = [[UIVisualEffectView alloc] initWithEffect:
                   [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterialLight]];
        overlay.userInteractionEnabled = NO;
        overlay.clipsToBounds = YES;
        overlay.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
        NSUInteger index = [parent.subviews indexOfObjectIdenticalTo:material];
        if (index == NSNotFound) index = 0;
        [parent insertSubview:overlay atIndex:index];
        objc_setAssociatedObject(material, NPGOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    overlay.frame = [material convertRect:material.bounds toView:parent];
    CGFloat radius = material.layer.cornerRadius;
    if (radius <= 0) radius = MIN(material.bounds.size.width, material.bounds.size.height) * 0.24;
    overlay.layer.cornerRadius = radius;
    overlay.layer.cornerCurve = kCACornerCurveContinuous;
    overlay.layer.masksToBounds = YES;
    overlay.layer.borderWidth = 1.0 / MAX(material.traitCollection.displayScale, 1.0);
    BOOL dark = material.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    overlay.layer.borderColor = [UIColor colorWithWhite:(dark ? 0.70 : 1.0)
                                                    alpha:(dark ? 0.14 : 0.55)].CGColor;
    CGFloat tintAlpha = UIAccessibilityIsReduceTransparencyEnabled() ? 1.0 : (dark ? 0.76 : 0.22);
    overlay.contentView.backgroundColor = [UIColor colorWithWhite:(dark ? 0.04 : 1.0) alpha:tintAlpha];

    material.hidden = YES;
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
