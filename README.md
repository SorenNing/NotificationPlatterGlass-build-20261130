# NotificationPlatterGlass 0.1.21

RootHide arm64e notification-card tweak for iOS 17.2.1.

- Blur presets include UIKit dynamic materials and Regular（固定）, a static generated frosted texture.
- The fixed preset now borrows the soft pastel haze, broad tonal field and restrained upper/side sheen of Theseus Regular. It remains a generated opaque image: no backdrop sampling, no live blur, and it does not copy Theseus implementation code.
- Blur intensity controls the fixed texture's cloud/grain contrast; blur opacity remains a separate opacity control.
- Scroll-path optimization: cache per-card rim bitmaps across cards and avoid regenerating their pixel appearance; preserve the current rim profile, brightness and thickness. Reuse validated MTMaterialView references, throttle fallback subtree discovery to 1.5 seconds, skip unchanged overlay geometry and mask writes, and avoid reordering the shadow layer on every layout.
- This reduces plugin-side repeated work without changing edge appearance. UIKit's dynamic blur remains as selected by the user; no claim of confirmed device-side improvement until tested on-device.

Static checks and arm64e syntax validation do not replace on-device visual/performance testing. CI does not install or restart SpringBoard.
