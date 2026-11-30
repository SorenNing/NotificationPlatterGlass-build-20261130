# NotificationPlatterGlass 0.1.18

SpringBoard notification-card tweak for iOS 17.2.1.

## Settings
- Blur style includes 20 UIKit dynamic presets plus Regular（固定）, a generated static texture that does not sample the card background.
- Blur strength and opacity control the plugin material.
- Edge brightness (default 100%) and edge thickness (default 50%) are native sliders. Brightness scales rim/shadow opacity; thickness adjusts vector stroke width and shadow radius.

## Rendering
The incorrect fixed nine-slice rim images are removed. Rim and glow use `CAShapeLayer` rounded-rectangle paths using each card's actual bounds and corner radius. The shadow uses a rounded `shadowPath`. Paths are cached by geometry, controls and light/dark appearance; normal scrolling only moves the layers, not rerasterizing custom edge bitmaps.

## Validation
RootHide arm64e only. Static checks and compilation are not device visual validation. CI does not install or restart SpringBoard.
