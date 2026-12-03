import 'package:flutter/material.dart';

/// A music service's own logo, drawn from its official SVG path data (no image files, no SVG package):
/// SoundCloud and Jellyfin from Simple Icons (CC0), Navidrome from its repository (GPL-3.0). [size] is the box.
class BrandLogo extends StatelessWidget {
  const BrandLogo(this.brand, {super.key, this.size = 24});

  final Brand brand;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _BrandPainter(brand, IconTheme.of(context).color ?? Colors.white)),
  );
}

/// The services with a logo here.
enum Brand {
  soundcloud(viewBox: 24, paths: _soundcloud, color: Color(0xFFFF5500)),
  // Jellyfin's purple running into its blue, as in its own logo.
  jellyfin(viewBox: 24, paths: _jellyfin, colors: [Color(0xFFAA5CC3), Color(0xFF00A4DC)]),
  // Traced upside down at a tenth of its units (potrace): flipped back on reading. Drawn in the icon colour.
  navidrome(viewBox: 700, paths: _navidrome, flip: true);

  const Brand({required this.viewBox, required this.paths, this.color, this.colors, this.flip = false});

  final double viewBox;
  final List<String> paths;

  /// Null: the colour icons have where it is drawn.
  final Color? color;
  final List<Color>? colors;
  final bool flip;

  /// All its paths as one, in its own units (0 to [viewBox]); read once.
  Path get path => _read[this] ??= () {
    final all = Path();
    for (final d in paths) {
      all.addPath(svgPath(d), Offset.zero);
    }
    if (!flip) return all;
    final m = Matrix4.identity()
      ..translateByDouble(0, viewBox, 0, 1)
      ..scaleByDouble(0.1, -0.1, 1, 1);
    return all.transform(m.storage);
  }();

  static final _read = <Brand, Path>{};
}

class _BrandPainter extends CustomPainter {
  _BrandPainter(this.brand, this.ink);

  final Brand brand;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / brand.viewBox;
    canvas.scale(scale);
    final box = Offset.zero & Size.square(brand.viewBox);
    final paint = Paint()..isAntiAlias = true;
    if (brand.colors case final colors?) {
      paint.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ).createShader(box);
    } else {
      paint.color = brand.color ?? ink;
    }
    canvas.drawPath(brand.path, paint);
  }

  @override
  bool shouldRepaint(_BrandPainter old) => old.brand != brand || old.ink != ink;
}

/// An SVG path's `d` as a [Path]: M L H V C S Q T A Z, absolute and relative, numbers packed as SVG allows
/// ("-.5.5", "1e-3", arc flags run together).
Path svgPath(String d) {
  final path = Path();
  final tokens = RegExp(r'[A-Za-z]|[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?').allMatches(d).map((m) => m[0]!).toList();
  var i = 0;
  var command = '';
  var x = 0.0, y = 0.0, startX = 0.0, startY = 0.0;
  // The last control point, for S and T's reflection.
  var cx = 0.0, cy = 0.0;
  bool isCommand(String t) => RegExp(r'^[A-Za-z]$').hasMatch(t);
  double number() => double.parse(tokens[i++]);
  // An arc's flags may be written run together ("011"): one digit each.
  bool flag() {
    final t = tokens[i];
    if (t.length > 1 && (t.startsWith('0') || t.startsWith('1')) && !t.contains('.')) {
      tokens[i] = t.substring(1);
      return t[0] == '1';
    }
    i++;
    return t == '1';
  }

  while (i < tokens.length) {
    if (isCommand(tokens[i])) command = tokens[i++];
    final rel = command == command.toLowerCase();
    final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
    switch (command.toUpperCase()) {
      case 'M':
        x = ox + number();
        y = oy + number();
        path.moveTo(x, y);
        startX = x;
        startY = y;
        cx = x;
        cy = y;
        // More pairs after a move are lines.
        command = rel ? 'l' : 'L';
      case 'L':
        x = ox + number();
        y = oy + number();
        path.lineTo(x, y);
        cx = x;
        cy = y;
      case 'H':
        x = ox + number();
        path.lineTo(x, y);
        cx = x;
        cy = y;
      case 'V':
        y = oy + number();
        path.lineTo(x, y);
        cx = x;
        cy = y;
      case 'C':
        final x1 = ox + number(), y1 = oy + number(), x2 = ox + number(), y2 = oy + number();
        x = ox + number();
        y = oy + number();
        path.cubicTo(x1, y1, x2, y2, x, y);
        cx = x2;
        cy = y2;
      case 'S':
        final x1 = 2 * x - cx, y1 = 2 * y - cy;
        final x2 = ox + number(), y2 = oy + number();
        x = ox + number();
        y = oy + number();
        path.cubicTo(x1, y1, x2, y2, x, y);
        cx = x2;
        cy = y2;
      case 'Q':
        final x1 = ox + number(), y1 = oy + number();
        x = ox + number();
        y = oy + number();
        path.quadraticBezierTo(x1, y1, x, y);
        cx = x1;
        cy = y1;
      case 'T':
        final x1 = 2 * x - cx, y1 = 2 * y - cy;
        x = ox + number();
        y = oy + number();
        path.quadraticBezierTo(x1, y1, x, y);
        cx = x1;
        cy = y1;
      case 'A':
        final rx = number(), ry = number(), rotation = number();
        final large = flag(), sweep = flag();
        x = ox + number();
        y = oy + number();
        path.arcToPoint(
          Offset(x, y),
          radius: Radius.elliptical(rx, ry),
          rotation: rotation,
          largeArc: large,
          clockwise: sweep,
        );
        cx = x;
        cy = y;
      case 'Z':
        path.close();
        x = startX;
        y = startY;
        cx = x;
        cy = y;
      default:
        throw FormatException('Unknown SVG path command "$command"', d);
    }
  }
  return path;
}

// Below: each logo's path data exactly as published, one string per <path>.

const _soundcloud = [
  'M23.999 14.165c-.052 1.796-1.612 3.169-3.4 3.169h-8.18a.68.68 0 0 1-.675-.683V7.862a.747.747 0 0 1 .452-.724s.75-.513 2.333-.513a5.364 5.364 0 0 1 2.763.755 5.433 5.433 0 0 1 2.57 3.54c.282-.08.574-.121.868-.12.884 0 1.73.358 2.347.992s.948 1.49.922 2.373ZM10.721 8.421c.247 2.98.427 5.697 0 8.672a.264.264 0 0 1-.53 0c-.395-2.946-.22-5.718 0-8.672a.264.264 0 0 1 .53 0ZM9.072 9.448c.285 2.659.37 4.986-.006 7.655a.277.277 0 0 1-.55 0c-.331-2.63-.256-5.02 0-7.655a.277.277 0 0 1 .556 0Zm-1.663-.257c.27 2.726.39 5.171 0 7.904a.266.266 0 0 1-.532 0c-.38-2.69-.257-5.21 0-7.904a.266.266 0 0 1 .532 0Zm-1.647.77a26.108 26.108 0 0 1-.008 7.147.272.272 0 0 1-.542 0 27.955 27.955 0 0 1 0-7.147.275.275 0 0 1 .55 0Zm-1.67 1.769c.421 1.865.228 3.5-.029 5.388a.257.257 0 0 1-.514 0c-.21-1.858-.398-3.549 0-5.389a.272.272 0 0 1 .543 0Zm-1.655-.273c.388 1.897.26 3.508-.01 5.412-.026.28-.514.283-.54 0-.244-1.878-.347-3.54-.01-5.412a.283.283 0 0 1 .56 0Zm-1.668.911c.4 1.268.257 2.292-.026 3.572a.257.257 0 0 1-.514 0c-.241-1.262-.354-2.312-.023-3.572a.283.283 0 0 1 .563 0Z',
];

const _jellyfin = [
  'M12 .002C8.826.002-1.398 18.537.16 21.666c1.56 3.129 22.14 3.094 23.682 0C25.384 18.573 15.177 0 12 0zm7.76 18.949c-1.008 2.028-14.493 2.05-15.514 0C3.224 16.9 9.92 4.755 12.003 4.755c2.081 0 8.77 12.166 7.759 14.196zM12 9.198c-1.054 0-4.446 6.15-3.93 7.189.518 1.04 7.348 1.027 7.86 0 .511-1.027-2.874-7.19-3.93-7.19z',
];

const _navidrome = [
  'M3225 6988 c-973 -78 -1852 -545 -2463 -1308 -833 -1041 -996 -2480 -418 -3695 329 -691 917 -1285 1611 -1625 373 -183 748 -291 1190 -342 142 -16 568 -16 710 0 628 73 1164 273 1659 620 162 114 334 262 491 423 417 428 695 906 860 1479 91 317 129 599 129 960 0 332 -27 560 -100 855 -277 1108 -1095 2023 -2164 2423 -473 176 -1004 251 -1505 210z m530 -289 c873 -75 1651 -478 2209 -1145 396 -473 639 -1031 723 -1662 24 -181 24 -608 -1 -787 -83 -604 -293 -1109 -662 -1585 -110 -142 -372 -407 -519 -525 -467 -373 -997 -597 -1610 -681 -184 -25 -608 -25 -790 0 -521 72 -956 233 -1375 511 -185 122 -326 239 -505 419 -511 513 -814 1133 -912 1863 -24 178 -24 608 0 785 81 608 305 1136 681 1613 102 129 372 399 503 502 503 399 1085 631 1728 692 131 12 391 12 530 0z',
  'M3255 6279 c-624 -54 -1227 -328 -1682 -763 -398 -380 -683 -887 -798 -1419 -16 -73 -16 -81 0 -122 31 -83 122 -117 201 -77 51 26 67 58 104 209 84 342 252 679 477 958 101 126 309 328 435 423 406 305 867 473 1383 503 195 11 217 19 253 91 18 35 22 55 16 83 -8 42 -44 89 -85 110 -31 17 -139 18 -304 4z',
  'M3320 5639 c-526 -45 -1008 -277 -1376 -661 -362 -379 -576 -891 -587 -1401 -2 -137 3 -154 66 -201 37 -27 117 -27 154 0 59 44 65 62 74 212 17 292 75 508 205 762 93 180 177 294 339 455 158 158 273 245 445 334 256 133 478 193 772 210 114 7 144 12 166 28 48 36 66 69 66 123 0 53 -18 87 -66 123 -32 24 -113 29 -258 16z',
  'M3363 4840 c-313 -35 -592 -170 -813 -390 -190 -190 -314 -420 -371 -693 -31 -143 -31 -371 0 -514 57 -273 179 -500 370 -692 255 -257 587 -394 951 -394 491 0 922 252 1173 685 189 327 225 740 96 1105 -135 382 -440 687 -822 822 -176 62 -413 91 -584 71z m265 -290 c235 -30 448 -134 618 -304 363 -363 414 -920 123 -1347 -56 -83 -187 -214 -267 -268 -96 -65 -236 -128 -347 -157 -87 -23 -119 -27 -255 -27 -136 0 -168 4 -255 27 -188 49 -356 145 -490 280 -358 360 -414 901 -139 1324 218 335 617 521 1012 472z',
  'M3405 3886 c-201 -49 -333 -251 -296 -452 31 -172 154 -294 331 -326 257 -48 499 197 451 458 -23 124 -95 227 -198 281 -96 51 -189 63 -288 39z m174 -307 c26 -26 31 -38 31 -79 0 -41 -5 -53 -31 -79 -26 -26 -38 -31 -79 -31 -41 0 -53 5 -79 31 -26 26 -31 38 -31 79 0 41 5 53 31 79 26 26 38 31 79 31 41 0 53 -5 79 -31z',
  'M792 3693 c-53 -26 -76 -68 -80 -145 -7 -116 49 -191 142 -191 53 0 102 26 126 66 16 25 20 50 20 114 0 73 -3 85 -26 113 -51 59 -117 75 -182 43z',
  'M5454 3639 c-18 -5 -46 -25 -62 -44 -34 -38 -38 -58 -47 -229 -20 -409 -207 -829 -510 -1145 -331 -346 -759 -542 -1244 -570 -153 -9 -171 -15 -215 -74 -27 -37 -27 -117 0 -154 46 -61 66 -68 187 -66 695 12 1351 382 1744 985 140 214 244 473 298 743 31 155 50 398 36 452 -13 47 -55 90 -102 103 -39 11 -43 11 -85 -1z',
  'M6083 3631 c-64 -30 -83 -69 -83 -168 0 -73 3 -85 26 -113 38 -45 79 -63 130 -57 87 9 134 71 134 177 0 134 -99 211 -207 161z',
  'M6019 3101 c-47 -26 -63 -61 -103 -221 -101 -408 -313 -788 -611 -1098 -320 -334 -692 -557 -1143 -686 -159 -46 -333 -74 -536 -87 -196 -12 -218 -20 -254 -89 -17 -33 -21 -54 -17 -80 17 -88 75 -130 181 -130 197 0 510 46 712 105 495 142 879 369 1233 725 371 374 631 849 744 1363 16 74 16 81 0 122 -9 25 -30 54 -47 66 -42 31 -113 35 -159 10z',
];
