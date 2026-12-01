#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <math.h>
#import <string.h>
#import "NPGActionGlass.h"
#import "NPGGlassPlatterView.h"

// Only replace the named background view of known notification controls. The
// original material, labels, glyphs, and event targets remain in their hierarchy.
typedef NS_ENUM(NSUInteger, NPGActionKind) {
    NPGActionNone, NPGActionSwipe, NPGActionToggle, NPGActionClearAll
};

@interface NPGActionGlassState : NSObject
@property(nonatomic,weak) UIView *material;
@property(nonatomic,strong) CALayer *originalMask;
@property(nonatomic,strong) CALayer *transparentMask;
@property(nonatomic,strong) NPGGlassPlatterView *glass;
@property(nonatomic) NPGActionKind kind;
@property(nonatomic) CGFloat cachedCornerRadius;
@property(nonatomic) BOOL fastPathValid;
@property(nonatomic) BOOL updating;
@end
@implementation NPGActionGlassState
@end

static const void *NPGActionGlassKey = &NPGActionGlassKey;

static BOOL NPGActionIsClass(UIView *view, const char *name) {
    return view != nil && strcmp(class_getName(object_getClass(view)), name) == 0;
}

static UIView *NPGActionAncestor(UIView *view, const char *name) {
    for (UIView *node = view.superview; node != nil; node = node.superview)
        if (NPGActionIsClass(node, name)) return node;
    return nil;
}

static UIView *NPGActionReadView(UIView *view, const char *name) {
    if (!view) return nil;
    SEL sel = sel_registerName(name);
    Method method = class_getInstanceMethod(object_getClass(view), sel);
    if (!method || method_getNumberOfArguments(method) != 2) return nil;
    char result[16] = {0};
    method_getReturnType(method, result, sizeof(result));
    if (result[0] != '@') return nil;
    id value = ((id (*)(id, SEL))objc_msgSend)(view, sel);
    return [value isKindOfClass:UIView.class] ? value : nil;
}

static UIView *NPGActionReadIvarView(UIView *view, const char *name) {
    if (!view || !name) return nil;
    Ivar ivar = class_getInstanceVariable(object_getClass(view), name);
    if (!ivar) return nil;
    const char *encoding = ivar_getTypeEncoding(ivar);
    if (!encoding || encoding[0] != '@') return nil;
    id value = object_getIvar(view, ivar);
    return [value isKindOfClass:UIView.class] ? value : nil;
}

static UIView *NPGActionDirectMaterialView(UIView *control) {
    UIView *match = nil;
    for (UIView *child in control.subviews) {
        if (!NPGActionIsClass(child, "MTMaterialView")) continue;
        if (match != nil) return nil; // Ambiguous layout: leave native controls untouched.
        match = child;
    }
    return match;
}

static BOOL NPGActionContainsForegroundGraphic(UIView *view) {
    for (UIView *child in view.subviews) {
        if ([child isKindOfClass:UILabel.class] || [child isKindOfClass:UIImageView.class] ||
            [child isKindOfClass:UIButton.class]) return YES;
        if (NPGActionContainsForegroundGraphic(child)) return YES;
    }
    return NO;
}

static CGFloat NPGActionReadRadius(UIView *view, const char *name) {
    SEL sel = sel_registerName(name);
    Method method = class_getInstanceMethod(object_getClass(view), sel);
    if (!method || method_getNumberOfArguments(method) != 2) return 0;
    char result[16] = {0};
    method_getReturnType(method, result, sizeof(result));
    if (strcmp(result, @encode(CGFloat)) != 0) return 0;
    return ((CGFloat (*)(id, SEL))objc_msgSend)(view, sel);
}

static NPGActionKind NPGActionKindForControl(UIView *control) {
    if (NPGActionIsClass(control, "PLPlatterActionButton")) {
        UIView *buttons = NPGActionAncestor(control, "PLPlatterActionButtonsView");
        UIView *presenter = NPGActionAncestor(buttons, "PLActionButtonsPresentingView");
        return NPGActionAncestor(presenter, "NCNotificationListCell") ? NPGActionSwipe : NPGActionNone;
    }
    if (NPGActionIsClass(control, "NCClickInteractionPresentedControl")) {
        return [control.accessibilityIdentifier isEqualToString:@"clear-all-button"] ? NPGActionClearAll : NPGActionNone;
    }
    if (NPGActionIsClass(control, "NCToggleControl")) {
        UIView *pair = NPGActionAncestor(control, "NCToggleControlPair");
        UIView *group = NPGActionAncestor(pair, "NCNotificationListCoalescingControlsView");
        if (NPGActionAncestor(group, "NCNotificationListView")) return NPGActionToggle;
        UIView *section = NPGActionAncestor(control, "NCNotificationListSectionHeaderView");
        // Section-header controls are kept as private ivars on iOS 17.x;
        // neither is guaranteed to have a public Objective-C getter.
        if (section) {
            UIView *clear = NPGActionReadView(section, "clearButton");
            if (!clear) clear = NPGActionReadIvarView(section, "_clearButton");
            UIView *collapse = NPGActionReadView(section, "collapseButton");
            if (!collapse) collapse = NPGActionReadIvarView(section, "_collapseButton");
            if (clear == control || collapse == control) return NPGActionToggle;
        }
    }
    return NPGActionNone;
}

static UIView *NPGActionBackground(UIView *control, NPGActionKind kind) {
    if (kind == NPGActionNone) return nil;
    UIView *material = NPGActionReadView(control, kind == NPGActionSwipe ? "backgroundView" : "backgroundMaterialView");
    if (material == nil && kind != NPGActionSwipe) material = NPGActionReadView(control, "_backgroundMaterialView");
    // In the observed iOS 17.2.1 NCToggleControl tree, the MTMaterialView is
    // a direct child even though the private background getter is unavailable.
    if (kind == NPGActionToggle &&
        (!NPGActionIsClass(material, "MTMaterialView") || material.superview != control))
        material = NPGActionDirectMaterialView(control);
    if (!NPGActionIsClass(material, "MTMaterialView") || material.superview != control) return nil;

    UIView *foreground = NPGActionReadView(control, kind == NPGActionClearAll ? "presentedView" : "titleLabel");
    if (foreground == nil && kind == NPGActionClearAll) foreground = NPGActionReadView(control, "_presentedView");
    UIView *glyph = kind == NPGActionToggle ? NPGActionReadView(control, "glyphView") : nil;
    if (foreground == material || [foreground isDescendantOfView:material] ||
        glyph == material || [glyph isDescendantOfView:material]) return nil;
    if (kind == NPGActionToggle) {
        // The observed NCToggleControl contains a plain UIView inside its
        // direct MTMaterialView, while its UIImageView glyph is a sibling.
        // Don't reject a valid material merely because it has that wrapper.
        if (NPGActionContainsForegroundGraphic(material)) return nil;
    } else if (foreground == nil && glyph == nil && material.subviews.count != 0) {
        return nil;
    }
    return material;
}

static void NPGActionDetach(NPGActionGlassState *state) {
    state.fastPathValid = NO;
    state.kind = NPGActionNone;
    state.cachedCornerRadius = 0;
    CALayer *layer = state.material.layer;
    if (state.transparentMask && layer.mask == state.transparentMask) layer.mask = state.originalMask;
    [state.glass removeFromSuperview];
    state.glass = nil;
    state.material = nil;
    state.originalMask = nil;
    state.transparentMask = nil;
}

static BOOL NPGUpdateActionGlassFast(UIView *control, NPGActionGlassState *state) {
    if (!state || state.updating || state.kind != NPGActionSwipe || !state.material || !state.glass ||
        state.material.superview != control || !state.material.hidden || state.glass.superview != control ||
        !control.window || !NPGActionIsClass(control, "PLPlatterActionButton")) return NO;
    if (!state.fastPathValid) return NO;
    UIView *material = state.material;
    NPGGlassPlatterView *glass = state.glass;
    CGRect bounds = material.bounds;
    CGFloat w = CGRectGetWidth(bounds), h = CGRectGetHeight(bounds);
    if (!isfinite(w) || !isfinite(h) || w <= 2 || h <= 2) return NO;
    CGFloat radius = state.cachedCornerRadius;
    if (!(radius > 0 && isfinite(radius))) return NO;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (fabs(glass.glassCornerRadius - radius) > 0.001) glass.glassCornerRadius = radius;
    CGRect glassBounds = CGRectMake(0, 0, w, h);
    if (!CGRectEqualToRect(glass.bounds, glassBounds)) glass.bounds = glassBounds;
    if (!CGPointEqualToPoint(glass.center, material.center)) glass.center = material.center;
    if (!CGAffineTransformEqualToTransform(glass.transform, material.transform)) glass.transform = material.transform;
    if (glass.hidden != material.hidden) glass.hidden = material.hidden;
    if (fabs(glass.alpha - material.alpha) > 0.001) glass.alpha = material.alpha;
    if (glass.layer.zPosition != material.layer.zPosition) glass.layer.zPosition = material.layer.zPosition;
    BOOL maskMatches = material.layer.mask == state.transparentMask;
    [CATransaction commit];
    return maskMatches;
}

static void NPGUpdateActionGlass(UIView *control) {
    if (!NSThread.isMainThread) return;
    NPGActionGlassState *state = objc_getAssociatedObject(control, NPGActionGlassKey);
    if (NPGUpdateActionGlassFast(control, state)) return;
    if (state.updating) return;
    NPGActionKind kind = control.window ? NPGActionKindForControl(control) : NPGActionNone;
    UIView *material = NPGActionBackground(control, kind);
    CGRect bounds = material != nil ? material.bounds : CGRectZero;
    CGFloat w = CGRectGetWidth(bounds), h = CGRectGetHeight(bounds);
    if (!isfinite(w) || !isfinite(h) || w <= 2 || h <= 2) material = nil;
    if (material == nil && state == nil) return;
    if (state == nil) {
        state = [NPGActionGlassState new];
        objc_setAssociatedObject(control, NPGActionGlassKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    state.updating = YES;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (state.material != material || material == nil) NPGActionDetach(state);
    if (material != nil) {
        state.material = material;
        state.kind = kind;
        if (!state.glass) {
            state.glass = [[NPGGlassPlatterView alloc] initWithFrame:CGRectZero];
            state.glass.userInteractionEnabled = NO;
            state.glass.accessibilityElementsHidden = YES;
            state.transparentMask = [CALayer layer]; // No visible pixels; keep the system view and its layout state.
        }
        NPGGlassPlatterView *glass = state.glass;
        CGFloat shortSide = MIN(w, h);
        CGFloat radius = material.layer.cornerRadius;
        if (!(radius > 0 && isfinite(radius)) && kind != NPGActionClearAll)
            radius = NPGActionReadRadius(control, kind == NPGActionSwipe ? "cornerRadius" : "_cornerRadius");
        if (!(radius > 0 && isfinite(radius))) radius = control.layer.cornerRadius;
        if (!(radius > 0 && isfinite(radius))) radius = shortSide * (kind == NPGActionToggle ? 0.5 : 0.24);
        radius = MIN(radius, shortSide * 0.5);
        state.cachedCornerRadius = radius;
        if (fabs(glass.glassCornerRadius - radius) > 0.001) glass.glassCornerRadius = radius;
        CGRect glassBounds = CGRectMake(0, 0, w, h);
        if (!CGRectEqualToRect(glass.bounds, glassBounds)) glass.bounds = glassBounds;
        if (!CGPointEqualToPoint(glass.center, material.center)) glass.center = material.center;
        if (!CGAffineTransformEqualToTransform(glass.transform, material.transform)) glass.transform = material.transform;
        if (glass.hidden != material.hidden) glass.hidden = material.hidden;
        if (fabs(glass.alpha - material.alpha) > 0.001) glass.alpha = material.alpha;
        if (glass.layer.zPosition != material.layer.zPosition) glass.layer.zPosition = material.layer.zPosition;
        NSArray<UIView *> *siblings = control.subviews;
        NSUInteger nativeIndex = [siblings indexOfObjectIdenticalTo:material];
        NSUInteger glassIndex = [siblings indexOfObjectIdenticalTo:glass];
        if (nativeIndex != NSNotFound && (glassIndex == NSNotFound || glassIndex + 1 != nativeIndex))
            [control insertSubview:glass belowSubview:material];
        if (glass.superview == control && material.layer.mask != state.transparentMask) {
            state.originalMask = material.layer.mask;
            material.layer.mask = state.transparentMask;
        }
        if (kind == NPGActionSwipe && glass.superview == control &&
            state.material.superview == control && material.hidden &&
            material.layer.mask == state.transparentMask) state.fastPathValid = YES;
    }
    [CATransaction commit];
    state.updating = NO;
}

static void NPGActionAfterMove(UIView *control) {
    if (!NSThread.isMainThread) return;
    NPGActionGlassState *state = objc_getAssociatedObject(control, NPGActionGlassKey);
    state.fastPathValid = NO; // Revalidate notification ancestry after reuse/reparenting.
    // Don't insert subviews during UIKit's window-attachment traversal.
    if (control.window) [control setNeedsLayout];
    else NPGUpdateActionGlass(control);
}

#define NPG_DEFINE_ACTION_HOOKS(prefix) \
    static IMP prefix##OriginalLayout, prefix##OriginalMove; \
    static void prefix##Layout(id self, SEL cmd) { \
        ((void (*)(id, SEL))prefix##OriginalLayout)(self, cmd); \
        NPGUpdateActionGlass(self); \
    } \
    static void prefix##Move(id self, SEL cmd) { \
        ((void (*)(id, SEL))prefix##OriginalMove)(self, cmd); \
        NPGActionAfterMove(self); \
    }
NPG_DEFINE_ACTION_HOOKS(NPGSwipe)
NPG_DEFINE_ACTION_HOOKS(NPGToggle)
NPG_DEFINE_ACTION_HOOKS(NPGClearAll)
#undef NPG_DEFINE_ACTION_HOOKS

static void NPGActionInstallMethod(Class cls, SEL selector, IMP replacement, IMP *original) {
    if (*original) return; // Never save our own replacement when installation is retried.
    Method method = class_getInstanceMethod(cls, selector);
    if (!method || method_getNumberOfArguments(method) != 2) return;
    char result[8] = {0}, receiver[8] = {0}, action[8] = {0};
    method_getReturnType(method, result, sizeof(result));
    method_getArgumentType(method, 0, receiver, sizeof(receiver));
    method_getArgumentType(method, 1, action, sizeof(action));
    if (strcmp(result, "v") || strcmp(receiver, "@") || strcmp(action, ":")) return;
    IMP prior = method_getImplementation(method);
    const char *types = method_getTypeEncoding(method);
    if (!prior || prior == replacement || !types) return;
    *original = prior;
    // If inherited, install a class-local override without mutating UIControl.
    if (!class_addMethod(cls, selector, replacement, types)) *original = method_setImplementation(method, replacement);
}

static void NPGActionInstallAvailable(unsigned retries) {
    const struct {
        const char *name;
        IMP layout, move;
        IMP *originalLayout, *originalMove;
    } hooks[] = {
        {"PLPlatterActionButton", (IMP)NPGSwipeLayout, (IMP)NPGSwipeMove, &NPGSwipeOriginalLayout, &NPGSwipeOriginalMove},
        {"NCToggleControl", (IMP)NPGToggleLayout, (IMP)NPGToggleMove, &NPGToggleOriginalLayout, &NPGToggleOriginalMove},
        {"NCClickInteractionPresentedControl", (IMP)NPGClearAllLayout, (IMP)NPGClearAllMove, &NPGClearAllOriginalLayout, &NPGClearAllOriginalMove},
    };
    BOOL missing = NO;
    for (NSUInteger i = 0; i < sizeof(hooks) / sizeof(hooks[0]); ++i) {
        Class cls = objc_lookUpClass(hooks[i].name);
        if (cls == Nil) { missing = YES; continue; }
        if (![cls isSubclassOfClass:UIControl.class]) continue;
        NPGActionInstallMethod(cls, @selector(layoutSubviews), hooks[i].layout, hooks[i].originalLayout);
        NPGActionInstallMethod(cls, @selector(didMoveToWindow), hooks[i].move, hooks[i].originalMove);
    }
    if (missing && retries) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            NPGActionInstallAvailable(retries - 1);
        });
    }
}

void NPGInstallActionGlassHooks(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (NSThread.isMainThread) NPGActionInstallAvailable(12);
        else dispatch_async(dispatch_get_main_queue(), ^{ NPGActionInstallAvailable(12); });
    });
}
