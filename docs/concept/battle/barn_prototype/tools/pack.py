# tools/build/*.png -> ../*.webp
import glob,os
from PIL import Image
H=os.path.dirname(os.path.abspath(__file__))
for n in ['near','far','body_*','w_*']:
    for f in glob.glob(f'{H}/build/{n}.png'):
        Image.open(f).save(f'{H}/../{os.path.basename(f)[:-4]}.webp',quality=90,method=6)
