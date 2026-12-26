"""Print the centre sRGB samples used in Collection 02. Only synthetic data."""
from pathlib import Path
from tempfile import TemporaryDirectory
from subprocess import run
from PIL import Image, ImageCms

plugin = Path(__file__).resolve().parents[1] / 'AnfangChrome.lrplugin'
swatches = [(32, 32, 32), (128, 128, 128), (224, 224, 224), (180, 90, 75),
            (86, 128, 94), (80, 128, 185), (216, 164, 121), (235, 219, 188)]
chart = Image.new('RGB', (4, 2))
chart.putdata(swatches)
chart = chart.resize((512, 256), Image.Resampling.NEAREST)
icc = ImageCms.ImageCmsProfile(ImageCms.createProfile('sRGB')).tobytes()
centres = [(192, 64), (192, 192), (448, 64)]

def samples(im):
    return [im.getpixel(p) for p in centres]

with TemporaryDirectory(prefix='ac-portra-') as tmp:
    src = Path(tmp) / 'chart.tif'
    chart.save(src, icc_profile=icc)
    print('sRGB · neutral, blue, red')
    print('Input', samples(chart))
    for key in ('P160', 'P400', 'P800'):
        dest = Path(tmp) / (key + '.jpg')
        run([plugin / 'film-render', 'render', src, dest, plugin / 'Stocks.tsv',
             key, 'matte', '0', '0', '0', '42071', 'full', 'jpeg', 'matched'], check=True)
        with Image.open(dest) as image:
            print(key, samples(image.convert('RGB')))
