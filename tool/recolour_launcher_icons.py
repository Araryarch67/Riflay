"""Makes the coloured launcher icons from the original one: the same black icon with its orange chevron in another
colour. Writes the Android mipmaps (full icon and adaptive foreground), the iOS alternate icons and the startup
splash artwork. Run from the repo root after changing a colour: python tool/recolour_launcher_icons.py
"""
from pathlib import Path

from PIL import Image

ORANGE = (0xFF, 0x7A, 0x1A)
# Keep in step with LauncherLogo.accentFor in lib/ui/widgets/app_logo.dart.
COLOURS = {
    'violet': (0x9B, 0x6B, 0xFF),
    'midnight': (0x3B, 0x8E, 0xFF),
    'jade': (0x1F, 0xC9, 0x8E),
    'rose': (0xFF, 0x4F, 0x86),
    'amber': (0xFF, 0xC4, 0x1F),
}
RES = Path('android/app/src/main/res')
DENSITIES = ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']


def recolour(image: Image.Image, colour) -> Image.Image:
    """Moves every pixel's orange part to [colour]. A pixel is orange over black, or white (no colour), so its
    colourfulness (max - min) says how much orange it holds; white and black stay as they are."""
    rgba = image.convert('RGBA')
    full = max(ORANGE) - min(ORANGE)
    out = []
    for r, g, b, a in rgba.getdata():
        share = min(1.0, max(0, max(r, g, b) - min(r, g, b) - 2) / (full - 2))  # the greys are off by one
        out.append(tuple(round(min(255, max(0, c + share * (n - o)))) for c, n, o in zip((r, g, b), colour, ORANGE)) + (a,))
    rgba.putdata(out)
    return rgba if image.mode == 'RGBA' else rgba.convert(image.mode)


def main():
    master = Image.open('ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png')
    for name, colour in COLOURS.items():
        for d in DENSITIES:
            folder = RES / f'mipmap-{d}'
            recolour(Image.open(folder / 'ic_launcher.png'), colour).save(folder / f'ic_launcher_{name}.png')
            recolour(Image.open(folder / 'ic_launcher_foreground.png'), colour).save(
                folder / f'ic_launcher_{name}_foreground.png'
            )
        (RES / 'mipmap-anydpi-v26' / f'ic_launcher_{name}.xml').write_text(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <background android:drawable="@color/ic_launcher_background" />\n'
            f'    <foreground android:drawable="@mipmap/ic_launcher_{name}_foreground" />\n'
            '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />\n'
            '</adaptive-icon>\n',
            newline='\n',
        )
        icon = recolour(master, colour)
        icon.save(f'ios/Runner/Assets.xcassets/AppIcon-{name.capitalize()}.appiconset/Icon.png')
        icon.resize((450, 450), Image.LANCZOS).save(f'assets/icon/launcher/{name}.png')


if __name__ == '__main__':
    # Self-check: orange becomes the colour, white and black stay.
    probe = Image.new('RGB', (3, 1))
    probe.putdata([ORANGE, (237, 237, 238), (10, 10, 11)])
    assert list(recolour(probe, (1, 2, 3)).getdata()) == [(1, 2, 3), (237, 237, 238), (10, 10, 11)]
    main()
