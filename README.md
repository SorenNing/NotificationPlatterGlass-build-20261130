# NotificationPlatterGlass 0.1.11

SpringBoard notification-card experiment for iOS 17.2.1, based on the independently extracted `GlassPlatterView` from 27TabBar 0.2.50.

## Native Settings

The PreferenceLoader entry **通知卡片玻璃** uses standard iOS Settings rows, with no custom-drawn settings UI:

- **模糊样式** — 20 UIKit presets; default `systemChromeMaterialLight` (index 9).
- **模糊强度** — native slider, 0–100%; default 100%. Controls the selected preset effect progress.
- **玻璃透明度** — separate native slider, 0–100%; default 100%. The original notification system material remains visible as the base blur; the configurable platter is layered above it, so reducing its opacity reveals the still-blurred original material rather than a sharp wallpaper.

All preferences use the `com.ning.notificationplatterglass` domain and notify visible cards immediately. The custom overlay retains its rim shade, `plusL` glow, raster shadow and rounded-corner adaptation.

## Validation limits

This package targets RootHide arm64e only. Static checks and compilation are not on-device visual validation. Verify all three Settings controls and inspect opacity at low/mid/high values on-device. CI does not install or restart SpringBoard.
