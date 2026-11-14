"""Bundle corresponding KJV annotation source alongside app binaries."""
import hashlib
import pathlib
import sys
import zipfile
upstream = pathlib.Path(sys.argv[1])
assert hashlib.sha256((upstream/'kjv.osis.xml').read_bytes()).hexdigest() == '4bcbfe45722fca396adbeac9c81025bbb173cb1e30296da90864f0400cb0e3f5'
files = ['tool/generate_kjv_words.py', 'tool/package_kjv_source.py',
         'tool/kjv_reconciliation.json', 'assets/data/kjv.txt',
         'lib/data/kjv_parser.dart', 'lib/data/kjv_words_data.dart',
         'assets/legal/kjv-gpl-2.0.txt', 'assets/legal/kjv-speech-notice.txt',
         'docs/licenses/kjv-speech.md']
with zipfile.ZipFile('assets/legal/kjv-speech-source.zip', 'w', zipfile.ZIP_DEFLATED) as archive:
    for name in ['kjv.osis.xml', 'kjv.conf', 'README.md']:
        archive.writestr('upstream/'+name, (upstream/name).read_bytes())
    for name in files:
        archive.writestr(name, pathlib.Path(name).read_bytes())
