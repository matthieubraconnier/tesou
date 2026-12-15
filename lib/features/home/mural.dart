import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class Mural extends StatelessWidget {
  const Mural({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, bounds) {
      final wideType = MediaQuery.textScalerOf(context).scale(16) > 21;
      final title = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('T’es où ?', style: TextStyle(
          fontSize: 36, height: 1.15, letterSpacing: -1.6,
          fontWeight: FontWeight.w900, color: Color(0xFF171615),
        )),
        const SizedBox(height: 4),
        Transform.rotate(
          angle: -0.052,
          alignment: Alignment.centerLeft,
          child: const CustomPaint(
            painter: _InkStrip(),
            child: Padding(
              padding: EdgeInsets.fromLTRB(10, 4, 12, 6),
              child: Text('Je suis là.', style: TextStyle(
                fontSize: 26, height: 1.12, letterSpacing: -0.6,
                color: Colors.white, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic,
              )),
            ),
          ),
        ),
      ]);
      final width = math.min(222.0, bounds.maxWidth * 0.54);
      final art = Image.asset('assets/mur.webp',
        width: width, height: width / 1.5, fit: BoxFit.contain,
        semanticLabel: 'Une petite fille souriante court avec son chien, un ballon rouge à la main.',
      );
      if (wideType) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          title, Align(alignment: Alignment.centerRight, child: art),
        ]);
      }
      return Row(children: [
        Expanded(child: FittedBox(
          fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: title,
        )),
        art,
      ]);
    });
  }
}

class _InkStrip extends CustomPainter {
  const _InkStrip();

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(26);
    final ink = Paint()..color = const Color(0xFF171615);
    final red = Paint()..color = const Color(0xFFD21B24);
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Rect.fromLTRB(1, 0, w - 2, h), ink);
    for (var i = 0; i < 95; i++) {
      final y = random.nextDouble() * h;
      canvas.drawLine(Offset(-random.nextDouble() * 3, y), Offset(w + random.nextDouble() * 4, y), ink);
    }
    canvas.drawPath(Path()..moveTo(3, h + 6)..quadraticBezierTo(w * .47, h - 1, w + 9, h + 3)
      ..lineTo(w * .68, h + 4)..lineTo(6, h + 9)..close(), red);
    for (var i = 0; i < 22; i++) {
      canvas.drawCircle(Offset(w - 6 + random.nextDouble() * 19, h - 7 + random.nextDouble() * 17),
          random.nextDouble() * 1.3, i.isEven ? red : ink);
    }
  }

  @override
  bool shouldRepaint(_InkStrip oldDelegate) => false;
}

class SectionMural extends StatelessWidget {
  const SectionMural(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(16) > 20;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(children: [
        Expanded(child: Align(
          alignment: Alignment.centerLeft,
          child: Transform.rotate(
            angle: -0.035,
            child: CustomPaint(
              painter: const _InkStrip(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Semantics(header: true, child: Text(title, style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic,
                  fontSize: 26, height: 1.1, letterSpacing: -0.6,
                ))),
              ),
            ),
          ),
        )),
        if (!large) Image.asset('assets/mur.webp', excludeFromSemantics: true,
          width: math.min(146.0, MediaQuery.sizeOf(context).width * .34)),
      ]),
    );
  }
}
