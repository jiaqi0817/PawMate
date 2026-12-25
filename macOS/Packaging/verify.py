"""Verify a PawMate DMG by mounting, staging and testing its own signed application."""
import filecmp
import hashlib
import os
from pathlib import Path
import subprocess as sp
import sys
from tempfile import TemporaryDirectory
from ds_store import DSStore

def run(*cmd, cwd=None, quiet=False):
    return sp.run([str(s) for s in cmd], check=True, cwd=cwd, stdout=sp.DEVNULL if quiet else None)

root=Path(__file__).resolve().parent.parent
app=root/'爪印伙伴.app'
img=Path(sys.argv[1]).resolve()
run('hdiutil','verify',img,quiet=True)
def verify_copy(dest):
    run('codesign','--verify','--strict','--deep','--verbose=2',dest)
    run('diff','-qr',app,dest)
    assert os.access(dest/'Contents/MacOS/PawMate',os.X_OK)
with TemporaryDirectory(prefix='PawMate-verify-') as tmp:
    base=Path(tmp)
    vol=base/'Volume'
    vol.mkdir()
    folder=base/'Applications'
    folder.mkdir()
    dest=folder/app.name
    run('hdiutil','attach','-readonly','-noautoopen','-nobrowse','-mountpoint',vol,img)
    try:
        assert sorted(p.name for p in vol.iterdir() if not p.name.startswith('.'))==['Applications',app.name]
        assert os.readlink(vol/'Applications')=='/Applications'
        assert (vol/'.background.tiff').stat().st_size>10000
        with DSStore.open(str(vol/'.DS_Store'),'r') as ds:
            assert ds['.']['icvp']['backgroundType']==2
            assert ds['.']['icvp']['iconSize']==112
            assert tuple(ds[app.name]['Iloc'])==(173,220)
            assert tuple(ds['Applications']['Iloc'])==(503,220)
            assert '{676, 424}' in ds['.']['bwsp']['WindowBounds']
        verify_copy(vol/app.name)
        run('ditto',vol/app.name,dest)
    finally:
        run('hdiutil','detach',vol)
    verify_copy(dest)
    preview=base/'proof'
    preview.mkdir()
    run(dest/'Contents/MacOS/PawMate','--proof',preview,cwd=base)
    for case in ('icon','dog','poses','duo'):
        png=preview/(case+'.png')
        assert png.read_bytes()[:8]==b'\x89PNG\r\n\x1a\n'
        assert png.stat().st_size>80000
        original=root/'.build'/png.name
        if original.exists():
            print(case, png.stat().st_size,'identical to previous PNG:',filecmp.cmp(png,original,shallow=False))
    print('Verified disk image, window layout, Applications link, signatures, app contents and offline rendering.')
    print('SHA-256',hashlib.sha256(img.read_bytes()).hexdigest())

