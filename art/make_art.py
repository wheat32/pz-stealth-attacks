#!/usr/bin/env python3
"""Draws the Configurable Stealth Attacks icon, poster and Workshop preview.

The emblem is a zombie's eye with a knife slashed across it (an "unseen" eye: the zombie never
saw you), over a red critical-hit burst. Writes the SVG sources next to this script, then
renders the PNGs the game and the Workshop use with rsvg-convert:

  Contents/mods/ConfigurableStealthAttacks/42/icon.png    64x64, mod list (drawn about 28 px tall)
  Contents/mods/ConfigurableStealthAttacks/42/poster.png  512x512, the mod's page in the Mods menu
  preview.png                                 512x512, the Steam Workshop page
  art/icon.png                                256x256, for the README (not shipped)

Run from anywhere: python3 art/make_art.py
"""
import math
import os
import subprocess

ART = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(ART)
MOD = os.path.join(REPO, "Contents", "mods", "ConfigurableStealthAttacks", "42")

OUTLINE = "#141716"
CENTER = (128, 128)


def burst_path(spikes=13, outer=(108, 92), inner=64, turn=-8):
    """A jagged critical-hit burst around the center, its spikes alternately long and short."""
    cx, cy = CENTER
    points = []
    for i in range(spikes * 2):
        a = math.radians(turn + i * 180 / spikes)
        r = outer[(i // 2) % 2] if i % 2 == 0 else inner
        points.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return "M " + " L ".join(f"{x:.2f},{y:.2f}" for x, y in points) + " Z"


def burst():
    d = burst_path()
    return (f'<path d="{d}" fill="url(#burst)" stroke="{OUTLINE}" stroke-width="9" stroke-linejoin="round"/>'
            f'<path d="{burst_path(outer=(84, 74), inner=50)}" fill="#ffd45c" fill-opacity="0.55"/>')


EYE = "M 26,128 C 70,66 186,66 230,128 C 186,190 70,190 26,128 Z"


def eye():
    cx, cy = CENTER
    veins = "".join(
        f'<path d="{d}" stroke="#b8402e" stroke-width="2.5" stroke-linecap="round" fill="none" stroke-opacity="0.8"/>'
        for d in ("M 52,124 C 64,120 72,124 82,118", "M 56,136 C 66,140 74,136 84,142",
                  "M 204,122 C 192,118 186,124 176,120", "M 200,138 C 190,142 182,136 172,140"))
    return f"""
    <path d="{EYE}" fill="{OUTLINE}" stroke="{OUTLINE}" stroke-width="18" stroke-linejoin="round"/>
    <path d="{EYE}" fill="url(#sclera)"/>
    {veins}
    <circle cx="{cx}" cy="{cy}" r="38" fill="url(#iris)" stroke="{OUTLINE}" stroke-width="6"/>
    <circle cx="{cx}" cy="{cy}" r="16" fill="{OUTLINE}"/>
    <circle cx="{cx - 13}" cy="{cy - 14}" r="7" fill="#ffffff" fill-opacity="0.85"/>"""


def knife_blade(fill):
    return f'<path fill="{fill}" d="M 112,152 L 112,42 C 112,26 120,14 134,4 C 142,30 148,62 148,102 L 148,152 Z"/>'


def knife_guard(fill):
    return f'<rect x="92" y="148" width="74" height="15" rx="6" fill="{fill}"/>'


def knife_handle(fill):
    return f'<rect x="115" y="160" width="28" height="72" rx="9" fill="{fill}"/>'


def knife_pommel(fill):
    return f'<rect x="110" y="226" width="38" height="18" rx="7" fill="{fill}"/>'


def knife():
    """A combat knife, upright and centered on x=129, tip at the top."""
    parts = (knife_blade, knife_guard, knife_handle, knife_pommel)
    outline = "".join(p(OUTLINE) for p in parts)
    grip = "".join(f'<rect x="118" y="{y}" width="22" height="4" rx="2" fill="#000" fill-opacity="0.35"/>'
                   for y in (172, 186, 200, 214))
    return f"""
    <g stroke="{OUTLINE}" stroke-width="12" stroke-linejoin="round">{outline}</g>
    {knife_blade("url(#steel)")}
    <path d="M 141,150 L 141,100 C 141,66 137,36 132,16" stroke="#ffffff" stroke-opacity="0.7"
          stroke-width="4" fill="none" stroke-linecap="round"/>
    <path d="M 122,142 L 122,52" stroke="#5d6765" stroke-opacity="0.8" stroke-width="5" stroke-linecap="round"/>
    {knife_guard("url(#steelDark)")}
    {knife_handle("url(#grip)")}{grip}
    {knife_pommel("url(#steelDark)")}"""


def emblem():
    """The 256x256 emblem: a burst, an eye, and a knife slashed across the eye."""
    return f"""
    {burst()}
    {eye()}
    <g transform="translate(22 20) rotate(42 128 128)">{knife()}</g>"""


DEFS = """
  <defs>
    <radialGradient id="burst" cx="0.5" cy="0.5" r="0.5">
      <stop offset="0.45" stop-color="#f08a2c"/><stop offset="1" stop-color="#c4321f"/>
    </radialGradient>
    <radialGradient id="sclera" cx="0.5" cy="0.45" r="0.6">
      <stop offset="0" stop-color="#f6f1df"/><stop offset="1" stop-color="#c8bf9f"/>
    </radialGradient>
    <radialGradient id="iris" cx="0.42" cy="0.38" r="0.7">
      <stop offset="0" stop-color="#e3eb7a"/><stop offset="0.6" stop-color="#a7b83a"/>
      <stop offset="1" stop-color="#5f6f18"/>
    </radialGradient>
    <linearGradient id="steel" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0" stop-color="#7c8784"/><stop offset="0.45" stop-color="#b9c2bf"/>
      <stop offset="1" stop-color="#eef2f0"/>
    </linearGradient>
    <linearGradient id="steelDark" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#9aa4a1"/><stop offset="1" stop-color="#596360"/>
    </linearGradient>
    <linearGradient id="grip" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0" stop-color="#4a4d48"/><stop offset="1" stop-color="#25272a"/>
    </linearGradient>
    <radialGradient id="bg" cx="0.5" cy="0.45" r="0.7">
      <stop offset="0" stop-color="#3b4636"/><stop offset="1" stop-color="#121611"/>
    </radialGradient>
  </defs>"""


def icon_svg():
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="256" height="256">{DEFS}
  <rect x="4" y="4" width="248" height="248" rx="40" fill="url(#bg)" stroke="#0b0d0b" stroke-width="6"/>
  <g transform="translate(128 128) scale(0.9) translate(-128 -128)">{emblem()}</g>
</svg>
"""


def poster_svg():
    font = "font-family=\"Open Sans Condensed\" font-weight=\"800\""

    def title(text, y, size, spacing):
        common = f'x="256" y="{y}" text-anchor="middle" {font} font-size="{size}" letter-spacing="{spacing}"'
        return (f'<text {common} fill="#000" fill-opacity="0.55" transform="translate(0 4)">{text}</text>'
                f'<text {common} fill="#ece6d2">{text}</text>')

    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">{DEFS}
  <rect width="512" height="512" fill="url(#bg)"/>
  {title("CONFIGURABLE", 60, 40, 6)}
  {title("STEALTH ATTACKS", 122, 62, 3)}
  <g transform="translate(256 292) scale(1.18) translate(-128 -128)">{emblem()}</g>
  <text x="256" y="484" text-anchor="middle" {font} font-size="22" letter-spacing="3"
        fill="#bdb7a2">1.5× – 2× DAMAGE ON UNAWARE ZOMBIES</text>
</svg>
"""


def render(svg_name, svg, png_path, size):
    svg_path = os.path.join(ART, svg_name)
    with open(svg_path, "w") as f:
        f.write(svg)
    subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), "-o", png_path, svg_path],
                   check=True)
    print(f"{os.path.relpath(png_path, REPO)}: {size}x{size}, {os.path.getsize(png_path)} bytes")


if __name__ == "__main__":
    render("icon.svg", icon_svg(), os.path.join(MOD, "icon.png"), 64)
    render("poster.svg", poster_svg(), os.path.join(MOD, "poster.png"), 512)
    render("poster.svg", poster_svg(), os.path.join(REPO, "preview.png"), 512)
    render("icon.svg", icon_svg(), os.path.join(ART, "icon.png"), 256)
