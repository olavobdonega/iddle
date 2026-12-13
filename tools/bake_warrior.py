"""Monta assets/sprites/warrior_combined.png a partir dos PNGs de tools/bake_warrior.gd.
Uso: python3 tools/bake_warrior.py <pasta dos quadros> <saida.png>
16 colunas x 8 linhas de 192 px (3072 x 1536): corrida 0-7, ataque 8-15."""
import sys
import numpy as np
from PIL import Image

CELL = 192
src, dst = sys.argv[1], sys.argv[2]
atlas = Image.new("RGBA", (CELL * 16, CELL * 8), (0, 0, 0, 0))
for d in range(8):
    for c in range(16):
        im = Image.open(f"{src}/{d}_{c:02d}.png").convert("RGBA")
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
