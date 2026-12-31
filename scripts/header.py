#!/usr/bin/env python3
"""Draws the App Store banner: sound comes in from the left, the icon's mic hears it, written lines go out right.

python3 scripts/header.py brand/header/header.svg [safe]   then   rsvg-convert header.svg -o header.png
5244 x 2950 is Apple's one size for the header and for search. The art must stay inside 1402 x 962 at (1921, 660);
"safe" draws that box and the 21:9 crop, for checking.
"""
import math, pathlib, random, re, sys

W, H, CX, CY = 5244, 2950, 2622, 1141
random.seed(7)
mic = (pathlib.Path(__file__).parent.parent / "brand/icon-tile.svg").read_text()
defs = re.search(r"<defs>.*?</defs>", mic, re.S).group(0)
art = mic.split("</defs>", 1)[1].rsplit("</g></svg>", 1)[0]
art = re.sub(r'^<rect width="1024" height="1024" fill="url\(#g\)"/>', "", art)      # the tile's own background
art = re.sub(r'<path d="M(?:220|804|112|912) [^>]*>', "", art)                       # and its rings: ours are wider

out = []
# rings leaving the mic
for i in range(1, 12):
    r = 430 + i * 215
    out.append(f'<circle cx="{CX}" cy="{CY}" r="{r}" fill="none" stroke="#9fd0ff" stroke-width="{max(5, 20 - i)}" opacity="{0.34 * 0.80 ** i:.3f}"/>')
# sound, on the left: bars that swell and settle as they reach the mic
step, x = 74, CX - 400
n = 0
while x > -60:
    d = (CX - x) / (W / 2)
    swell = 0.55 + 0.45 * math.sin(n * 0.5 + 0.6)
    h = 90 + 980 * swell * (0.4 + 0.6 * random.random()) * math.exp(-((d - 0.42) ** 2) / 0.10)
    out.append(f'<rect x="{x - 18:.0f}" y="{CY - h / 2:.0f}" width="36" height="{h:.0f}" rx="18" fill="url(#sound)" opacity="{0.95 - 0.35 * d:.2f}"/>')
    x -= step
    n += 1
# words, on the right: the same sound, written down
left, gap = CX + 430, 176
for row in range(-3, 4):
    y, x, end = CY + row * gap, left, W + 100 if row not in (-1, 3) else W - 900
    while x < end:
        w = random.choice([120, 180, 230, 290, 350, 420])
        live = row == 3 and x + w + 60 >= end
        o = (0.95 if row == 0 else 0.80 - 0.10 * abs(row)) * (1 - 0.35 * (x - left) / (W - left))
        out.append(f'<rect x="{x}" y="{y - 31}" width="{w}" height="62" rx="31" fill="{"#5cc8ff" if live else "#fff"}" opacity="{1 if live else o:.2f}"/>')
        x += w + 60
s = 0.93
box = ""
if "safe" in sys.argv:
    h = W * 1646 / 3840
    box = f'<g fill="none" stroke-width="10"><rect x="1921" y="660" width="1402" height="962" stroke="red"/><rect y="{(H - h) / 2}" width="{W}" height="{h}" stroke="lime"/></g>'
pathlib.Path(sys.argv[1]).write_text(f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">{defs}<defs>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1E88FF"/><stop offset=".5" stop-color="#0f52b4"/><stop offset="1" stop-color="#051f57"/></linearGradient>
<radialGradient id="glow"><stop offset="0" stop-color="#7cc0ff" stop-opacity=".75"/><stop offset="1" stop-color="#7cc0ff" stop-opacity="0"/></radialGradient>
<linearGradient id="sound" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff"/><stop offset="1" stop-color="#8fc7ff"/></linearGradient></defs>
<rect width="{W}" height="{H}" fill="url(#sky)"/>{"".join(out)}
<circle cx="{CX}" cy="{CY}" r="1000" fill="url(#glow)"/>
<g transform="translate({CX - 512 * s} {CY - 575 * s}) scale({s})">{art}</g>{box}</svg>''')
