# NotificationPlatterGlass 0.1.8

SpringBoard notification-card experiment for iOS 17.2.1, based on the supplied runtime hierarchy and the independently extracted `GlassPlatterView` from 27TabBar 0.2.50.

## Native Settings controls

The PreferenceLoader entry **通知卡片玻璃** opens a standard `PSListController` plist page (no custom-drawn settings UI). It contains a native `PSLinkListCell` for 20 UIKit blur presets and a native `PSSliderCell` intensity control from 0 to 100%. The default preset is `systemChromeMaterialLight` (index 9), and the default intensity is 100%. Slider intensity uses `UIViewPropertyAnimator.fractionComplete` to control the transition from no effect to the selected UIKit blur; it is not a physical blur-radius value. Settings write to `com.ning.notificationplatterglass` and post a Darwin notification so visible cards update immediately.

The card also retains its antialiased rim shade, `plusL` rim glow, raster shadow, and the observed rounded-rectangle corner radius. The hook remains restricted to the notification platter material hierarchy; notification contents and controls stay system-owned.

## Validation limits

The package builds RootHide arm64e only. Static checks and compilation do not replace on-device validation: confirm Settings shows both rows, slider and style selection persist, and verify notification banners, lock-screen cards, stacking, expansion, dismissal, and SpringBoard stability. CI does not install or restart SpringBoard.
