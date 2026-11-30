# NotificationPlatterGlass 0.1.7

SpringBoard notification-card experiment for iOS 17.2.1, based on the supplied runtime hierarchy and the independently extracted `GlassPlatterView` from 27TabBar 0.2.50.

## Blur style selector

A PreferenceLoader entry named **通知卡片玻璃** provides 20 UIKit preset styles: automatic, light, and dark system materials (Ultra Thin, Thin, Material, Thick, Chrome), plus Extra Light, Light, Dark, Regular, and Prominent. Default is `systemChromeMaterialLight` (index 9), matching the requested light Chrome look. Choosing a style writes `BlurStyleIndex` in the `com.ning.notificationplatterglass` preferences domain and posts a Darwin notification; live platter views replace their `UIBlurEffect` immediately.

The blur style is a UIKit preset, not a numeric blur-radius control. The card also keeps the independently rendered rim shade, `plusL` rim glow, raster shadow, and the card's observed corner radius.

The target gate requires all of: `MTMaterialView`, the `MTMaterialLayer` description with the `NCNotification…platters` marker, and the `NCNotificationListCell` → `NCNotificationShortLookView` → `PLPlatterView` ancestor chain. Only that card's system material view is hidden and replaced. Notification contents and controls remain system-owned. No notification icons, payload, actions, banner animation, or global `MTMaterialView` instances are hooked.

## Limits

This is an experimental static port. The card uses rounded-rectangle geometry rather than the standalone bottom bar's capsule and is clipped by SpringBoard's existing card hierarchy. Verify lock-screen cards, banners, stacking, expansion, dismissal, and SpringBoard stability on device. CI does not install or restart SpringBoard.

CI builds only RootHide arm64e, as requested.
