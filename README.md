# NotificationPlatterGlass 0.1.6

SpringBoard notification-card experiment for iOS 17.2.1, based on the supplied runtime hierarchy and the independently extracted `GlassPlatterView` from 27TabBar 0.2.50.

## Implemented material

`NPGGlassPlatterView` no longer contains a system blur/material view. The card center is transparent; only its antialiased rasterized rim shade, `plusL` rim glow and vDSP raster shadow are drawn. The card's original system material is hidden by the hook, so this build intentionally leaves the center without a replacement fill.

The target gate requires all of: `MTMaterialView`, the `MTMaterialLayer` description with the `NCNotification…platters` marker, and the `NCNotificationListCell` → `NCNotificationShortLookView` → `PLPlatterView` ancestor chain. Only that card's system material view is hidden and replaced; notification content and controls remain system-owned. No notification icons, payload, actions, banner animation, or global `MTMaterialView` instances are hooked.

## Limits

This is an experimental static port. The notification card uses rounded-rectangle geometry rather than the standalone bottom bar's capsule, and is clipped by SpringBoard's existing card hierarchy. The exact live layer group is checked through the runtime layer description observed in the supplied iOS 17.2.1 inspector. Device validation is still required for banners, lock-screen cards, stacking, expansion, dismissal, and SpringBoard stability.

CI is manual and builds rootless arm64 plus RootHide arm64e. CI does not install or restart SpringBoard.
