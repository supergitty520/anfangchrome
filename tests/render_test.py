"""Run against synthetic inputs only (requires Pillow and NumPy)."""
import csv
import hashlib
from pathlib import Path
import subprocess
import tempfile
import numpy as np
from PIL import Image

plugin = Path(__file__).resolve().parents[1] / 'AnfangChrome.lrplugin'
stocks = plugin / 'Stocks.tsv'
exe = plugin / 'film-render'
with stocks.open() as f:
    records = list(csv.DictReader(f, delimiter='\t'))
assert len(records) == len({s['id'] for s in records}) == 48

def rgb(path):
    with Image.open(path) as image:
        return np.asarray(image.convert('RGB')).copy()

def invoke(*args, expect_success=True):
    p = subprocess.run([str(exe), *map(str, args)], capture_output=True, text=True)
    assert (p.returncode == 0) == expect_success, (p.args, p.stderr)

with tempfile.TemporaryDirectory(prefix='anfangchrome-test-') as directory:
    d = Path(directory)
    w,h = 800,490
    y,x = np.mgrid[:h,:w]
    ramp = np.stack([x/(w-1),y/(h-1),(x+y)/(w+h-2)],axis=2)
    ramp[45:83,230:285] = 1
    ramp[100:200,205:355] = (0.36,0.42,0.47)
    original = d/'synthetic.tif'
    Image.fromarray(np.uint8(ramp*255)).save(original)
    original_digest = hashlib.sha256(original.read_bytes()).digest()
    chart = d/'small.tif'
    Image.fromarray(np.uint8(ramp*255)).resize((120,80)).save(chart)
    def develop(src, out, key, paper, push, grain, halo, mode='full', fmt='jpeg', success=True):
        invoke('render',src,out,stocks,key,paper,push,grain,halo,2468,mode,fmt,expect_success=success)
    hashes=set()
    for stock in records:
        out = d/(stock['id']+'.jpg')
        develop(chart,out,stock['id'],stock['paper'],0,stock['grain'],stock['halo'])
        image=rgb(out)
        assert image.shape==(80,120,3) and image.std()>18
        hashes.add(hashlib.sha256(image.tobytes()).digest())
    assert len(hashes)==len(records), 'Non-distinct default outputs'
    matched = set()
    for stock in records:
        out = d/(stock['id']+'-matched.jpg')
        invoke('render',chart,out,stocks,stock['id'],stock['paper'],0,stock['grain'],
               stock['halo'],2468,'full','jpeg','matched')
        matched.add(hashlib.sha256(rgb(out).tobytes()).digest())
    assert len(matched)==len(records), 'Non-distinct Matched outputs'
    full=d/'full.jpg'
    case=('X400','silver',1,62,32)
    develop(original,full,*case)
    snapshot=full.read_bytes()
    develop(original,full,'P400','matte',0,0,0,success=False)
    assert full.read_bytes()==snapshot
    develop(original,d/'repeat.jpg',*case)
    assert np.array_equal(rgb(full),rgb(d/'repeat.jpg'))
    a = rgb(full).astype(float)
    assert np.abs(a[:,:,0]-a[:,:,2]).max()<2
    for zoom,xpos,ypos in [('fit',0.5,0.5),('detail',0.18,0.73),('detail',0,0),('detail',1,1)]:
        name=zoom+str(xpos)
        cache,left,right=(d/(name+s) for s in ['-cache.tif','-left.jpg','-right.jpg'])
        invoke('prepare',original,cache,left,zoom,xpos,ypos)
        develop(cache,right,*case,mode='proof')
        before=rgb(left)
        after=rgb(right).astype(float)
        assert before.shape==after.shape
        for preview in (left,right):
            with Image.open(preview) as encoded:
                assert encoded.format=='JPEG' and len(encoded.layer)==3
                assert all((hfactor,vfactor)==(1,1) for _,hfactor,vfactor,_ in encoded.layer), 'expected 4:4:4 preview'
        if zoom=='detail':
            x0=int((w-352)*xpos+0.5); y0=h-300-int((h-300)*(1-ypos)+0.5)
            delta=np.abs(after-a[y0:y0+300,x0:x0+352])
            assert delta.mean()<2.2 and np.percentile(delta,99)<9, (xpos,ypos,delta.mean(),np.percentile(delta,99))
        else:
            assert after.shape[:2]==(216,352)
    def variant(tag, *params):
        p=d/(tag+'.jpg');develop(original,p,*params);return rgb(p).astype(float)
    base=variant('base','X400','silver',0,0,0)
    warm=variant('warm','X400','fiber',0,0,0)
    assert np.mean(warm[:,:,0]-warm[:,:,2])>2
    pushed=variant('pushed','X400','silver',2,0,0)
    pulled=variant('pulled','X400','silver',-2,0,0)
    assert np.mean(np.abs(pushed-pulled))>4
    textured=variant('grain','X400','silver',0,100,0)
    flat=np.s_[110:190,215:345,0]
    assert textured[flat].std()>base[flat].std()+1
    glow=variant('halo','G200','gloss',0,0,100)
    plain=variant('plain','G200','gloss',0,0,0)
    assert np.max(np.abs(glow[40:88,225:290]-plain[40:88,225:290]))>=5
    tif = d/'wide.tif';develop(original,tif,'P400','matte',0,31,10,fmt='tiff')
    with Image.open(tif) as im:
        assert im.size==(w,h) and min(im.tag_v2[258])==16 and im.info.get('icc_profile')
    assert b'AnfangChrome/1.1.0 engine=spectral' in tif.read_bytes() or 'AnfangChrome/1.1.0 engine=spectral' in subprocess.check_output(['exiftool','-UserComment',str(tif)],text=True)
    develop(original,d/'wrong.tif','X400','projector',0,50,10,fmt='tiff',success=False)
    assert not (d/'wrong.tif').exists()
    assert hashlib.sha256(original.read_bytes()).digest()==original_digest
print('PASS — 48 distinct stocks in Spectral and Matched, synchronized fit/1:1, paper, push/pull, grain, halo, JPEG/TIFF, metadata, collision protection')
