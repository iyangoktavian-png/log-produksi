from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
import math

ROOT = Path("app/src/main/res")
SIZES = {"mdpi":48, "hdpi":72, "xhdpi":96, "xxhdpi":144, "xxxhdpi":192}
NAVY = "#061B45"
BLUE = "#073B83"
GOLD = "#F2BE36"
WHITE = "#FFFFFF"

def font(size):
    candidates = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/liberation2/LiberationSans-Bold.ttf",
    ]
    for path in candidates:
        try:
            return ImageFont.truetype(path, size)
        except OSError:
            pass
    return ImageFont.load_default()

def make_icon(size):
    # Elegant BERKALA wordmark icon: navy, white and gold.
    im = Image.new("RGB", (size, size), NAVY)
    d = ImageDraw.Draw(im)
    s = size
    pad = s * 0.025
    d.rounded_rectangle((pad, pad, s-pad, s-pad), radius=s*.19,
                        fill=NAVY, outline=BLUE, width=max(1, int(s*.025)))

    # Document outline and folded corner.
    x0, y0, x1, y1 = s*.29, s*.13, s*.70, s*.49
    lw = max(2, int(s*.045))
    d.line([(x0,y1),(x0,y0+s*.045),(x1-s*.10,y0+s*.045),
            (x1,y0+s*.14),(x1,y0+s*.24)], fill=WHITE, width=lw, joint="curve")
    d.line([(x1-s*.10,y0+s*.045),(x1-s*.10,y0+s*.14),(x1,y0+s*.14)],
           fill=WHITE, width=max(1,int(s*.025)))
    for yy, ww in [(s*.27,.22),(s*.34,.22),(s*.41,.13)]:
        d.rounded_rectangle((s*.36, yy, s*(.36+ww), yy+s*.025),
                            radius=s*.012, fill=WHITE)

    # Gold sweep separating document and wordmark.
    pts=[]
    for i in range(31):
        t=i/30
        x=s*(.14+.72*t)
        y=s*(.49-.13*math.sin(math.pi*t))
        pts.append((x,y))
    d.line(pts, fill=GOLD, width=max(2,int(s*.035)), joint="curve")

    # Clear, dominant wordmark.
    f=font(max(8,int(s*.145)))
    label="BERKALA"
    box=d.textbbox((0,0),label,font=f)
    while box[2]-box[0] > s*.86 and f.size > 6:
        f=font(f.size-1); box=d.textbbox((0,0),label,font=f)
    tw=box[2]-box[0]; th=box[3]-box[1]
    d.text(((s-tw)/2, s*.565-th/2-box[1]), label, font=f, fill=WHITE)

    # Small gold divider, star and folder mark.
    line_y=s*.735
    d.line((s*.13,line_y,s*.40,line_y), fill=GOLD, width=max(1,int(s*.012)))
    d.line((s*.60,line_y,s*.87,line_y), fill=GOLD, width=max(1,int(s*.012)))
    cx,cy=s*.5,s*.735
    star=[]
    for k in range(10):
        a=-math.pi/2+k*math.pi/5
        r=s*(.045 if k%2==0 else .020)
        star.append((cx+math.cos(a)*r,cy+math.sin(a)*r))
    d.polygon(star, fill=GOLD)
    # Minimal folder silhouette at the base.
    d.rounded_rectangle((s*.30,s*.81,s*.70,s*.91), radius=s*.025, fill=GOLD)
    d.rounded_rectangle((s*.34,s*.785,s*.49,s*.835), radius=s*.018, fill=GOLD)
    return im

for density, size in SIZES.items():
    folder = ROOT / f"mipmap-{density}"
    folder.mkdir(parents=True, exist_ok=True)
    make_icon(size).save(folder / "ic_launcher.png", optimize=True)
