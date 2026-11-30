# NotificationPlatterGlass 0.1.17

SpringBoard notification-card experiment for iOS 17.2.1, based on the independently extracted `GlassPlatterView` from 27TabBar 0.2.50.

## Native Settings

The PreferenceLoader entry **通知卡片玻璃** uses standard iOS Settings rows (no custom-drawn UI):

- **模糊样式** — 20 UIKit dynamic presets plus **Regular（固定）**, a generated static frosted texture that does not read or sample the card's background. Its neutral light/dark appearance follows system appearance, not the content behind the card.
- **模糊强度** — native slider, 0–100%; default 100%. For UIKit presets it controls the selected preset blur progress. For Regular（固定） it adjusts the strength of the static texture pattern; it does not perform a blur.
- **模糊透明度** — native slider, 0–100%; default 100%. Controls only the plugin-owned material layer alpha; it does not affect the rim or shadow.

The notification's native material remains hidden while the tweak is active. Preferences apply to visible plugin layers immediately. The rim shade, `plusL` glow and shadow now use cached, fixed nine-slice textures: no per-layout pixel rasterization, only stretch with the card. This keeps the drawn edge appearance fixed while the card moves; it may slightly alter corner detail on unusual card sizes. The center fill remains separate from these edge textures.

## Validation limits

This package targets RootHide arm64e only. Static checks and compilation are not on-device visual validation. The fixed option is a static visual approximation of Regular, not Apple's live `UIBlurEffectStyleRegular`. CI does not install or restart SpringBoard.
