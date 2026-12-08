"""Papyrus repo icons: a topic pictogram painted on a transparent canvas, as SVG + 512 px PNG.
The tile behind it is drawn by whatever shows the icon, so it can follow a light or dark theme.

Usage:  python3 icons.py [-o OUTDIR] [name ...]
        Builds <name>.svg and <name>.png for each named icon (all when none given) into OUTDIR
        (default: current directory), plus sheet.png, a contact sheet at 256 px and 32 px.
Deps:   rsvg-convert (brew install librsvg) for SVG -> PNG, Pillow for the contact sheet.

Adding an icon: write draw_<name>() returning a list of SVG fragments built from the
primitives below (solid, band, node, rule, arrowhead), and register it in ICONS.
"""
import argparse, math, os, subprocess, sys
from PIL import Image, ImageDraw, ImageFont

# ---------------------------------------------------------------- palette
INK, IW = "#3a2f28", 5               # dark-brown ink outline and its width
PAPER, SAGE, BLUE, SALMON = "#e9ddc0", "#a5ae86", "#9cadb5", "#d99a80"
RULE_INK = "#5a4a3e"                 # text rules drawn on paper

FILTER = """
  <filter id="paint" x="-10%" y="-10%" width="120%" height="120%">
    <feTurbulence type="fractalNoise" baseFrequency="0.022" numOctaves="2" seed="7" result="warp"/>
    <feDisplacementMap in="SourceGraphic" in2="warp" scale="7" xChannelSelector="R" yChannelSelector="G" result="wob"/>
    <feTurbulence type="fractalNoise" baseFrequency="0.85" numOctaves="3" seed="3" result="grain"/>
    <feColorMatrix in="grain" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 -0.9 0.62" result="grainA"/>
    <feComposite in="grainA" in2="wob" operator="in" result="grainIn"/>
    <feTurbulence type="fractalNoise" baseFrequency="0.012" numOctaves="3" seed="11" result="blot"/>
    <feColorMatrix in="blot" type="matrix" values="0 0 0 0 0.25  0 0 0 0 0.18  0 0 0 0 0.12  0 0 0 1.1 -0.45" result="blotA"/>
    <feComposite in="blotA" in2="wob" operator="in" result="blotIn"/>
    <feMerge result="painted"><feMergeNode in="wob"/><feMergeNode in="blotIn"/><feMergeNode in="grainIn"/></feMerge>
    <feGaussianBlur in="SourceAlpha" stdDeviation="7"/>
    <feOffset dx="3" dy="8" result="sh"/>
    <feFlood flood-color="#000" flood-opacity="0.45"/><feComposite in2="sh" operator="in" result="shadow"/>
    <feMerge><feMergeNode in="shadow"/><feMergeNode in="painted"/></feMerge>
  </filter>"""


# ---------------------------------------------------------------- primitives
def solid(d, fill, extra=""):
    """Filled shape with an ink outline."""
    return f'<path d="{d}" fill="{fill}" stroke="{INK}" stroke-width="{IW}" stroke-linejoin="round" {extra}/>'


def band(d, colour, w):
    """Painted stroke: an ink edge under a coloured core of width w (>= 13 to survive 32 px)."""
    return (f'<path d="{d}" fill="none" stroke="{INK}" stroke-width="{w + 2 * IW}" stroke-linecap="round" stroke-linejoin="round"/>'
            f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>')


def node(x, y, r, accent=False):
    return solid(circle(x, y, r), SALMON if accent else PAPER)


def rule(x1, y, x2, w=8):
    return f'<path d="M{x1},{y} H{x2}" stroke="{RULE_INK}" stroke-width="{w}" stroke-linecap="round" opacity="0.85"/>'


def ink(d, w=14):
    return f'<path d="{d}" fill="none" stroke="{INK}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>'


def arrowhead(p, angle, fill=PAPER, size=30):
    """Triangle with its tip `size` ahead of p along `angle` (degrees, screen coords)."""
    t, n = math.radians(angle), math.radians(angle + 90)
    tip = (p[0] + size * math.cos(t), p[1] + size * math.sin(t))
    b1 = (p[0] + 0.8 * size * math.cos(n), p[1] + 0.8 * size * math.sin(n))
    b2 = (p[0] - 0.8 * size * math.cos(n), p[1] - 0.8 * size * math.sin(n))
    return solid(f"M{pt(b1)} L{pt(tip)} L{pt(b2)} Z", fill)


def circle(x, y, r):
    return f"M{x - r},{y} a{r},{r} 0 1,0 {2 * r},0 a{r},{r} 0 1,0 {-2 * r},0 Z"


def ellipse(x, y, rx, ry):
    return f"M{x - rx},{y} a{rx},{ry} 0 1,0 {2 * rx},0 a{rx},{ry} 0 1,0 {-2 * rx},0 Z"


def rrect(x, y, w, h, r):
    return (f"M{x + r},{y} H{x + w - r} Q{x + w},{y} {x + w},{y + r} V{y + h - r} Q{x + w},{y + h} {x + w - r},{y + h} "
            f"H{x + r} Q{x},{y + h} {x},{y + h - r} V{y + r} Q{x},{y} {x + r},{y} Z")


def pt(p):
    return f"{p[0]:.1f},{p[1]:.1f}"


def clipped(cid, clip_d, parts, outline_fill="none"):
    """Draw parts inside clip_d, then the clip shape's ink outline on top."""
    return [f'<clipPath id="{cid}"><path d="{clip_d}"/></clipPath><g clip-path="url(#{cid})">{"".join(parts)}</g>',
            solid(clip_d, outline_fill)]


# ---------------------------------------------------------------- icons
def draw_git_auto_commit():
    out = [band("M150,430 V200", SAGE, 18),
           band("M150,405 C150,345 280,360 280,300 V285", SAGE, 18),
           node(150, 405, 24), node(280, 285, 24), node(150, 310, 24),
           node(150, 196, 30, accent=True)]                     # the new commit
    bub = ("M262,82 H408 Q446,82 446,120 V196 Q446,234 408,234 H290 L214,262 L246,228 "
           "Q224,218 224,196 V120 Q224,82 262,82 Z")
    out.append(solid(bub, PAPER))
    out += [rule(262, 124 + i * 36, x2) for i, x2 in enumerate((404, 386, 344))]
    return out


def draw_timers():
    out = []
    x, y, w, h = 84, 120, 300, 290
    out.append(solid(rrect(x, y, w, h, 26), PAPER))
    out.append(solid(f"M{x + 26},{y} H{x + w - 26} Q{x + w},{y} {x + w},{y + 26} V{y + 70} H{x} V{y + 26} Q{x},{y} {x + 26},{y} Z", SALMON))
    for rx in (x + 80, x + w - 80):
        out.append(solid(rrect(rx - 13, y - 34, 26, 64, 13), BLUE))
    cw, ch = 48, 40
    for r in range(4):
        for c in range(5):
            cx0, cy0 = x + 28 + c * (cw + 6), y + 92 + r * (ch + 8)
            marked = (r * 5 + c) % 3 == 1
            if cx0 > 300 and cy0 > 290:
                continue
            out.append(f'<rect x="{cx0}" y="{cy0}" width="{cw}" height="{ch}" rx="5" fill="{SAGE if marked else "none"}" '
                       f'stroke="{INK}" stroke-width="3" opacity="{1 if marked else 0.45}"/>')
    cx, cy, R = 370, 372, 74
    out.append(f'<circle cx="{cx}" cy="{cy}" r="{R + 26}" fill="{BLUE}" stroke="{INK}" stroke-width="{IW}"/>')
    for a0 in (200, 20):
        a1 = a0 + 125
        p0 = (cx + R * math.cos(math.radians(a0)), cy + R * math.sin(math.radians(a0)))
        p1 = (cx + R * math.cos(math.radians(a1)), cy + R * math.sin(math.radians(a1)))
        out.append(band(f"M{pt(p0)} A{R},{R} 0 0,1 {pt(p1)}", PAPER, 22))
        out.append(arrowhead(p1, a1 + 90, size=34))
    return out


def blade(P, T, w):
    d = (T[0] - P[0], T[1] - P[1])
    L = math.hypot(*d)
    u = (d[0] / L, d[1] / L)
    n = (-u[1], u[0])
    a = (P[0] + n[0] * w, P[1] + n[1] * w)
    b = (P[0] - n[0] * w * 0.35, P[1] - n[1] * w * 0.35)
    back = (P[0] - u[0] * 26, P[1] - u[1] * 26)
    return f"M{pt(back)} L{pt(a)} Q{pt((T[0] + n[0] * w * 0.5, T[1] + n[1] * w * 0.5))} {pt(T)} L{pt(b)} Z"


def draw_git_prune():
    out = [band("M160,440 V150", SAGE, 18),
           band("M160,400 C160,340 96,350 96,300 V292", SAGE, 18),
           band("M160,262 C160,208 220,196 286,196", SAGE, 18)]
    out += [node(160, y, 24) for y in (420, 330, 160)]
    out.append(node(96, 292, 22))
    out.append('<g transform="translate(36 92) rotate(55 372 196)">'
               + band("M330,196 H396", SAGE, 18) + node(412, 196, 22) + "</g>")   # severed piece
    P = (318, 262)
    for T, H in (((276, 132), (392, 384)), ((372, 140), (262, 388))):
        out.append(solid(blade(P, T, 20), BLUE))
        k = 26 / math.dist(P, H)   # handle ends inside the ring's body, clear of the hole
        out.append(band(f"M{pt(P)} L{pt((H[0] + (P[0] - H[0]) * k, H[1] + (P[1] - H[1]) * k))}", SALMON, 16))
        out.append(solid(circle(*H, 36) + " " + circle(*H, 17), SALMON, 'fill-rule="evenodd"'))   # ring
    out.append(f'<circle cx="{P[0]}" cy="{P[1]}" r="11" fill="{PAPER}" stroke="{INK}" stroke-width="4"/>')
    return out


def draw_tg():
    # paper plane: top wing, far wing, folded keel
    return [solid("M84,250 L436,92 L246,318 Z", PAPER),
            solid("M436,92 L336,414 L246,318 Z", BLUE),
            solid("M246,318 L230,414 L294,364 Z", SAGE),
            f'<path d="M436,92 L246,318" stroke="{INK}" stroke-width="{IW}" stroke-linecap="round"/>']


def draw_nblm():
    x, y, w, h = 116, 84, 284, 348
    out = [solid(rrect(x, y, w, h, 26), PAPER),
           solid(f"M{x + 26},{y} H{x + 58} V{y + h} H{x + 26} Q{x},{y + h} {x},{y + h - 26} V{y + 26} Q{x},{y} {x + 26},{y} Z", SALMON),
           f'<path d="M{x + w - 14},{y + 36} V{y + 120}" stroke="{BLUE}" stroke-width="22" stroke-linecap="butt"/>']
    for i, hh in enumerate((70, 150, 220, 140, 84)):
        bx = 220 + i * 38
        out.append(band(f"M{bx},{258 - hh / 2} V{258 + hh / 2}", SAGE, 20))
    return out


def draw_typst_studio():
    out = [solid("M96,86 H300 L348,134 V420 Q348,430 338,430 H106 Q96,430 96,420 Z", PAPER),
           solid("M300,86 V134 H348 Z", SAGE)]
    out += [rule(132, y, x2, 10) for y, x2 in ((150, 260), (196, 300), (240, 230), (284, 270))]
    nib = (solid("M0,-128 C34,-86 58,-40 58,0 L42,66 H-42 L-58,0 C-58,-40 -34,-86 0,-128 Z " + circle(0, -26, 11),
                 BLUE, 'fill-rule="evenodd"')   # breather hole cut through
           + ink("M0,-122 V-37", 8)
           + solid(rrect(-48, 66, 96, 56, 14), SALMON))
    out.append(f'<g transform="translate(352 286) rotate(-135)">{nib}</g>')
    return out


def page(x, y, w, h, fill, rules=3, head=None):
    out = [solid(rrect(x, y, w, h, 18), fill)]
    if head:
        out.append(solid(f"M{x + 18},{y} H{x + w - 18} Q{x + w},{y} {x + w},{y + 18} V{y + 46} H{x} V{y + 18} Q{x},{y} {x + 18},{y} Z", head))
    top = y + (82 if head else 50)
    out += [rule(x + 28, top + i * 40, x + w - 28 - (i % 2) * 40) for i in range(rules)]
    return out


def draw_notion_sync():
    out = page(84, 84, 196, 236, PAPER, head=SALMON) + page(234, 192, 196, 236, PAPER, head=SAGE)
    out.append(band("M296,124 Q384,112 396,168", BLUE, 20))
    out.append(arrowhead((396, 168), 80, BLUE, 32))
    out.append(band("M218,392 Q128,404 116,348", BLUE, 20))
    out.append(arrowhead((116, 348), 260, BLUE, 32))
    return out



def draw_vault_organizer():
    return page(104, 92, 212, 244, PAPER, head=BLUE) + page(200, 166, 212, 244, PAPER, head=SAGE)

def draw_aiusage():
    out = []
    for i, top in enumerate((280, 196, 112)):
        out.append(solid(rrect(84 + i * 72, top, 58, 420 - top, 12), (SAGE, BLUE, SAGE)[i]))
    cx, rx, ry = 352, 80, 26
    for i in range(4):
        yy = 398 - i * 36
        out.append(solid(f"M{cx - rx},{yy} V{yy + 24} A{rx},{ry} 0 0,0 {cx + rx},{yy + 24} V{yy} Z", SALMON))
        out.append(solid(ellipse(cx, yy, rx, ry), PAPER))
    out.append(solid(ellipse(cx, 290, 46, 13), "none", 'opacity="0.6"'))
    return out


def draw_notion_slides():
    out = [band("M256,320 L176,440", BLUE, 18), band("M256,320 L336,440", BLUE, 18),
           band("M256,320 V430", BLUE, 18), band("M256,104 V72", BLUE, 16),
           solid(rrect(80, 96, 352, 236, 20), PAPER)]
    cx, cy, r = 186, 214, 66
    out.append(solid(circle(cx, cy, r), SAGE))
    out.append(solid(f"M{cx},{cy} V{cy - r} A{r},{r} 0 0,1 {cx + r},{cy} Z", SALMON))
    out += [rule(290, 170 + i * 44, x2, 10) for i, x2 in enumerate((396, 372, 396))]
    return out


def draw_chrome_time_clock():
    out = [solid(rrect(76, 92, 300, 250, 22), PAPER),
           solid("M98,92 H354 Q376,92 376,114 V150 H76 V114 Q76,92 98,92 Z", SALMON)]
    out += [solid(circle(108 + i * 30, 121, 9), PAPER) for i in range(3)]
    out += [rule(106, 196 + i * 40, x2, 10) for i, x2 in enumerate((260, 230, 200))]
    cx, cy = 340, 340
    out.append(solid(circle(cx, cy, 104), BLUE))
    out.append(solid(circle(cx, cy, 80), PAPER))
    for a in range(0, 360, 90):
        x, y = cx + 64 * math.cos(math.radians(a)), cy + 64 * math.sin(math.radians(a))
        out.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="6" fill="{INK}"/>')
    out.append(ink(f"M{cx},{cy} V{cy - 50}", 14))
    out.append(ink(f"M{cx},{cy} L{cx + 40},{cy + 26}", 14))
    out.append(solid(circle(cx, cy, 10), SALMON))
    return out


def draw_wordmark():
    out = [solid(rrect(72, 92, 368, 328, 26), PAPER),
           solid("M98,92 H414 Q440,92 440,118 V150 H72 V118 Q72,92 98,92 Z", SAGE),
           ink("M108,196 L132,214 L108,232", 12)]
    # block-art banner: three rows of chunky pixels, like a TAAG font in the terminal
    rows = ("XXXXXXX..", "XXXXXXXXX", "XXXXX....")
    cols = (SALMON, BLUE, SAGE)
    s = 34
    for r, row in enumerate(rows):
        for c, ch in enumerate(row):
            if ch == "X":
                out.append(f'<rect x="{106 + c * s}" y="{256 + r * s}" width="{s - 3}" height="{s - 3}" rx="3" '
                           f'fill="{cols[r]}" stroke="{INK}" stroke-width="3"/>')
    out.append(f'<rect x="152" y="196" width="22" height="36" fill="{INK}" opacity="0.85"/>')
    return out


def draw_dash_prometheus():
    flame = ("M256,64 C300,118 360,158 348,222 C340,262 300,276 256,276 "
             "C212,276 172,262 164,222 C154,168 206,150 214,104 C232,128 246,108 256,64 Z")
    core = "M256,150 C280,180 304,204 294,236 C288,256 272,262 256,262 C240,262 222,256 218,236 C212,206 240,190 256,150 Z"
    return [solid("M234,300 H278 L266,444 Q256,454 246,444 Z", BLUE),
            solid(flame, SALMON), solid(core, PAPER),
            solid("M180,262 H332 L300,316 H212 Z", SAGE)]


def draw_pyvrt():
    field = "M92,150 L384,92 L436,364 L126,424 Z"
    zones = [f'<path d="M0,0 H512 V512 H0 Z" fill="{SAGE}"/>',
             f'<path d="M0,230 C120,180 220,290 512,190 V512 H0 Z" fill="{PAPER}"/>',
             f'<path d="M0,330 C150,290 260,380 512,290 V512 H0 Z" fill="{SALMON}"/>',
             ink("M0,230 C120,180 220,290 512,190", 5), ink("M0,330 C150,290 260,380 512,290", 5)]
    zones += [f'<path d="M{x},0 V512" stroke="{INK}" stroke-width="3" opacity="0.35"/>' for x in range(124, 440, 52)]
    zones += [f'<path d="M0,{y} H512" stroke="{INK}" stroke-width="3" opacity="0.35"/>' for y in range(120, 440, 52)]
    out = clipped("field", field, zones)
    out += [node(x, y, 15) for x, y in ((170, 186), (320, 150), (236, 296), (366, 290), (196, 386))]
    return out


def draw_qlgis():
    out = [solid("M84,132 L176,100 L176,380 L84,412 Z", PAPER),
           solid("M176,100 L268,132 L268,412 L176,380 Z", SAGE),
           solid("M268,132 L360,100 L360,380 L268,412 Z", PAPER),
           band("M112,340 C150,300 180,330 220,270 S300,220 330,170", SALMON, 14)]
    out.append(band("M386,358 L432,410", SALMON, 28))
    out.append(solid(circle(334, 300, 82), PAPER))
    out.append(solid(circle(334, 300, 60), BLUE))
    out.append(f'<path d="M300,272 Q312,252 336,248" stroke="{PAPER}" stroke-width="10" fill="none" stroke-linecap="round"/>')
    return out


def draw_agent_plugin_template():
    piece = ("M130,150 H200 C200,110 210,88 240,88 C270,88 280,110 280,150 H350 V220 C390,220 412,230 412,260 "
             "C412,290 390,300 350,300 V370 H280 C280,330 270,318 240,318 C210,318 200,330 200,370 H130 Z")
    return [f'<g transform="translate(-15 27)">{solid(piece, SAGE)}</g>']


def draw_ask_maurice():
    out = [band("M190,368 V444", SALMON, 34),
           solid(ellipse(190, 236, 116, 140), SALMON),
           solid(ellipse(190, 236, 88, 112), BLUE),
           f'<path d="M140,186 Q156,150 192,140" stroke="{PAPER}" stroke-width="14" fill="none" stroke-linecap="round"/>']
    bub = "M326,74 H410 Q444,74 444,108 V164 Q444,198 410,198 H346 L292,232 L312,196 Q292,188 292,164 V108 Q292,74 326,74 Z"
    out.append(solid(bub, PAPER))
    out += [rule(320, 118 + i * 36, x2, 10) for i, x2 in enumerate((412, 380))]
    return out


def draw_launchpad_status_grid():
    out = [solid(rrect(84, 84, 344, 344, 40), BLUE)]
    state = ("SPSP", "PSXP", "SXPS", "PPSX")
    fill = {"S": SAGE, "P": PAPER, "X": SALMON}
    for r, row in enumerate(state):
        for c, ch in enumerate(row):
            out.append(f'<rect x="{112 + c * 76}" y="{112 + r * 76}" width="62" height="62" rx="12" '
                       f'fill="{fill[ch]}" stroke="{INK}" stroke-width="4"/>')
    return out


def draw_maurice_tools():
    out = [band("M108,214 Q108,320 210,320 Q312,320 312,214", PAPER, 18),
           band("M210,330 V418", PAPER, 18), band("M156,428 H264", PAPER, 18),
           solid(rrect(150, 76, 120, 210, 60), SALMON)]
    out += [ink(f"M176,{y} H244", 7) for y in (140, 172, 204)]
    out.append(solid(rrect(318, 168, 122, 160, 16), PAPER))
    out += [rule(340, 208 + i * 36, x2, 10) for i, x2 in enumerate((418, 400, 418))]
    return out


def draw_trial_results_tracker():
    out = [solid(rrect(96, 104, 256, 324, 24), BLUE),
           solid(rrect(120, 136, 208, 270, 12), PAPER),
           solid(rrect(170, 80, 108, 52, 16), SAGE),
           band("M158,280 L206,328 L292,222", SAGE, 24),
           solid(circle(368, 364, 76), SALMON),
           solid("M336,318 H400 L376,364 L400,410 H336 L360,364 Z", PAPER),
           solid("M346,404 L368,378 L390,404 Z", SALMON)]
    return out


def draw_dna():
    def strand(phase):
        pts = []
        for i in range(61):
            t = i / 60
            y = 84 + t * 344
            x = 256 + 92 * math.sin(t * 2.4 * math.pi + phase)
            pts.append((x, y))
        return "M" + " L".join(pt(p) for p in pts)
    out = []
    for i in range(1, 12):
        t = i / 12
        y = 84 + t * 344
        dx = 92 * math.sin(t * 2.4 * math.pi)
        if abs(dx) > 24:
            out.append(band(f"M{256 - dx:.1f},{y:.1f} H{256 + dx:.1f}", PAPER, 10))
    out.append(band(strand(math.pi), BLUE, 22))
    out.append(band(strand(0), SALMON, 22))
    return out


def draw_saraikeestra_com():
    out = [solid(rrect(226, 72, 60, 372, 30), BLUE)]
    out += [ink(f"M232,{y} H280", 6) for y in range(110, 440, 36)]
    lobe = "M244,326 C232,384 176,398 146,362 C118,328 120,242 146,196 C166,160 204,162 216,200 C226,234 248,280 244,326 Z"
    out.append(solid(lobe, SALMON))
    out.append(f'<g transform="translate(512 0) scale(-1 1)">{solid(lobe, SALMON)}</g>')
    out.append(solid(rrect(214, 300, 84, 44, 20), SALMON))
    return out


def draw_terrikus():
    block = rrect(88, 210, 336, 222, 26)
    layers = [f'<path d="M0,0 H512 V512 H0 Z" fill="{BLUE}"/>',
              f'<path d="M0,0 H512 V372 C400,392 300,352 200,380 C140,396 80,370 0,380 Z" fill="{PAPER}"/>',
              f'<path d="M0,0 H512 V300 C420,318 340,284 250,308 C170,328 100,294 0,306 Z" fill="{SALMON}"/>',
              f'<path d="M0,0 H512 V246 C400,256 300,238 200,252 C140,260 80,244 0,250 Z" fill="{SAGE}"/>',
              ink("M0,380 C80,370 140,396 200,380 C300,352 400,392 512,372", 5),
              ink("M0,306 C100,294 170,328 250,308 C340,284 420,318 512,300", 5),
              ink("M0,250 C80,244 140,260 200,252 C300,238 400,256 512,246", 5)]
    layers += [solid(ellipse(x, y, rx, ry), PAPER) for x, y, rx, ry in ((160, 340, 18, 12), (330, 336, 22, 14), (250, 410, 16, 10))]
    out = clipped("soil", block, layers)
    out.append(band("M256,214 V118", SAGE, 16))
    out.append(solid("M256,150 C224,150 190,134 176,96 C214,90 250,110 256,150 Z", SAGE))
    out.append(solid("M256,128 C282,124 318,104 330,72 C294,68 262,90 256,128 Z", SAGE))
    return out


def draw_chrome_annotate():
    out = [solid(rrect(64, 92, 330, 290, 22), PAPER),
           solid("M86,92 H372 Q394,92 394,114 V150 H64 V114 Q64,92 86,92 Z", BLUE)]
    out += [solid(circle(96 + i * 30, 121, 9), PAPER) for i in range(3)]
    out += [rule(96, 196 + i * 40, x2, 10) for i, x2 in enumerate((250, 300, 220, 280))]
    out.append(f'<rect x="88" y="222" width="236" height="52" rx="8" fill="{SALMON}" fill-opacity="0.35" '
               f'stroke="{SALMON}" stroke-width="10" stroke-dasharray="22 12"/>')
    out.append(solid(circle(324, 222, 26), SALMON))
    out.append(ink("M318,212 V234", 8))
    note = "M300,300 H440 Q452,300 452,312 V412 L414,450 H312 Q300,450 300,438 Z"
    out.append(solid(note, SAGE))
    out.append(solid("M452,412 L414,412 L414,450 Z", PAPER))
    out += [rule(320, 336 + i * 30, x2, 8) for i, x2 in enumerate((428, 410, 380))]
    return out


def draw_drift():
    out = [solid("M56,440 L56,330 C130,280 190,300 256,340 C320,380 390,360 456,300 L456,440 Z", SAGE),
           solid("M56,440 L56,390 C140,350 230,390 300,400 C370,410 420,380 456,370 L456,440 Z", BLUE)]
    for i, (y, c) in enumerate(((150, PAPER), (205, SALMON), (260, PAPER))):
        out.append(band(f"M86,{y} C146,{y - 50} 206,{y + 50} 266,{y} S386,{y - 50} 426,{y}", c, 18 if i != 1 else 22))
    out.append(node(426, 205, 22, accent=True))
    return out


def draw_outlook_markdown():
    # a mail turning into a text page: envelope, down arrow, ruled sheet
    out = page(236, 214, 216, 236, SAGE, rules=4)
    out += [solid(rrect(60, 70, 300, 200, 20), PAPER),
            solid("M60,90 L210,190 L360,90", BLUE, 'fill-opacity="0.9"')]
    out.append(band("M120,262 C120,350 150,380 196,380", SALMON, 22))
    out.append(arrowhead((200, 380), 0, SALMON, 44))
    return out


def draw_obsidian_plugins():
    # An Obsidian-style crystal with a plug: small plugins for the vault.
    out = [solid("M206,70 L340,150 L360,322 L250,442 L132,352 L118,190 Z", BLUE),
           solid("M206,70 L250,260 L118,190 Z", PAPER),
           solid("M250,260 L360,322 L250,442 Z", SAGE),
           ink("M206,70 L250,260 L132,352", 6), ink("M250,260 L340,150", 6)]
    out += [band("M342,330 H438", SALMON, 18), band("M342,384 H438", SALMON, 18),
            solid(rrect(296, 300, 66, 114, 16), SALMON)]
    return [f'<g transform="translate(-22 0)">{"".join(out)}</g>']


def draw_asn():
    # a bank statement with a price tag hung over its rows
    return page(92, 64, 264, 384, PAPER, rules=6, head=SAGE) + [
            solid("M232,262 L392,262 L444,316 L392,370 L232,370 Z", SALMON),
            solid(circle(398, 316, 14), PAPER),
            rule(262, 302, 352), rule(262, 334, 326)]


ICONS = {
    "git-auto-commit": draw_git_auto_commit, "git-prune": draw_git_prune, "timers": draw_timers,
    "tg": draw_tg, "nblm": draw_nblm, "typst-studio": draw_typst_studio, "notion-sync": draw_notion_sync,
    "aiusage": draw_aiusage, "notion-slides": draw_notion_slides, "chrome-time-clock": draw_chrome_time_clock,
    "wordmark": draw_wordmark, "dash-prometheus": draw_dash_prometheus, "pyVRT": draw_pyvrt, "QLGIS": draw_qlgis,
    "agent-plugin-template": draw_agent_plugin_template,
    "ask-maurice": draw_ask_maurice, "launchpad-status-grid": draw_launchpad_status_grid,
    "maurice-tools": draw_maurice_tools, "trial-results-tracker": draw_trial_results_tracker,
    "dna": draw_dna, "saraikeestra.com": draw_saraikeestra_com, "terrikus": draw_terrikus,
    "chrome-annotate": draw_chrome_annotate, "drift": draw_drift,
    "outlook-markdown": draw_outlook_markdown, "vault-organizer": draw_vault_organizer, "obsidian-plugins": draw_obsidian_plugins,
    "asn": draw_asn,
}


def svg(draw):
    body = "\n  ".join(draw())
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <defs>{FILTER}</defs>
  <g filter="url(#paint)">
  {body}
  </g>
</svg>
"""


def sheet(pngs, path):
    try:
        font = ImageFont.truetype(os.path.expanduser("~/Library/Fonts/InterVariable.ttf"), 18)
    except OSError:
        font = ImageFont.load_default()
    T, G, COLS = 256, 24, 6
    n = len(pngs)
    rows = math.ceil(n / COLS)
    cell_h = T + 30 + 32 + 128 + 24
    im = Image.new("RGB", (G + COLS * (T + G), G + rows * cell_h), "#f2f1ee")
    dr = ImageDraw.Draw(im)
    for i, (name, p) in enumerate(pngs.items()):
        x, y = G + (i % COLS) * (T + G), G + (i // COLS) * cell_h
        ic = Image.open(p).convert("RGBA")
        big = ic.resize((T, T), Image.LANCZOS)
        im.paste(big, (x, y), big)
        dr.text((x + T // 2, y + T + 22), name, fill="#222", font=font, anchor="ms")
        t32 = ic.resize((32, 32), Image.LANCZOS)          # actual 32 px, then the same pixels at 4x
        im.paste(t32, (x + 8, y + T + 30 + 48), t32)
        z = t32.resize((128, 128), Image.NEAREST)
        im.paste(z, (x + 64, y + T + 30), z)
    im.save(path)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("names", nargs="*", help=f"icons to build (default all): {', '.join(ICONS)}")
    ap.add_argument("-o", "--out", default=".", help="output directory (default: .)")
    a = ap.parse_args(argv)
    unknown = [n for n in a.names if n not in ICONS]
    if unknown:
        sys.exit(f"unknown icon(s): {', '.join(unknown)}")
    os.makedirs(a.out, exist_ok=True)
    pngs = {}
    for name in a.names or ICONS:
        sp, pp = os.path.join(a.out, f"{name}.svg"), os.path.join(a.out, f"{name}.png")
        with open(sp, "w") as f:
            f.write(svg(ICONS[name]))
        subprocess.run(["rsvg-convert", "-w", "512", "-h", "512", sp, "-o", pp], check=True)
        pngs[name] = pp
    sheet(pngs, os.path.join(a.out, "sheet.png"))
    print(f"{len(pngs)} icon(s) + sheet.png -> {os.path.abspath(a.out)}")


if __name__ == "__main__":
    main()
