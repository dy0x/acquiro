#!/usr/bin/env python3
import os
import pathlib
import plistlib
import subprocess
import tempfile

root = pathlib.Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    folder = pathlib.Path(tmp)
    tools = folder / 'bin'
    tools.mkdir()
    log = folder / 'calls'
    for name in ['python3', 'xcodegen', 'xcodebuild']:
        path = tools / name
        path.write_text('''#!/usr/bin/env python3
import json, os, pathlib, plistlib, sys
args = sys.argv[1:]
if pathlib.Path(sys.argv[0]).name == 'python3' and args[0] == '-':
    os.execv(sys.executable, [sys.executable] + args)
with open(os.environ['CALLS'], 'a') as f: f.write(json.dumps([pathlib.Path(sys.argv[0]).name] + args) + '\\n')
if pathlib.Path(sys.argv[0]).name == 'xcodebuild' and 'archive' in args:
    archive = pathlib.Path(args[args.index('-archivePath') + 1])
    app = archive / 'Products/Applications/Acquiro.app'
    app.mkdir(parents=True)
    values = dict(a.split('=', 1) for a in args if '=' in a and not a.startswith('generic/'))
    icon = {'CFBundlePrimaryIcon': {'CFBundleIconName': os.environ.get('FAKE_ICON', values.get('ASSETCATALOG_COMPILER_APPICON_NAME'))}}
    for file in ['Assets.car', 'AppIcon60x60@2x.png', 'AppIcon76x76@2x~ipad.png']:
        if file != os.environ.get('FAKE_MISSING'): (app / file).touch()
    with open(app / 'Info.plist', 'wb') as f:
        plistlib.dump({'CFBundleIcons': icon, 'CFBundleIcons~ipad': icon, 'CFBundleDisplayName': values['ACQUIRO_DISPLAY_NAME'], 'CFBundleIdentifier': os.environ.get('FAKE_BUNDLE_ID', values['ACQUIRO_BUNDLE_ID']), 'CFBundleVersion': values['CURRENT_PROJECT_VERSION'], 'CFBundleShortVersionString': values['MARKETING_VERSION']}, f)
if pathlib.Path(sys.argv[0]).name == 'python3' and args[0] == '-':
    with open(args[1], 'rb') as f: info = plistlib.load(f)
    assert info['CFBundleIdentifier'] == 'com.dyox.acquiro'
    assert info['CFBundleDisplayName'] == 'Acquiro'
''')
        path.write_text(path.read_text().replace('#!/usr/bin/env python3', '#!' + os.sys.executable, 1))
        path.chmod(0o755)
    env = dict(os.environ, PATH=str(tools) + ':' + os.environ['PATH'], CALLS=str(log), OUTPUT=str(folder / 'signed'), BUILD_NUMBER='20261122.2', VERSION='1.2.3')
    subprocess.run([str(root / 'scripts' / 'build-testflight')], env=env, check=True)
    calls = log.read_text()
    assert 'com.dyox.acquiro.dev' not in calls
    # Overriding PRODUCT_BUNDLE_IDENTIFIER would give the Live Activity extension the app's ID.
    assert 'PRODUCT_BUNDLE_IDENTIFIER' not in calls and 'ACQUIRO_BUNDLE_ID=com.dyox.acquiro' in calls
    assert '-exportArchive' in calls and 'CURRENT_PROJECT_VERSION=20261122.2' in calls
    assert 'MARKETING_VERSION=1.2.3' in calls and 'archive' in calls
    options = plistlib.loads((folder / 'signed/ExportOptions.plist').read_bytes())
    assert options['destination'] == 'export' and options['manageAppVersionAndBuildNumber'] is False
    log.write_text('')
    env['OUTPUT'] = str(folder / 'unsigned')
    subprocess.run([str(root / 'scripts' / 'build-testflight'), '--unsigned'], env=env, check=True)
    assert 'CODE_SIGNING_ALLOWED=NO' in log.read_text() and '-exportArchive' not in log.read_text()
    env['OUTPUT'] = str(folder / 'wrong-identity')
    env['FAKE_BUNDLE_ID'] = 'com.dyox.acquiro.dev'
    assert subprocess.run([str(root / 'scripts' / 'build-testflight'), '--unsigned'], env=env).returncode != 0
    del env['FAKE_BUNDLE_ID']
    # App Store Connect rejects these archives, so the command must fail first.
    for key, value in [('FAKE_ICON', 'AppIconDev'), ('FAKE_MISSING', 'Assets.car'),
                       ('FAKE_MISSING', 'AppIcon60x60@2x.png'), ('FAKE_MISSING', 'AppIcon76x76@2x~ipad.png')]:
        env['OUTPUT'] = str(folder / f'bad-icon-{value}')
        result = subprocess.run([str(root / 'scripts' / 'build-testflight'), '--unsigned'], env=dict(env, **{key: value}), stderr=subprocess.PIPE, text=True)
        assert result.returncode != 0 and result.stderr.startswith('Archive '), result.stderr
    log.write_text('')
    env['BUILD_NUMBER'] = 'invalid'
    assert subprocess.run([str(root / 'scripts' / 'build-testflight')], env=env).returncode == 2
    assert not log.read_text()
print('Release command tests passed')
