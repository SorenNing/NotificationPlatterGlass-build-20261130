# NotificationPlatterGlass 0.1.42

Notification-card glass for iOS 17.2.1, packaged for arm64 rootless and arm64e RootHide.

- Rim glow (0.1.42): raise the shared multiplier from 1.50× to 1.80× in light and dark appearance. Preserve both glow profiles, shade, blur, shadow, sliders and gesture behavior.
- Swipe stretch optimization (0.1.41): reuse only mathematically identical straight-section edge pixels while retaining the original full-resolution formulas for corners and transition bands. Vertical notification scrolling keeps the one-pass Live Activity content scan from 0.1.40.
- Device smoothness and appearance still require on-device verification. Lock-screen wake handling is untouched.

Notification-card glass for iOS 17.2.1, packaged for arm64 rootless and arm64e RootHide.

- Swipe stretch optimization (0.1.41): reuse only mathematically identical straight-section edge pixels while retaining the original full-resolution formulas for corners and transition bands. The gesture, blur, rim, glow, shadow and all effect parameters remain unchanged. Vertical notification scrolling keeps the one-pass Live Activity content scan from 0.1.40.
- Device smoothness still requires on-device verification; lock-screen wake handling remains untouched.

Notification-card glass for iOS 17.2.1, packaged for arm64 rootless and arm64e RootHide.

- Swipe-to-dismiss (0.1.40): produce the existing shade and glow images together in one full-resolution pixel pass, preserving the original formulas, parameters, blur, rim, glow, shadow and native gesture. This removes duplicated per-pixel work on resize cache misses; actual device smoothness still needs profiling.
- Vertical notification scrolling (0.1.40): detect both required Live Activity content classes during one subtree traversal instead of two; target filters, layout/rescan cadence and restoration behavior remain in place.
- Lock-screen wake is still unverified and not modified by this release; the 0.1.38 animator teardown fix remains.

- Swipe-action fast-path correction (0.1.39): permit the existing swipe-action geometry fast path while the native material is visually suppressed by the plugin's transparent layer mask. The mask is still checked on every fast-path pass, and a mismatch falls back to full validation and restoration.
- Lock-screen wake remains unverified; this release does not hook or alter side-button, backlight or wake handling. The 0.1.38 animator teardown fix is retained. A timed device reproduction is still needed to diagnose the intermittent wake report.

- Swipe-dismiss stability/performance (0.1.38): stop a paused blur animator before glass-view teardown; cache the validated swipe-action material state and update only its geometry during gesture layout; reuse validated card-material identification to avoid repeated layer-description checks while preserving periodic hierarchy rescans.

- Full-card glass coverage (0.1.37): size the plugin overlay to the enclosing PLPlatterView bounds, rather than the native material's possibly smaller bounds; keep the overlay aligned in its parent coordinate space and use the platter corner radius.
- Restore full blur-mask behavior (0.1.37): remove the experimental 50% mask attenuation. BlurOpacityPercent again directly controls mask alpha, so its 100% default produces an unattenuated plugin blur; the native material remains hidden only while the plugin overlay is active.
- Player/live-activity retry (0.1.36): bounded, de-duplicated main-thread scans at 0.12s and 0.42s after supplementary-hosting platter lifecycle/layout, plus hosting-tree rescans. Existing target checks remain narrow; cached native materials are restored when a platter leaves the target hierarchy.
- The selected native material stays hidden only while its aligned plugin overlay is active; material layout revalidates the sibling index/frame and repositions the overlay immediately after the backing material, preserving later foreground siblings.

- Notification action backgrounds (0.1.32): reuse the current notification-card glass for swipe Options/Clear, the notification-header × and grouped Fold/×, and the `clear-all-button` confirmation. Use the native control's own material geometry and retain its text, glyphs, hit area and handlers. No controls outside the notification hierarchy or full-screen preview blur are replaced.
- Section-header Fold/× recognition fix (0.1.33): identify the exact controls retained by `NCNotificationListSectionHeaderView._collapseButton` and `_clearButton`.
- Toggle material lookup fix (0.1.34): use the unique direct-child `MTMaterialView` shown in the supplied iOS 17.2.1 hierarchy when private getters are unavailable. Permit the observed plain UIView material wrapper while rejecting labels, images and buttons inside the material so foreground glyphs remain intact.
- Live Activity/media card path (0.1.35): include only `PLPlatterView`s inside `NCNotificationListCell` + `NCNotificationListSupplementaryHostingView` that contain both `PLPlatterCustomContentView` and `CSActivityItemContentView`; replace only the direct `MTMaterialView` child so full-screen capture materials and inner activity materials remain excluded.

- Blur presets include UIKit dynamic materials and Regular（固定）, a generated translucent frosted-glass texture.
- The fixed preset has a clear, restrained neutral glass tint, a broad soft tonal field, a fine cloudy texture, and subtle top/side sheen. Dark appearance uses the same treatment, only slightly darker.
- This remains a static generated texture: no backdrop sampling, no live blur, or real refraction. It does not copy Theseus implementation code.
- Blur intensity controls the fixed texture's cloud/grain contrast; blur opacity remains a separate opacity control.
- Rim baseline (0.1.23 original): glow profiles light `[43,30,17,6,4,3,2,2,1,1]`, dark `[53,38,25,10,8,7,6,5,4,4,3,3,2,2,2,1,1]`; edge shade bands light `0.12 + 0.23·side` / `0.06 + 0.11·side`, dark `0.70·side` / `0.34·side`; built-in edge shadow opacity `0.012`.
- Dynamic-style veil tint and opacity separation (0.1.31): relative to 0.1.30, light appearance is darkened by two 0.10 steps (white 0.92 → 0.72), and dark appearance by three 0.10 steps (white 0.72 → 0.42). The veil keeps a fixed 0.65 alpha, independent from BlurOpacityPercent, so changing blur transparency does not fade the card surface veil or edge treatment. BlurOpacityPercent controls only the dynamic blur mask (and the fixed Regular material). Edge brightness/thickness remain independently controlled. Device visual verification is still needed.
- Build produces both arm64 rootless and arm64e RootHide packages.
- Rim adjustment (0.1.26): preserve the baseline glow profile, edge band geometry and all fixed-glass texture values. Boost only generated rim glow by `1.50×` (from `1.30×` in 0.1.25), edge shade by `1.15×`, and built-in shadow opacity from `0.012` to `0.015` (~25%). Edge Brightness and Edge Thickness sliders remain available and unchanged.
- Scroll-path optimization: cache per-card rim bitmaps across cards and avoid regenerating their pixel appearance; reuse validated MTMaterialView references, throttle fallback subtree discovery to 1.5 seconds, skip unchanged overlay geometry and mask writes, and avoid reordering the shadow layer on every layout.
- Static checks and arm64e syntax validation do not replace on-device visual/performance testing. CI does not install or restart SpringBoard.
