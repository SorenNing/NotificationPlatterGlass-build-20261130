# NotificationPlatterGlass 0.1.15

SpringBoard notification-card experiment for iOS 17.2.1, based on the independently extracted `GlassPlatterView` from 27TabBar 0.2.50.

## Native Settings

The PreferenceLoader entry **通知卡片玻璃** uses standard iOS Settings rows (no custom-drawn UI):

- **模糊样式** — 20 UIKit presets; default `systemChromeMaterialLight` (index 9).
- **模糊强度** — native slider, 0–100%; default 100%. Controls the selected preset blur progress.
- **模糊透明度** — native slider, 0–100%; default 100%. Controls only the plugin-owned blur layer's alpha mask; it does not affect the rim or shadow.

The notification's native material remains hidden while the tweak is active. Preferences apply to visible plugin blur layers immediately. The custom overlay retains its rim shade, `plusL` glow, raster shadow and rounded-corner adaptation.

## Validation limits

This package targets RootHide arm64e only. Static checks and compilation are not on-device visual validation. Verify Settings shows exactly these controls, persists both sliders, and confirm blur-layer transparency on-device. CI does not install or restart SpringBoard.
