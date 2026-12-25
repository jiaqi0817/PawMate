"""Compare like-for-like raw 8-bit premultiplied frames using the original Mac GPU."""
from PIL import Image, ImageChops, ImageStat
from pathlib import Path
from math import isqrt
from statistics import mean
import csv
import argparse
src=Path(__file__).resolve().parents[1]/'.build/gpu'
args=argparse.ArgumentParser()
args.add_argument('--backend',choices=['cgl','wgl'],default='wgl',help='wgl for Windows PE, cgl for the CGL build of the same source')
backend=args.parse_args().backend
items=[]
poses=['desktop','retina','front','gallery','walk','run','turn','tap','drag','pounce_lift','pounce_land','roll','sleep_entry','sleep']
sheet=Image.new('RGBA',(6*160,4*160),(255,246,230,255))
for look in range(14):
    for name in poses:
        key=f'{look}-{name}'
        metal=(src/'mac'/(key+'.rgba')).read_bytes()
        gl=(src/backend/(key+'.bgra')).read_bytes()
        side=isqrt(len(gl)//4)
        assert side*side*4==len(metal)==len(gl)
        size=(side,side)
        a=Image.frombytes('RGBA',size,metal)
        b=Image.frombytes('RGBA',size,gl,'raw','BGRA')
        diff=ImageChops.difference(a,b)
        error=ImageStat.Stat(diff)
        high=max(pair[1] for pair in error.extrema)
        channels=sum(diff.histogram()[i*256] for i in range(4))
        items.append(dict(key=key,side=side,mean=mean(error.mean),alpha=error.mean[3],peak=high,pctExact=100*channels/len(gl)))
        if look in [2,6] and name in ['gallery','walk','run','pounce_land','roll','sleep']:
            col=['gallery','walk','run','pounce_land','roll','sleep'].index(name)
            for row,pic in enumerate([a,b]):
                shot=Image.frombytes('RGBa',pic.size,pic.tobytes()).convert('RGBA').resize((160,160),Image.Resampling.LANCZOS)
                sheet.alpha_composite(shot,(160*col,160*(row+2*[2,6].index(look))))
sheet.convert('RGB').save(src/(backend+'-A-B.png'))
with (src/(backend+'-errors.csv')).open('w') as f:
    w=csv.DictWriter(f,list(items[0]))
    w.writeheader()
    w.writerows(items)
print(backend,len(items),'Metal vs GLSL pairs. Mean absolute channel error',mean(v['mean'] for v in items))
print('alpha MAE',mean(v['alpha'] for v in items),'percent exact',mean(v['pctExact'] for v in items))
for v in sorted(items,key=lambda r:-r['mean'])[:4]:print(v)
assert max(v['mean'] for v in items)<1.0 and max(v['alpha'] for v in items)<0.55
