from pathlib import Path
import plistlib

root = Path(__file__).resolve().parent
src = (root / 'Tweak.xm').read_text()
npg = (root / 'NPGGlassPlatterView.m').read_text()
header = (root / 'NPGGlassPlatterView.h').read_text()
control = (root / 'control').read_text()
makefile = (root / 'Makefile').read_text()
filter_data = plistlib.loads((root / 'NotificationPlatterGlass.plist').read_bytes())

# Three independent native controls: blur preset, blur strength, and glass opacity.
for value in ('UIVisualEffectView', 'UIBlurEffect', 'UIBlurEffectStyleSystemChromeMaterialLight',
              'NPGBlurStyleForIndex', 'NPGReadBlurStyle', 'npg_updateBlurStyle',
              'CFNotificationCenterAddObserver', 'plusL', 'vDSP_mmul', 'NPGCoverage',
              'npg_makeEdgeImage', 'npg_shadowImage', 'kShadowSigma = 2.8',
              'kShadowOffset = 8.03', 'kShadowOpacity = 0.012'):
    assert value in npg, value
assert 'NPGReadBlurIntensity' in npg and 'NPGReadGlassOpacity' in npg
assert 'kNPGGlassOpacityKey' in npg and 'GlassOpacityPercent' in npg
assert '_platter.maskView = _opacityMaskView' in npg
assert '_opacityMaskView.frame = _platter.bounds' in npg
assert 'contentView.maskView = _opacityMaskView' not in npg
assert 'glassOpacity' in header and 'npg_applyGlassOpacity' in npg
assert 'return (index >= 0 && index <= 19) ? index : 9' in npg
assert 'self.backgroundColor = UIColor.clearColor' in npg
assert 'NPGGlassPlatterView.m' in makefile and 'Accelerate' in makefile
assert 'glassCornerRadius' in header
assert 'material.hidden = NO' in src
assert 'materialIndex + 1' in src
assert 'overlayIndex' in src
assert 'material.hidden = YES' not in src
assert 'system material remains visible as the base blur' in (root / 'README.md').read_text()
assert 'overlay.frame = [material convertRect:material.bounds toView:parent]' in src
assert 'NCNotificationShortLookView' in src and 'NCNotificationListCell' in src
assert 'PLPlatterView' in src and 'MTMaterialLayer' in src and 'platters' in src
assert 'UIAlertController' not in src and 'NCBadgedIconView' not in src
assert filter_data['Filter']['Bundles'] == ['com.apple.springboard']
assert 'Version: 0.1.11' in control
assert 'preferenceloader' in control
root_plist = plistlib.loads((root / 'Prefs/Root.plist').read_bytes())
entry = plistlib.loads((root / 'Prefs/NotificationPlatterGlass.plist').read_bytes())
blur = next(x for x in root_plist['items'] if x.get('key') == 'BlurStyleIndex')
assert blur['cell'] == 'PSLinkListCell' and blur['default'] == 9
assert len(blur['validValues']) == len(blur['validTitles']) == 20
assert blur['validValues'] == list(range(20))
blur_slider = next(x for x in root_plist['items'] if x.get('key') == 'BlurIntensityPercent')
assert blur_slider['cell'] == 'PSSliderCell' and blur_slider['default'] == 100
assert float(blur_slider['min']) == 0.0 and float(blur_slider['max']) == 100.0
opacity_slider = next(x for x in root_plist['items'] if x.get('key') == 'GlassOpacityPercent')
assert opacity_slider['cell'] == 'PSSliderCell' and opacity_slider['default'] == 100
assert float(opacity_slider['min']) == 0.0 and float(opacity_slider['max']) == 100.0
for slider in (blur_slider, opacity_slider):
    assert slider['PostNotification'] == entry['entry']['defaults'] + '.preferences-changed'
assert entry['entry']['bundle'] == 'NotificationPlatterGlassPrefs'
assert entry['entry']['defaults'] == 'com.ning.notificationplatterglass'
assert entry['entry']['detail'] == 'NPGRootListController' and entry['entry']['isController'] is True
layout_entry = plistlib.loads((root / 'layout/Library/PreferenceLoader/Preferences/NotificationPlatterGlass.plist').read_bytes())
assert layout_entry == entry
info = plistlib.loads((root / 'Prefs/Info.plist').read_bytes())
assert info['CFBundleExecutable'] == 'NotificationPlatterGlassPrefs'
assert 'ARCHS ?= arm64e' in makefile and 'roothide' in (root / '.github/workflows/build.yml').read_text()
assert 'Author: Ning' in control and 'Maintainer: Ning' in control
print('blur selector, RootHide package, and source checks passed')
