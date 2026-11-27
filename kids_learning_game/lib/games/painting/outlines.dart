import 'dart:math';
import 'dart:ui';

/// Simple outline pictures made of fillable regions, drawn in a 100x100 box.
/// Regions later in the list sit on top (and win taps).
/// ASSET SWAP: you can add more pictures here by listing more Paths.
class OutlinePicture {
  OutlinePicture(this.name, this.emoji, this.regions);
  final String name;
  final String emoji;
  final List<Path> regions;
}

Path _rect(double x, double y, double w, double h) =>
    Path()..addRect(Rect.fromLTWH(x, y, w, h));
Path _rrect(double x, double y, double w, double h, double r) =>
    Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)));
Path _oval(double x, double y, double w, double h) =>
    Path()..addOval(Rect.fromLTWH(x, y, w, h));
Path _circle(double cx, double cy, double r) =>
    Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));
Path _poly(List<double> p) {
  final path = Path()..moveTo(p[0], p[1]);
  for (var i = 2; i < p.length; i += 2) {
    path.lineTo(p[i], p[i + 1]);
  }
  return path..close();
}

Path _union(List<Path> ps) =>
    ps.skip(1).fold(ps.first, (a, b) => Path.combine(PathOperation.union, a, b));

List<OutlinePicture> buildOutlines() => [
      OutlinePicture('House', '🏠', [
        _rect(64, 16, 10, 24), // chimney
        _poly([8, 48, 50, 12, 92, 48]), // roof
        _rect(18, 48, 64, 44), // wall
        _rrect(43, 66, 14, 26, 2), // door
        _rect(25, 56, 13, 12), // window
        _rect(62, 56, 13, 12), // window
      ]),
      OutlinePicture('Fish', '🐟', [
        _poly([70, 50, 94, 28, 94, 72]), // tail
        _poly([36, 34, 50, 12, 62, 34]), // fin
        _oval(12, 28, 64, 44), // body
        _oval(40, 38, 10, 24), // stripe
        _circle(26, 46, 5), // eye
      ]),
      OutlinePicture('Flower', '🌸', [
        _rect(48, 48, 4, 48), // stem
        _oval(52, 68, 22, 10), // leaf
        _oval(26, 78, 22, 10), // leaf
        for (var k = 0; k < 5; k++)
          _circle(50 + 17 * cos(-pi / 2 + k * 2 * pi / 5),
              34 + 17 * sin(-pi / 2 + k * 2 * pi / 5), 12),
        _circle(50, 34, 10), // centre
      ]),
      OutlinePicture('Sun', '☀️', [
        _union([
          for (var k = 0; k < 8; k++)
            _poly([
              50 + 46 * cos(k * pi / 4), 50 + 46 * sin(k * pi / 4),
              50 + 26 * cos(k * pi / 4 - 0.28), 50 + 26 * sin(k * pi / 4 - 0.28),
              50 + 26 * cos(k * pi / 4 + 0.28), 50 + 26 * sin(k * pi / 4 + 0.28),
            ]),
        ]), // rays
        _circle(50, 50, 26), // face
        _circle(41, 45, 4), // eye
        _circle(59, 45, 4), // eye
      ]),
      OutlinePicture('Tree', '🌳', [
        _rect(43, 58, 14, 38), // trunk
        _union([_circle(50, 34, 24), _circle(30, 50, 17), _circle(70, 50, 17)]), // leaves
        _circle(40, 32, 5), // apple
        _circle(62, 40, 5), // apple
        _circle(48, 54, 5), // apple
      ]),
      OutlinePicture('Car', '🚗', [
        _poly([26, 46, 36, 24, 64, 24, 76, 46]), // cabin
        _poly([39, 29, 61, 29, 69, 44, 31, 44]), // window
        _rrect(8, 44, 84, 24, 6), // body
        _circle(86, 52, 3.5), // light
        _circle(28, 70, 10), // wheel
        _circle(72, 70, 10), // wheel
      ]),
      OutlinePicture('Butterfly', '🦋', [
        _oval(8, 14, 40, 40), // wing
        _oval(52, 14, 40, 40), // wing
        _oval(14, 50, 32, 34), // wing
        _oval(54, 50, 32, 34), // wing
        _circle(28, 34, 7), // spot
        _circle(72, 34, 7), // spot
        _rrect(46, 18, 8, 66, 4), // body
        _circle(50, 13, 6), // head
      ]),
      OutlinePicture('Ice cream', '🍦', [
        _poly([33, 52, 67, 52, 50, 97]), // cone
        _circle(50, 44, 18), // scoop
        _circle(50, 24, 14), // scoop
        _circle(50, 8, 5), // cherry
      ]),
      OutlinePicture('Balloon', '🎈', [
        _poly([50, 74, 45, 98, 55, 98]), // string tie
        _poly([45, 66, 55, 66, 50, 76]), // knot
        _oval(22, 4, 56, 66), // balloon
        _oval(32, 14, 10, 18), // shine
      ]),
    ];
