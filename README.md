# NotificationPlatterGlass 0.1.20

RootHide arm64e notification-card tweak for iOS 17.2.1.

- Blur presets include UIKit dynamic materials and Regular（固定）, a static generated frosted texture.
- The fixed preset now borrows the soft pastel haze, broad tonal field and restrained upper/side sheen of Theseus Regular. It remains a generated opaque image: no backdrop sampling, no live blur, and it does not copy Theseus implementation code.
- Blur intensity controls the fixed texture's cloud/grain contrast; blur opacity remains a separate opacity control.
- Edge appearance retains the original pixel-rendered rim profile and directional glow; the edge sliders are unchanged.

Static checks and arm64e syntax validation do not replace on-device visual/performance testing. CI does not install or restart SpringBoard.
