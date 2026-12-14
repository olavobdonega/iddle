"""Monta assets/sprites/warrior_combined.png a partir dos PNGs de tools/bake_warrior.gd.
Uso: python3 tools/bake_warrior.py <pasta dos quadros> <saida.png> [celula] [janela] [ancora_x] [ancora_y]
Padrão: celulas de 192 px cobrindo 192 px de mundo (3072 x 1536). Para mais resolução, p.ex.:
  ... 256 170 85 142   -> celulas de 256 px cobrindo 170 px de mundo (4096 x 2048), pés em (85, 142) do mundo.
16 colunas x 8 linhas: corrida 0-7, ataque 8-15. Os quadros brutos têm 768 px = 192 px de mundo (4 px por px de mundo)."""
import sys
import numpy as np
from PIL import Image

src, dst = sys.argv[1], sys.argv[2]
CELL = int(sys.argv[3]) if len(sys.argv) > 3 else 192
WINDOW = float(sys.argv[4]) if len(sys.argv) > 4 else 192.0
AX = float(sys.argv[5]) if len(sys.argv) > 5 else 96.0
AY = float(sys.argv[6]) if len(sys.argv) > 6 else 151.2
RAW = 768 / 192.0   # px bruto por px de mundo
box = (round((96.0 - AX) * RAW), round((151.2 - AY) * RAW), round((96.0 - AX + WINDOW) * RAW), round((151.2 - AY + WINDOW) * RAW))
atlas = Image.new("RGBA", (CELL * 16, CELL * 8), (0, 0, 0, 0))
for d in range(8):
    for c in range(16):
        im = Image.open(f"{src}/{d}_{c:02d}.png").convert("RGBA")
        full = Image.new("RGBA", (768 + 800, 768 + 800), (0, 0, 0, 0))
        full.paste(im, (400, 400))
        im = full.crop((box[0] + 400, box[1] + 400, box[2] + 400, box[3] + 400))
        a = np.asarray(im).astype(np.float32) / 255.0
        a[..., :3] *= a[..., 3:4]  # alfa pré-multiplicado: sem halo escuro ao reduzir
        pre = Image.fromarray((a * 255.0 + 0.5).astype(np.uint8), "RGBA").resize((CELL, CELL), Image.LANCZOS)
        p = np.asarray(pre).astype(np.float32) / 255.0
        al = p[..., 3:4]
        p[..., :3] = np.where(al > 0.003, p[..., :3] / np.maximum(al, 0.003), 0.0)
        out = Image.fromarray((np.clip(p, 0, 1) * 255.0 + 0.5).astype(np.uint8), "RGBA")
        atlas.paste(out, (c * CELL, d * CELL))
atlas.save(dst, optimize=True)
print(dst, atlas.size)
