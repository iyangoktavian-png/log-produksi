from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
import math

ROOT = Path("app/src/main/res")
sizes = {"mdpi":48, "hdpi":72, "xhdpi":96, "xxhdpi":144, "xxxhdpi":192}
for density, size in sizes.items():
    folder = ROOT / f"mipmap-{density}"
    folder.mkdir(parents=True, exist_ok=True)
    im = Image.new("RGBA", (size, size), (0,0,0,0))
    d = ImageDraw.Draw(im)
    m = size * 0.035
    d.ellipse((m,m,size-m,size-m), fill="#064B2B", outline="#F7C600", width=max(2,int(size*.055)))
    d.ellipse((size*.16,size*.16,size*.84,size*.84), outline="#F7C600", width=max(1,int(size*.025)))
    # Simplified food tray and book motif, with the BERKALA initial.
    d.rounded_rectangle((size*.20,size*.47,size*.80,size*.68), radius=size*.06, fill="#F5F1D9", outline="#FFFFFF", width=max(1,int(size*.02)))
    d.ellipse((size*.27,size*.49,size*.42,size*.62), fill="#46A832")
    d.ellipse((size*.43,size*.49,size*.58,size*.62), fill="#FFFFFF")
    d.ellipse((size*.59,size*.49,size*.74,size*.62), fill="#E58A25")
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", max(12,int(size*.34)))
    except OSError:
        font = ImageFont.load_default()
    text = "B"
    box = d.textbbox((0,0), text, font=font, stroke_width=max(1,int(size*.012)))
    tw, th = box[2]-box[0], box[3]-box[1]
    d.text(((size-tw)/2, size*.14-th/2), text, font=font, fill="white", stroke_width=max(1,int(size*.012)), stroke_fill="#064B2B")
    # Gold underline accent
    d.arc((size*.24,size*.70,size*.76,size*.91), start=15, end=165, fill="#F7C600", width=max(1,int(size*.035)))
    im.save(folder / "ic_launcher.png", optimize=True)
