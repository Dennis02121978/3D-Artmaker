#!/usr/bin/env python3
"""Erzeugt das 3D-Artmaker Logo als farbige Textgrafik fuer das Terminal.

Jede Zeichenzelle zeigt zwei Bildpunkte uebereinander (Halbblock U+2580: oben Vordergrund-,
unten Hintergrundfarbe). Die Dateien enthalten die Farbcodes als Text (\\e[...m) und werden
mit printf '%b' ausgegeben:

  logo_tc.ans    16 Mio. Farben (System Terminal in Mainsail, Windows Terminal, die meisten SSH-Programme)
  logo_256.ans   256 Farben (aeltere Terminals, z. B. macOS Terminal)
  logo_wide.ans  16 Mio. Farben, 64 Zeichen breit (Anmeldung im System Terminal, breites Browserfenster)

Nur bei einem neuen Logo noch einmal ausfuehren (braucht Pillow):
    python3 installer/make_logo.py
Der Installer (build_release.sh haengt beide an) und rf-terminal (Anmeldung) nutzen die Dateien.
"""
import os
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "skipr-bootlogo", "logo.png")
COLS = 46  # passt mit Rand in ein 80 Zeichen breites Terminal


def load(cols=COLS):
    im = Image.open(SRC).convert("RGB")
    # weissen Rand abschneiden, dann 2 Bildpunkte Luft lassen
    mask = im.point(lambda v: 255 if v < 232 else 0).convert("L")
    box = mask.getbbox()
    pad = 10
    box = (max(box[0] - pad, 0), max(box[1] - pad, 0), min(box[2] + pad, im.width), min(box[3] + pad, im.height))
    im = im.crop(box)
    h = round(im.height * cols / im.width / 2) * 2
    return im.resize((cols, h), Image.LANCZOS)


STEPS = [0, 95, 135, 175, 215, 255]
PALETTE = [(16 + 36 * r + 6 * g + b, (STEPS[r], STEPS[g], STEPS[b])) for r in range(6) for g in range(6) for b in range(6)]
PALETTE += [(232 + i, (8 + i * 10,) * 3) for i in range(24)]


def to256(rgb):
    """Naechste der 240 festen Farben (Wuerfel und Grau), gewichtet wie das Auge (Gruen am staerksten)."""
    r, g, b = rgb
    return min(PALETTE, key=lambda p: 2 * (r - p[1][0]) ** 2 + 4 * (g - p[1][1]) ** 2 + 3 * (b - p[1][2]) ** 2)[0]


def render(im, mode):
    px = im.load()
    lines = []
    for y in range(0, im.height, 2):
        out, last = [], None
        for x in range(im.width):
            top, bot = px[x, y], px[x, y + 1] if y + 1 < im.height else (255, 255, 255)
            if mode == "tc":
                code = "\\e[38;2;%d;%d;%d;48;2;%d;%d;%dm" % (top + bot)
            else:
                code = "\\e[38;5;%d;48;5;%dm" % (to256(top), to256(bot))
            if code != last:
                out.append(code)
                last = code
            out.append("▀")
        lines.append("".join(out) + "\\e[0m")
    return "\n".join(lines) + "\n"


def main():
    im = load()
    wide = load(64)
    for img, mode, name in ((im, "tc", "logo_tc.ans"), (im, "256", "logo_256.ans"), (wide, "tc", "logo_wide.ans")):
        with open(os.path.join(HERE, name), "w", encoding="utf-8") as f:
            f.write(render(img, mode))
        print("%s: %d x %d Zeichen" % (name, img.width, img.height // 2))


if __name__ == "__main__":
    main()
