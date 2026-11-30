from pathlib import Path
import plistlib

root = Path(__file__).resolve().parent
src = (root / 'Tweak.xm').read_text()
control = (root / 'control').read_text()
filter_data = plistlib.loads((root / 'NotificationPlatterGlass.plist').read_bytes())
assert 'MTMaterialView' in src
assert 'PLPlatterView' in src and 'NCNotificationListCell' in src
assert 'NCNotificationShortLookView' in src
assert 'platters' in src and 'NCNotification' in src
assert 'UIBlurEffectStyleSystemChromeMaterialLight' in src
assert 'initWithEffect:' in src
assert 'UIVisualEffectView.class' in src  # skip traversing system effect subtree
assert 'overlay.backgroundColor = UIColor.clearColor' in src
assert 'overlay.opaque = NO' in src
assert 'dark ? 0.76 : 0.22' not in src and 'dark ? 0.04 : 1.0' not in src
assert 'dark ? 0.70 : 1.0' not in src
assert 'sigma: CGFloat = 2.8' not in src  # card shadow is inherited from system platter
assert 'NPGOrigPlatterLayout' in src and 'NPGOrigPlatterDidMove' in src
assert 'layoutSubviews' in src and 'didMoveToWindow' in src
assert 'MTMaterialView' not in src[src.index('__attribute__((constructor))'):]
assert 'setHidden:' not in src and 'NCNotificationListCell' in src
assert 'NPGRestoreMaterial' in src and 'indexOfObjectIdenticalTo:material' in src
assert 'UIAlertController' not in src and 'NCBadgedIconView' not in src
assert 'kCACornerCurveContinuous' in src
assert 'material.hidden = YES' in src
assert filter_data['Filter']['Bundles'] == ['com.apple.springboard']
assert 'Author: Ning' in control and 'Maintainer: Ning' in control
assert 'iphoneos-arm64e' not in control
print('notification platter targeting checks passed')
