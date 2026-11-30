from pathlib import Path
import plistlib

root = Path(__file__).resolve().parent
src = (root / 'Tweak.xm').read_text()
npg = (root / 'NPGGlassPlatterView.m').read_text()
header = (root / 'NPGGlassPlatterView.h').read_text()
control = (root / 'control').read_text()
makefile = (root / 'Makefile').read_text()
filter_data = plistlib.loads((root / 'NotificationPlatterGlass.plist').read_bytes())

# NotificationPlatterGlass visual features: transparent center, rim shade/glow, and shadow; no system blur/material view.
for value in ('plusL', 'vDSP_mmul', 'NPGCoverage', 'npg_makeEdgeImage', 'npg_shadowImage',
              'kBodyInset = 2.0/3.0', 'kChromeInset = 1.0/3.0',
              'kChromeOutset = 1.0/6.0', 'kShadowSigma = 2.8',
              'kShadowOffset = 8.03', 'kShadowOpacity = 0.012'):
    assert value in npg, value
for forbidden in ('UIVisualEffectView', 'UIBlurEffect', 'systemChromeMaterial', 'npgPlatterColor',
                  'backgroundColor = color.CGColor', 'npg_applyAppearanceAnimated', 'dark ? 0.76 : 0.22'):
    assert forbidden not in npg, forbidden
assert 'self.backgroundColor = UIColor.clearColor' in npg
assert 'NPGGlassPlatterView.m' in makefile and 'Accelerate' in makefile
assert 'glassCornerRadius' in header
assert 'material.hidden = YES' in src
assert 'overlay.frame = [material convertRect:material.bounds toView:parent]' in src
assert 'NCNotificationShortLookView' in src and 'NCNotificationListCell' in src
assert 'PLPlatterView' in src and 'MTMaterialLayer' in src and 'platters' in src
assert 'UIAlertController' not in src and 'NCBadgedIconView' not in src
assert filter_data['Filter']['Bundles'] == ['com.apple.springboard']
assert 'Version: 0.1.6' in control
assert 'Author: Ning' in control and 'Maintainer: Ning' in control
print('full GlassPlatter port checks passed')
