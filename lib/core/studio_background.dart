import 'package:flutter/material.dart';

/// The AI Studio "workspace" look: a soft ice-blue to lavender canvas with a fine
/// dot grid (like a design tool), two glowing colour orbs, and faint neural-network
/// constellations in the corners. Drawn with code (no pictures), and it stays still
/// while the content scrolls over it.
class StudioBackground extends StatelessWidget {
  const StudioBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(
          child: RepaintBoundary(child: CustomPaint(painter: _StudioPainter())),
        ),
        child,
      ],
    );
  }
}

class _StudioPainter extends CustomPainter {
  const _StudioPainter();

  // Node positions as fractions of the screen, and which nodes are joined.
  static const List<Offset> _topRight = [
    Offset(.74, .045), Offset(.88, .02), Offset(.95, .11),
    Offset(.82, .14), Offset(.70, .13), Offset(.92, .22),
  ];
  static const List<List<int>> _topRightLinks = [
    [0, 1], [1, 2], [0, 3], [3, 2], [0, 4], [4, 3], [2, 5], [3, 5],
  ];
  static const List<Offset> _bottomLeft = [
    Offset(.06, .93), Offset(.19, .97), Offset(.12, .84),
    Offset(.28, .90), Offset(.03, .80), Offset(.22, .78),
  ];
  static const List<List<int>> _bottomLeftLinks = [
    [0, 1], [0, 2], [1, 3], [2, 3], [2, 4], [2, 5], [3, 5],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // 1. Colour: ice blue -> lavender -> soft violet.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE8F0FF), Color(0xFFE6E4FF), Color(0xFFF3E8FF)],
        ).createShader(rect),
    );

    // 2. Two soft glowing orbs.
    void glow(Offset centre, double radius, Color colour) {
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [colour, colour.withAlpha(0)],
          ).createShader(Rect.fromCircle(center: centre, radius: radius)),
      );
    }

    glow(Offset(size.width * .95, size.height * .04), size.shortestSide * .8, const Color(0x408B5CF6));
    glow(Offset(size.width * .02, size.height * .96), size.shortestSide * .85, const Color(0x3322D3EE));

    // 3. Fine dot grid.
    final dot = Paint()..color = const Color(0x303F55D8);
    for (double y = 14; y < size.height; y += 24) {
      for (double x = 14; x < size.width; x += 24) {
        canvas.drawCircle(Offset(x, y), 1.1, dot);
      }
    }

    // 4. Neural-network constellations.
    _constellation(canvas, size, _topRight, _topRightLinks);
    _constellation(canvas, size, _bottomLeft, _bottomLeftLinks);
  }

  void _constellation(Canvas canvas, Size size, List<Offset> nodes, List<List<int>> links) {
    Offset at(int i) => Offset(nodes[i].dx * size.width, nodes[i].dy * size.height);
    final line = Paint()
      ..color = const Color(0x293F55D8)
      ..strokeWidth = 1.1;
    for (final l in links) {
      canvas.drawLine(at(l[0]), at(l[1]), line);
    }
    final halo = Paint()..color = const Color(0x1A7C5CF0);
    final core = Paint()..color = const Color(0x667C5CF0);
    for (var i = 0; i < nodes.length; i++) {
      canvas.drawCircle(at(i), 7, halo);
      canvas.drawCircle(at(i), 3, core);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
