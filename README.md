# NotificationPlatterGlass 0.1.23

RootHide arm64e notification-card tweak for iOS 17.2.1.

- Blur presets include UIKit dynamic materials and Regular（固定）, a generated translucent frosted-glass texture.
- The fixed preset has a clear, restrained neutral glass tint, a broad soft tonal field, a fine cloudy texture, and subtle top/side sheen. Dark appearance uses the same treatment, only slightly darker.
- This remains a static generated texture: no backdrop sampling, no live blur, or real refraction. It does not copy Theseus implementation code.
- Blur intensity controls the fixed texture's cloud/grain contrast; blur opacity remains a separate opacity control.
- Scroll-path optimization: cache per-card rim bitmaps across cards and avoid regenerating their pixel appearance; preserve the current rim profile, brightness and thickness. Reuse validated MTMaterialView references, throttle fallback subtree discovery to 1.5 seconds, skip unchanged overlay geometry and mask writes, and avoid reordering the shadow layer on every layout.
- Static checks and arm64e syntax validation do not replace on-device visual/performance testing. CI does not install or restart SpringBoard.
