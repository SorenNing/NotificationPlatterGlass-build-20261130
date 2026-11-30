# NotificationPlatterGlass 0.1.10

SpringBoard notification-card experiment for iOS 17.2.1, based on the independently extracted `GlassPlatterView` from 27TabBar 0.2.50.

## Native Settings

The PreferenceLoader entry **通知卡片玻璃** uses standard iOS Settings rows (no custom-drawn UI):

- **模糊样式** — 20 UIKit presets; default `systemChromeMaterialLight` (index 9).
- **模糊强度** — native slider, 0–100%; default 100%. Controls `UIViewPropertyAnimator.fractionComplete` from no effect to the selected preset, not a physical radius.
- **玻璃透明度** — independent native slider, 0–100%; default 100%. A UIKit mask is applied to the complete visual-effect view (including its internal blur), revealing the original notification-card background as transparency increases.

All three preferences use the `com.ning.notificationplatterglass` domain and trigger a Darwin notification for immediate updates to visible cards. The independent rim shade, `plusL` glow, raster shadow, and rounded-corner adaptation remain unchanged.

## Validation limits

The package targets RootHide arm64e only. Static checks and compilation are not device visual validation; confirm Settings displays all three controls, changes persist, and cards behave correctly on the lock screen and in banners. CI does not install or restart SpringBoard.
