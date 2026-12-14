"""Gera as folhas de efeitos da espada, para o jogo só desenhar imagens (sem calcular raios/partículas em tempo real).
Uso: python3 tools/bake_fx.py <sword.json> <pasta de saída>
Saídas:
  warrior_fx.png    2048x384: linha 0 = raios (8 quadros de 256x128), linha 1 = faíscas (8 quadros), linha 2 = brilho da ponta.
                    Nos raios e faíscas a lâmina vai de (48,64) a (208,64): desenhe o quadro girado/escalado sobre a lâmina.
  warrior_trail.png 2560x1280: rastro do golpe, 16 quadros por direção (linhas = direções), células de 160 px cobrindo
                    170 px de mundo, pés em (85,142), igual às células do herói. Também aditivo."""
import json, math, random, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops

sword = json.load(open(sys.argv[1]))
out = sys.argv[2]
SS = 2                      # supersampling
FW, FH = 256, 128           # quadro dos efeitos
BX0, BX1, BY = 48, 208, 64  # lâmina no quadro

def add(a, b):
    return ImageChops.add(a, b)

def glow_layer(draw_fn, blur):
    core = Image.new("RGBA", (FW * SS, FH * SS), (0, 0, 0, 0))
    draw_fn(ImageDraw.Draw(core))
    g = core.filter(ImageFilter.GaussianBlur(blur * SS))
    return core, g

def jag(rng, x0, y0, x1, y1, amp, segs):
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy) or 1.0
    px, py = -dy / L, dx / L
    pts = [(x0, y0)]
    for i in range(1, segs):
        t = i / segs
        o = (rng.random() - 0.5) * 2 * amp * math.sin(math.pi * t)
        pts.append((x0 + dx * t + px * o, y0 + dy * t + py * o))
    pts.append((x1, y1))
    return pts

def bolt_frame(f):
    rng = random.Random(1000 + f)
    cyan, white, violet = (90, 225, 255), (235, 255, 255), (175, 110, 255)
    def draw(d):
        s = SS
        for amp, col, w in ((12, violet, 3.0), (7, cyan, 3.5), (4, white, 2.2)):
            pts = jag(rng, BX0 * s, BY * s, BX1 * s, BY * s, amp * s, 10)
            d.line(pts, fill=col + (255,), width=int(w * s), joint="curve")
        for _ in range(rng.choice((2, 3, 3))):
            t = 0.12 + rng.random() * 0.88
            ox, oy = (BX0 + (BX1 - BX0) * t) * s, BY * s
            a = rng.uniform(0, math.tau)
            ln = rng.uniform(26, 56) * s
            ex, ey = ox + math.cos(a) * ln, oy + math.sin(a) * ln
            pts = jag(rng, ox, oy, ex, ey, 7 * s, 5)
            d.line(pts, fill=white + (255,), width=int(1.8 * s), joint="curve")
            if rng.random() < 0.6:   # ramificação curta
                k = rng.randrange(1, len(pts) - 1)
                b = a + rng.uniform(-0.9, 0.9)
                d.line([pts[k], (pts[k][0] + math.cos(b) * 16 * s, pts[k][1] + math.sin(b) * 16 * s)], fill=cyan + (255,), width=int(1.4 * s))
    core, g = glow_layer(draw, 3.0)
    img = add(add(g, g), core)
    return img.resize((FW, FH), Image.LANCZOS)

def sparks_frame(f, parts):
    cols = [(110, 235, 255), (235, 255, 255), (180, 110, 255)]
    img = Image.new("RGBA", (FW * SS, FH * SS), (0, 0, 0, 0))
    core = ImageDraw.Draw(img)
    for p in parts:
        u = ((f / 8.0) + p["ph"]) % 1.0
        a = math.sin(math.pi * u)
        x = (BX0 + (BX1 - BX0) * p["t"] + p["vx"] * u) * SS
        y = (BY + p["y"] + p["vy"] * u) * SS
        r = max(0.5, p["r"] * (0.4 + 0.6 * a)) * SS
        c = tuple(int(v * a) for v in cols[p["c"]]) + (int(255 * a),)
        core.ellipse([x - r, y - r, x + r, y + r], fill=c)
        if p["streak"]:
            core.line([(x, y), (x - p["vx"] * 0.12 * SS, y - p["vy"] * 0.12 * SS)], fill=c, width=max(1, int(SS)))
    g = img.filter(ImageFilter.GaussianBlur(2.2 * SS))
    return add(add(g, img), g).resize((FW, FH), Image.LANCZOS)

rng = random.Random(7)
parts = [{"t": rng.random() ** 0.8, "y": rng.gauss(0, 20), "vx": rng.uniform(-26, 26), "vy": rng.uniform(-38, 6),
          "ph": rng.random(), "r": rng.uniform(1.2, 3.2), "c": rng.choice((0, 0, 1, 2)), "streak": rng.random() < 0.3} for _ in range(22)]
fx = Image.new("RGBA", (FW * 8, FH * 3), (0, 0, 0, 0))
for f in range(8):
    fx.paste(bolt_frame(f), (f * FW, 0))
    fx.paste(sparks_frame(f, parts), (f * FW, FH))
# brilho da ponta (gradiente radial roxo -> transparente)
yy, xx = np.mgrid[0:FH, 0:FH]
r = np.hypot(xx - FH / 2, yy - FH / 2) / (FH / 2)
a = np.clip(1 - r, 0, 1) ** 2
glow = np.zeros((FH, FH, 4), np.uint8)
glow[..., 0] = (190 * a + 40).clip(0, 255); glow[..., 1] = (140 * a + 20).clip(0, 255); glow[..., 2] = 255
glow[..., 3] = (255 * a).astype(np.uint8)
fx.paste(Image.fromarray(glow, "RGBA"), (0, FH * 2))
fx.save(f"{out}/warrior_fx.png", optimize=True)

# ---- rastro do golpe ----
CELL, WIN, AX, AY, N = 160, 170.0, 85.0, 142.0, 16
k = CELL / WIN
def line_at(d, s):
    colf = 8 + min(7.0, max(0.0, s * 8))
    a = int(math.floor(colf)); fr = colf - a; b = min(15, a + 1)
    A, B = sword[f"{d}_{a}"], sword[f"{d}_{b}"]
    return [v + (w - v) * fr for v, w in zip(A, B)]
def to_cell(x, y):
    return ((x + AX) * k * SS, (y + AY) * k * SS)
trail = Image.new("RGBA", (CELL * N, CELL * 8), (0, 0, 0, 0))
for d in range(8):
    for f in range(N):
        s_now = (f + 1) / N
        layer = Image.new("RGBA", (CELL * SS, CELL * SS), (0, 0, 0, 0))
        dr = ImageDraw.Draw(layer)
        if 0.10 < s_now < 0.97:
            steps = 14
            s0 = max(0.0, s_now - 0.34)
            for i in range(1, steps + 1):
                sa, sb = s0 + (s_now - s0) * (i - 1) / steps, s0 + (s_now - s0) * i / steps
                la, lb = line_at(d, sa), line_at(d, sb)
                age = i / steps                                  # 0 = antigo, 1 = recém-passado
                bA, eA, bB, eB = to_cell(la[0], la[1]), to_cell(la[2], la[3]), to_cell(lb[0], lb[1]), to_cell(lb[2], lb[3])
                # faixa em duas camadas: base ciano e ponta roxa
                mA, mB = ((bA[0] + eA[0]) / 2, (bA[1] + eA[1]) / 2), ((bB[0] + eB[0]) / 2, (bB[1] + eB[1]) / 2)
                dr.polygon([bA, mA, mB, bB], fill=(70, 215, 255, int(110 * age)))
                dr.polygon([mA, eA, eB, mB], fill=(170, 90, 255, int(190 * age)))
                dr.line([eA, eB], fill=(235, 255, 255, int(200 * age)), width=max(1, int(1.6 * SS)))
        soft = layer.filter(ImageFilter.GaussianBlur(1.4 * SS))
        img = add(layer, soft).resize((CELL, CELL), Image.LANCZOS)
        trail.paste(img, (f * CELL, d * CELL))
trail.save(f"{out}/warrior_trail.png", optimize=True)
print("fx ok", fx.size, trail.size)
