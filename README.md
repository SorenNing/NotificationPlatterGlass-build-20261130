# NotificationPlatterGlass 0.1.27

RootHide arm64e notification-card tweak for iOS 17.2.1.

- Blur presets include UIKit dynamic materials and Regular（固定）, a generated translucent frosted-glass texture.
- The fixed preset has a clear, restrained neutral glass tint, a broad soft tonal field, a fine cloudy texture, and subtle top/side sheen. Dark appearance uses the same treatment, only slightly darker.
- This remains a static generated texture: no backdrop sampling, no live blur, or real refraction. It does not copy Theseus implementation code.
- Blur intensity controls the fixed texture's cloud/grain contrast; blur opacity remains a separate opacity control.
- Rim baseline (0.1.23 original): glow profiles light `[43,30,17,6,4,3,2,2,1,1]`, dark `[53,38,25,10,8,7,6,5,4,4,3,3,2,2,2,1,1]`; edge shade bands light `0.12 + 0.23·side` / `0.06 + 0.11·side`, dark `0.70·side` / `0.34·side`; built-in edge shadow opacity `0.012`.
- Overlapped notification fix (0.1.27): add an appearance-adaptive tint veil above the live UIVisualEffectView for dynamic blur styles (light base alpha 0.78, dark 0.80, multiplied by the existing BlurOpacityPercent). It does not alter either blur slider or BlurIntensityPercent and is hidden for fixed Regular. The veil reduces rear-card text contrast while keeping the live blur, but is not strict backdrop isolation; visual result still requires device verification.
- Rim adjustment (0.1.26): preserve the baseline glow profile, edge band geometry and all fixed-glass texture values. Boost only generated rim glow by `1.50×` (from `1.30×` in 0.1.25), edge shade by `1.15×`, and built-in shadow opacity from `0.012` to `0.015` (~25%). Edge Brightness and Edge Thickness sliders remain available and unchanged.
- Scroll-path optimization: cache per-card rim bitmaps across cards and avoid regenerating their pixel appearance; reuse validated MTMaterialView references, throttle fallback subtree discovery to 1.5 seconds, skip unchanged overlay geometry and mask writes, and avoid reordering the shadow layer on every layout.
- Static checks and arm64e syntax validation do not replace on-device visual/performance testing. CI does not install or restart SpringBoard.
