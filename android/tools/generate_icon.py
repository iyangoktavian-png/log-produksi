from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
import math

ROOT = Path("app/src/main/res")
SIZES = {"mdpi":48, "hdpi":72, "xhdpi":96, "xxhdpi":144, "xxxhdpi":192}
NAVY = "#071D49"
GOLD = "#D7A83E"
PALE = "#EAF2F2"
WHITE = "#FFFFFF"

def font(path, size):
    try:
        return ImageFont.truetype(path, size)
    except OSError:
        return ImageFont.load_default()

def make_icon(size):
    im = Image.new("RGB", (size, size), NAVY)
    d = ImageDraw.Draw(im)
    # Round seal and layered gold border, matching the supplied BERKALA reference.
    pad = size * 0.035
    d.ellipse((pad, pad, size-pad, size-pad), fill=NAVY, outline="#6B4B17", width=max(1, int(size*.045)))
    d.ellipse((pad*1.8, pad*1.8, size-pad*1.8, size-pad*1.8), outline=GOLD, width=max(1, int(size*.035)))
    d.ellipse((size*.13, size*.13, size*.87, size*.87), outline="#F1D58A", width=max(1, int(size*.018)))
    # Compact golden Garuda-inspired wings and body (symbolic, not a detailed state emblem).
    cx, cy = size*.5, size*.38
    wing_l = [(cx-size*.035,cy),(cx-size*.17,cy-size*.10),(cx-size*.34,cy-size*.13),(cx-size*.29,cy-size*.04),(cx-size*.37,cy-size*.04),(cx-size*.26,cy+size*.035),(cx-size*.34,cy+size*.07),(cx-size*.16,cy+size*.075)]
    wing_r = [(size-x,y) for x,y in wing_l]
    d.polygon(wing_l, fill=GOLD)
    d.polygon(wing_r, fill=GOLD)
    d.ellipse((cx-size*.045,cy-size*.10,cx+size*.045,cy+size*.10), fill="#F3C95C")
    d.polygon([(cx-size*.02,cy-size*.11),(cx+size*.07,cy-size*.15),(cx+size*.045,cy-size*.08)], fill="#F3C95C")
    # Small shield and star accent.
    d.rounded_rectangle((size*.405,size*.36,size*.595,size*.49), radius=size*.018, fill="#B51F2B", outline=WHITE, width=max(1,int(size*.008)))
    star=[]
    for k in range(10):
        a=-math.pi/2+k*math.pi/5
        r=size*(.052 if k%2==0 else .023)
        star.append((cx+math.cos(a)*r, size*.535+math.sin(a)*r))
    d.polygon(star, fill=GOLD)
    # BERKALA wordmark is the dominant readable feature at launcher size.
    f=font("/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf", max(9,int(size*.205)))
    label="BERKALA"
    box=d.textbbox((0,0),label,font=f,stroke_width=max(1,int(size*.012)))
    tw=box[2]-box[0]; th=box[3]-box[1]
    x=(size-tw)/2; y=size*.60-th/2-box[1]
    d.rounded_rectangle((size*.045,size*.565,size*.955,size*.735), radius=size*.035, fill=NAVY, outline=WHITE, width=max(1,int(size*.012)))
    d.text((x,y),label,font=f,fill="#F4C64E",stroke_width=max(1,int(size*.012)),stroke_fill=NAVY)
    # Tiny green leaf pair at the base echoes the reference artwork.
    d.ellipse((size*.37,size*.78,size*.49,size*.87), fill="#73C94B")
    d.ellipse((size*.51,size*.78,size*.63,size*.87), fill="#73C94B")
    return im

for density, size in SIZES.items():
    folder = ROOT / f"mipmap-{density}"
    folder.mkdir(parents=True, exist_ok=True)
    make_icon(size).save(folder / "ic_launcher.png", optimize=True)
