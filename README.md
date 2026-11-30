# NotificationPlatterGlass 0.1.19

RootHide arm64e notification-card tweak for iOS 17.2.1.

- Blur presets include UIKit dynamic materials and Regular（固定）, a static generated frosted texture.
- Edge appearance restores the original pixel-rendered rim profile and directional glow: straight left/right edges do not glow; corner transitions retain the original highlight profile. Brightness scales this profile; thickness scales its band width.
- Edge bitmaps are keyed by geometry, pixel scale, appearance and slider values. The card's normal movement does not affect the image key; pixel-alignment remains applied to the layer frame.

Static checks and arm64e syntax validation do not replace on-device visual/performance testing. CI does not install or restart SpringBoard.
