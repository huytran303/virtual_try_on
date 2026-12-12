import 'package:flutter/material.dart';

import '../theme.dart';

class UploadBanner extends StatelessWidget {
  const UploadBanner({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xffffedaa),
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            const Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: FractionallySizedBox(
                  widthFactor: .41,
                  heightFactor: 1,
                  child: FittedBox(
                    child: CustomPaint(size: Size(146, 158), painter: _Shirt()),
                  ),
                ),
              ),
            ),
            FractionallySizedBox(
              widthFactor: .59,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 0, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Thử đồ của bạn',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontSize: 22),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Thử riêng áo, quần hoặc phối cả bộ từ ảnh của bạn.',
                      style: TextStyle(height: 1.35),
                    ),
                    const SizedBox(height: 15),
                    Ink(
                      decoration: BoxDecoration(
                        color: cobalt,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_photo_alternate_outlined,
                            color: Colors.white,
                            size: 19,
                          ),
                          SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Chọn trang phục',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Draw at a fixed design size. The banner scales the whole illustration together.
class _Shirt extends CustomPainter {
  const _Shirt();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(73, 81);
    canvas.rotate(.17);
    final outline = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final cotton = Paint()..color = paper;
    final blue = Paint()..color = cobalt;
    canvas.drawPath(
      Path()
        ..moveTo(-7, -60)
        ..cubicTo(-7, -73, 12, -69, 6, -58)
        ..lineTo(0, -51)
        ..lineTo(0, -45)
        ..lineTo(-37, -26)
        ..lineTo(37, -26)
        ..lineTo(0, -45),
      outline,
    );
    final body = Path()
      ..moveTo(-15, -39)
      ..quadraticBezierTo(0, -35, 15, -39)
      ..lineTo(40, -30)
      ..lineTo(61, 0)
      ..lineTo(41, 13)
      ..lineTo(32, 1)
      ..lineTo(35, 54)
      ..quadraticBezierTo(0, 60, -35, 54)
      ..lineTo(-32, 1)
      ..lineTo(-41, 13)
      ..lineTo(-61, 0)
      ..lineTo(-40, -30)
      ..close();
    canvas.drawPath(body, cotton);
    canvas.save();
    canvas.clipPath(body);
    for (double y = -34; y < 56; y += 12) {
      canvas.drawPath(
        Path()
          ..moveTo(-64, y)
          ..quadraticBezierTo(0, y + 8, 64, y)
          ..relativeLineTo(0, 6)
          ..quadraticBezierTo(0, y + 14, -64, y + 6)
          ..close(),
        blue,
      );
    }
    canvas.restore();
    canvas.drawPath(body, outline);
    final collar = Path()
      ..moveTo(-15, -39)
      ..cubicTo(-12, -18, 12, -18, 15, -39)
      ..quadraticBezierTo(0, -35, -15, -39)
      ..close();
    canvas.drawPath(collar, blue);
    canvas.drawPath(collar, outline);
    canvas.drawPath(
      Path()
        ..moveTo(-10, -38)
        ..quadraticBezierTo(0, -21, 10, -38)
        ..close(),
      cotton,
    );
    outline.strokeWidth = 1;
    canvas.drawPath(
      Path()
        ..moveTo(-32, 1)
        ..lineTo(-35, -18)
        ..moveTo(32, 1)
        ..lineTo(35, -18)
        ..moveTo(-35, 49)
        ..quadraticBezierTo(0, 55, 35, 49)
        ..moveTo(-57, -5)
        ..lineTo(-37, 8)
        ..moveTo(57, -5)
        ..lineTo(37, 8),
      outline,
    );
    final pocket = Path()
      ..moveTo(9, -10)
      ..lineTo(25, -10)
      ..relativeLineTo(0, 14)
      ..relativeLineTo(-8, 4)
      ..relativeLineTo(-8, -4)
      ..close();
    canvas.drawPath(pocket, blue);
    canvas.drawPath(pocket, outline);
    canvas.drawLine(
      const Offset(11, -7),
      const Offset(23, -7),
      cotton..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_Shirt oldDelegate) => false;
}
