# NotificationPlatterGlass

A narrowly scoped iOS 17 notification-card material experiment for SpringBoard.

Target selection uses all three runtime conditions:

1. the object is exactly `MTMaterialView`;
2. its ancestors include `PLPlatterView` and `NCNotificationListCell`;
3. the material layer description contains the `NCNotification…platters` group markers observed in the supplied iOS 17.2.1 hierarchy screenshots.

Only the matched material is hidden and a non-interactive `UIVisualEffectView` sibling is inserted above it. Notification content remains in its existing view hierarchy. Full-screen `MTMaterialView` instances fail the ancestor tests and are untouched. No notification data, icons, actions, alert/banner transition code, or `NCBadgedIconView` methods are hooked.

This is an experimental one-shot attempt, not a proven-safe replacement. It hides the matched system material and draws only a transparent UIView with a subtle rim. The card interior has no blur or fill and therefore reveals what is behind the card. Device verification is required to validate layer-group matching and that notifications, banners, stack expansion, and dismiss gestures remain intact.

Build is manually dispatched only. Initial target: iPhone 16,2 / iOS 17.2.1. CI does not install the package or restart SpringBoard.
