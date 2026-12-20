#!/usr/bin/env python3
"""Genera los íconos de la PWA (web/icons, web/favicon.png) con la marca del
splash: la "A" de `AuthLogo` sobre el degradado lavanda (paleta por defecto),
y `badge-96.png`, la insignia monocroma de los avisos de pago del navegador
(D.11c: la misma "A", blanca sobre transparente; Android solo usa su canal
alfa y la pinta con el color del sistema).

Se ejecuta a mano cuando cambie la marca (requiere Pillow); los PNG van en git.
    python3 tool/web_icons.py
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONT = ROOT / "assets/fonts/PlusJakartaSans-ExtraBold.ttf"
START = (0xB0, 0x4C, 0xF0)  # gradientPartner de lavanda (arriba a la izquierda)
END = (0x7C, 0x5C, 0xFC)    # semilla de lavanda (abajo a la derecha)
SCALE = 4                   # se dibuja grande y se reduce (bordes suaves)


def gradient(size):
    ramp = Image.new("RGB", (2 * size, 1))
    for x in range(2 * size):
        t = x / (2 * size - 1)
        ramp.putpixel((x, 0), tuple(round(a + (b - a) * t) for a, b in zip(START, END)))
    image = Image.new("RGB", (size, size))
    pixels, line = image.load(), ramp.load()
    for y in range(size):
        for x in range(size):
            pixels[x, y] = line[x + y, 0]
    return image


def icon(size, letter=0.56, radius=0.0):
    big = size * SCALE
    image = gradient(big).convert("RGBA")
    draw = ImageDraw.Draw(image)
    font = ImageFont.truetype(str(FONT), round(big * letter))
    draw.text((big / 2, big / 2), "A", font=font, fill="white", anchor="mm")
    if radius:
        mask = Image.new("L", (big, big), 0)
        ImageDraw.Draw(mask).rounded_rectangle(
            (0, 0, big - 1, big - 1), round(big * radius), fill=255)
        image.putalpha(mask)
    return image.resize((size, size), Image.LANCZOS)


def badge(size, letter=0.86):
    """Insignia del aviso (`badge` de la notificación web): solo la silueta."""
    big = size * SCALE
    image = Image.new("RGBA", (big, big), (255, 255, 255, 0))
    font = ImageFont.truetype(str(FONT), round(big * letter))
    ImageDraw.Draw(image).text(
        (big / 2, big / 2), "A", font=font, fill=(255, 255, 255, 255), anchor="mm")
    return image.resize((size, size), Image.LANCZOS)


icons = ROOT / "web/icons"
for size in (192, 512):
    icon(size, radius=0.22).save(icons / f"Icon-{size}.png")
    # Maskable: a sangre, con la letra dentro de la zona segura (80 %).
    icon(size, letter=0.46).convert("RGB").save(icons / f"Icon-maskable-{size}.png")
icon(180).convert("RGB").save(icons / "apple-touch-icon.png")
icon(48, letter=0.66, radius=0.22).save(ROOT / "web/favicon.png")
badge(96).save(icons / "badge-96.png")
