#!/usr/bin/env python3
"""Verify exact executable inventory, both intent catalogs, bundle metadata and signed privacy boundaries."""
import argparse
import json
import plistlib
import subprocess
from pathlib import Path

MAGIC = {bytes.fromhex(v) for v in ('cafebabe','bebafeca','cafebabf','bfbafeca','feedface','cefaedfe','feedfacf','cffaedfe')}

def verify(app, identity, sparkle=False, signed=False):
    def require(valid, message):
        if not valid:
            raise ValueError(message)
    def info(bundle):
        return plistlib.loads((bundle/'Contents/Info.plist').read_bytes())
    def command(*args):
        return subprocess.check_output(args, stderr=subprocess.DEVNULL)
    def entitlements(bundle):
        raw = command('codesign','-d','--entitlements','-','--xml',str(bundle))
        return plistlib.loads(raw) if raw.strip() else {}
    ext = app/'Contents/PlugIns/ClockWidget.appex'
    require(not (app/'Contents/PlugIns').is_symlink() and not ext.is_symlink() and
            not any(p.is_symlink() for p in ext.rglob('*')), 'widget must be embedded without links')
    parent, child = info(app), info(ext)
    for key in ('CFBundleShortVersionString','CFBundleVersion','LSMinimumSystemVersion'):
        require(parent[key] == child[key], f'host/widget mismatch: {key}')
    require(child['CFBundlePackageType'] == 'XPC!' and child['NSExtension']['NSExtensionPointIdentifier'] == 'com.apple.widgetkit-extension', 'wrong extension type')
    require(parent['CFBundleIdentifier'] == identity and child['CFBundleIdentifier'] == identity+'.ClockWidget', 'wrong identifier')
    require(child['CFBundleExecutable'] == 'ClockWidget' and parent['CFBundleExecutable'] == 'Snaptic', 'wrong executable name')
    require(parent['CFBundleURLTypes'][0]['CFBundleURLSchemes'] == ['snaptic-clock' if identity=='app.snaptic.Snaptic' else 'snaptic-clock-preview'], 'wrong navigation URL')
    catalogs = []
    for bundle in (app,ext):
        path = bundle/'Contents/Resources/Metadata.appintents'
        require((path/'version.json').is_file(), 'missing catalog version')
        action = json.loads((path/'extract.actionsdata').read_bytes())['actions']['SnapticClockAppearance']
        require(action['fullyQualifiedTypeName'] == 'Snaptic.SnapticClockAppearance', 'wrong intent type')
        params = action['parameters']
        require([p['name'] for p in params] == ['style','color','font','background','format','fillHeight','tilt','showDate','nightMode'], 'wrong parameters')
        require(all(p.get('dynamicOptionsSupport') for p in params[:5]), 'missing finite option menus')
        catalogs.append(action)
    require(catalogs[0] == catalogs[1], 'intent catalogs differ')
    expected = {'Contents/MacOS/Snaptic','Contents/PlugIns/ClockWidget.appex/Contents/MacOS/ClockWidget'}
    if sparkle:
        expected.update('Contents/Frameworks/Sparkle.framework/Versions/B/'+s for s in ('Sparkle','Autoupdate','Updater.app/Contents/MacOS/Updater'))
    found = set()
    for path in app.rglob('*'):
        if path.is_symlink() or not path.is_file(): continue
        with path.open('rb') as binary:
            if binary.read(4) in MAGIC: found.add(path.relative_to(app).as_posix())
    require(found==expected, f'executable inventory differs: {sorted(found ^ expected)}')
    for path in [app/'Contents/MacOS/Snaptic', ext/'Contents/MacOS/ClockWidget']:
        require(command('lipo','-archs',str(path)).strip()==b'arm64', 'wrong architecture')
        fields = [line.split() for line in command('xcrun','vtool','-show-build',str(path)).decode().splitlines()]
        require(['platform', 'MACOS'] in fields and ['minos', parent['LSMinimumSystemVersion']] in fields, 'wrong deployment target')
    if signed:
        command('codesign','--verify','--strict','--deep',str(app))
        require(not entitlements(app), 'host gained entitlements')
        require(entitlements(ext)=={'com.apple.security.app-sandbox':True,'com.apple.security.temporary-exception.shared-preference.read-only':[identity+'.ClockWidgetState']}, 'unexpected widget rights')

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('app',type=Path); parser.add_argument('identity',choices=['app.snaptic.Snaptic','org.snapticqa.ClockPreview'])
    parser.add_argument('--sparkle',action='store_true'); parser.add_argument('--signed',action='store_true')
    args=parser.parse_args()
    verify(args.app,args.identity,args.sparkle,args.signed)
    print('Clock bundle checked: '+str(args.app))
