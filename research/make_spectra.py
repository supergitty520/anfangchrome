"""Build a 3-face linear-P3 to nonnegative relative spectra atlas. NumPy, no images.
The CIE inputs and adapted data are credited in AnfangChrome.lrplugin/CIE.txt.
"""
from pathlib import Path
import numpy as np
import hashlib, json, struct
root = Path(__file__).resolve().parents[1]
def table(name):
    f = root/'research'/'cie'/(name+'.csv')
    meta = json.loads(Path(str(f)+'_metadata.json').read_text())
    assert hashlib.sha256(f.read_bytes()).hexdigest() in [v['checksum'] for v in meta['checksums']]
    a = np.loadtxt(f,delimiter=',')
    k = np.arange(380,781,5)
    i = np.searchsorted(a[:,0],k)
    assert np.array_equal(a[i,0],k)
    return a[i,1:]
cmf = table('CIE_xyz_1931_2deg')
light = table('CIE_std_illum_D50')[:,0]
xyz = cmf.T*light
xyz /= xyz[1].sum()
p3 = np.array([[.486570949,.265667693,.198217285],[.228974564,.691738522,.079286914],[0,.045113382,1.043944369]])
B = np.array([[.8951,.2664,-.1614],[-.7502,1.7135,.0367],[.0389,-.0685,1.0296]])
adapt = np.linalg.solve(B, np.diag((B@xyz.sum(1))/(B@p3.sum(1)))@B)
view = np.linalg.solve(adapt@p3,xyz)
assert np.max(abs(view.sum(1)-1))<1e-8
# A partition of unity of Gaussian lobes makes each solution smooth. Coefficients
# need not be <=1: these are relative radiances, not measured reflectances.
wl = np.arange(380,781,5)
basis = np.exp(-.5*((wl[:,None]-np.arange(380,781,15))/14)**2)
basis /= basis.sum(1)[:,None]
A = view@basis
N = 65
u,v = np.meshgrid(np.linspace(0,1,N),np.linspace(0,1,N))
f = np.stack((np.ones_like(u),u,v),axis=-1).reshape(-1,3)
targets = np.vstack([np.roll(f,c,axis=1) for c in range(3)])
# Projected accelerated least squares, regularized towards a flat spectrum.
# A single convention on sector boundaries prevents hue seams.
t, inv = np.unique(targets,axis=0,return_inverse=True)
flat = (t@p3[1])[:,None]
x = np.broadcast_to(flat,(len(t),A.shape[1])).copy()
y=x.copy()
reg=2e-5
step=1/(np.linalg.norm(A,2)**2+reg)
for it in range(180):
    new=np.maximum(y-step*((y@A.T-t)@A+reg*(y-flat)),0)
    y=new+(it/(it+3))*(new-x)
    x=new
spec=(x@basis.T)[inv.ravel()]
err=np.abs(spec@view.T-targets)
assert np.isfinite(spec).all() and spec.min()>=0 and spec.max()<6
assert err.max()<.04 and np.max(abs(spec[N*N-1]-1))<1e-6
print('P3 grid absolute error (median, p99, worst)',np.percentile(err,[50,99,100]))
out=root/'AnfangChrome.lrplugin'/'Spectra.fp81'
with out.open('wb') as b:
    b.write(struct.pack('<8sII',b'FPSPEC01',N,len(wl)))
    for a in (light/100,view,spec):
        b.write(a.astype('<f4').tobytes())
print(out.name,out.stat().st_size,hashlib.sha256(out.read_bytes()).hexdigest())
