# NotificationPlatterGlass 0.1.4

SpringBoard notification-card experiment for iOS 17.2.1, based on the supplied runtime hierarchy and the independently extracted `GlassPlatterView` from 27TabBar 0.2.50.

## Implemented material

`NPGGlassPlatterView` ports the standalone platter's complete material layers and algorithms: `systemChromeMaterialLight` live blur, the original light/dark tint values, antialiased rasterized rim shade, `plusL` rim glow, and the vDSP raster shadow. It does not substitute a plain blur view for the glass renderer.

The target gate requires all of: `MTMaterialView`, the `MTMaterialLayer` description with the `NCNotification…platters` marker, and the `NCNotificationListCell` → `NCNotificationShortLookView` → `PLPlatterView` ancestor chain. Only that card's system material view is hidden and replaced; the notification's other content subviews remain system-owned and visible. The glass component adopts the material frame and the card's reported corner radius. No notification icons, payload, actions, banner animation, or global `MTMaterialView` instances are hooked.

## Limits

This is an experimental static port. The glass surface algorithms and material values are carried over, but the notification card is rounded-rectangle geometry rather than the standalone bottom bar's capsule, and is clipped by SpringBoard's existing card hierarchy. The exact live layer group is checked through the runtime layer description observed in the supplied iOS 17.2.1 inspector. None of these checks establish safe device behavior. Test on-device only after preserving a way to disable/remove the tweak; verify banners, lock-screen cards, stacking, expansion, dismissal, and SpringBoard stability.

CI is manual and builds rootless arm64 plus RootHide arm64e. CI does not install or restart SpringBoard.
