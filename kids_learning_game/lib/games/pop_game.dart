import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../services/game_utils.dart';
import '../services/sound_service.dart';
import '../services/strings.dart';
import '../services/tts_service.dart';
import '../widgets/app_theme.dart';
import '../widgets/celebration_layer.dart';
import '../widgets/game_scaffold.dart';

/// Balloons float up; pop the one with the asked letter.
/// Level 1: A-H slow, Level 2: A-Z, Level 3: small letters, faster.
class PopGame extends StatefulWidget {
  const PopGame({super.key, required this.level});
  final int level;

  /// Difficulty tier 1-3 (levels 1-3, 4-6, 7-9).
  int get t => (level + 2) ~/ 3;

  @override
  State<PopGame> createState() => _PopGameState();
}

class _Balloon {
  _Balloon(this.letter, this.x, this.speed, this.color);
  final String letter;
  final double x; // 0..1
  final double speed; // screen heights per second
  final Color color;
  double y = 1.1; // 0 = top, 1 = bottom
  double? poppedAt;
  double wobble = 0;
}

class _PopGameState extends State<PopGame> with SingleTickerProviderStateMixin {
  final _layer = GlobalKey<CelebrationLayerState>();
  late final Ticker _ticker;
  final List<_Balloon> balloons = [];
  Duration _last = Duration.zero;
  double _time = 0, _spawnTimer = 0;
  int _spawned = 0;
  late String target;
  double _lastHint = -10;

  String get pool => switch (widget.t) {
        1 => 'ABCDEFGH',
        2 => upperAZ,
        _ => lowerAZ,
      };
  double get speed => const [0.11, 0.14, 0.18][widget.t - 1];

  @override
  void initState() {
    super.initState();
    _newTarget();
    _ticker = createTicker(_tick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _newTarget() {
    target = pool[rnd.nextInt(pool.length)];
    TtsService.I.speak(tr('popQ', {'x': target}));
  }

  void _tick(Duration now) {
    final dt = ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = now;
    _time += dt;
    _spawnTimer += dt;
    if (_spawnTimer > 1.1 && balloons.where((b) => b.poppedAt == null).length < 7) {
      _spawnTimer = 0;
      _spawned++;
      final hasTarget = balloons.any((b) => b.letter == target && b.poppedAt == null && b.y > 0.3);
      final letter = (!hasTarget && _spawned % 2 == 0) ? target : pool[rnd.nextInt(pool.length)];
      var x = 0.1 + rnd.nextDouble() * 0.8;
      // keep some distance from the newest balloons
      for (var tries = 0; tries < 6; tries++) {
        if (balloons.where((b) => b.y > 0.8 && (b.x - x).abs() < 0.15).isEmpty) break;
        x = 0.1 + rnd.nextDouble() * 0.8;
      }
      balloons.add(_Balloon(letter, x, speed * (0.85 + rnd.nextDouble() * 0.3),
          AppColors.bubbles[rnd.nextInt(AppColors.bubbles.length)]));
    }
    for (final b in balloons) {
      if (b.poppedAt == null) b.y -= b.speed * dt;
      if (b.wobble > 0) b.wobble = max(0, b.wobble - dt * 2);
    }
    // Letting the right balloon fly away costs a heart.
    for (final b in balloons) {
      if (b.y < -0.3 && b.poppedAt == null && b.letter == target && _time - _lastHint > 2) {
        _lastHint = _time;
        gentleTryAgain(_layer);
      }
    }
    balloons.removeWhere((b) => b.y < -0.3 || (b.poppedAt != null && _time - b.poppedAt! > 0.5));
    setState(() {});
  }

  Future<void> _tap(_Balloon b) async {
    if (b.poppedAt != null) return;
    if (b.letter == target) {
      b.poppedAt = _time;
      SoundService.I.pop();
      if (!await rewardCorrect(context, _layer, speakPraise: false)) return;
      TtsService.I.speak(praise());
      await Future.delayed(const Duration(milliseconds: 1300));
      if (mounted) _newTarget();
    } else {
      b.wobble = 1;
      b.poppedAt = _time; // wrong balloon floats away as a puff
      gentleTryAgain(_layer);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      emoji: '🎈',
      title: tr('pop'),
      color: AppColors.blue,
      onRepeat: () => TtsService.I.speak(tr('popQ', {'x': target})),
      body: CelebrationLayer(
        key: _layer,
        game: 'pop',
        level: widget.level,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF7FD3FF), Color(0xFFD6F1FF)],
            ),
          ),
          child: LayoutBuilder(builder: (context, c) {
            final bw = min(120.0, c.maxWidth * 0.2);
            final bh = bw * 1.3;
            return Stack(clipBehavior: Clip.hardEdge, children: [
              const Positioned(left: 20, top: 30, child: Text('☁️', style: TextStyle(fontSize: 60))),
              const Positioned(right: 40, top: 90, child: Text('☁️', style: TextStyle(fontSize: 44))),
              for (final b in balloons)
                Positioned(
                  left: b.x * c.maxWidth - bw / 2 + sin(b.wobble * pi * 6) * 10,
                  top: b.y * c.maxHeight,
                  child: GestureDetector(
                    onTapDown: (_) => _tap(b),
                    child: b.poppedAt != null
                        ? SizedBox(width: bw, height: bh, child: const FittedBox(child: Text('💥')))
                        : _BalloonView(b: b, w: bw, h: bh),
                  ),
                ),
              // Target letter card
              Positioned(
                top: 10,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(30),
                      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 4))],
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Text('🎯 ', style: TextStyle(fontSize: 36)),
                      Text(target, style: kidText(56, color: AppColors.red)),
                    ]),
                  ),
                ),
              ),
            ]);
          }),
        ),
      ),
    );
  }
}

class _BalloonView extends StatelessWidget {
  const _BalloonView({required this.b, required this.w, required this.h});
  final _Balloon b;
  final double w, h;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: w,
      height: h,
      child: CustomPaint(
        painter: _BalloonPainter(b.color),
        child: Align(
          alignment: const Alignment(0, -0.35),
          child: Text(b.letter, style: kidText(w * 0.45, color: Colors.white)),
        ),
      ),
    );
  }
}

class _BalloonPainter extends CustomPainter {
  _BalloonPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final body = Rect.fromLTWH(0, 0, s.width, s.height * 0.78);
    canvas.drawOval(
        body,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.4, -0.5),
            colors: [Color.lerp(color, Colors.white, 0.45)!, color, AppColors.darker(color, 0.15)],
            stops: const [0, 0.55, 1],
          ).createShader(body));
    final knot = Path()
      ..moveTo(s.width / 2 - 7, s.height * 0.79)
      ..lineTo(s.width / 2 + 7, s.height * 0.79)
      ..lineTo(s.width / 2, s.height * 0.75)
      ..close();
    canvas.drawPath(knot, Paint()..color = AppColors.darker(color, 0.15));
    final string = Path()
      ..moveTo(s.width / 2, s.height * 0.79)
      ..quadraticBezierTo(s.width / 2 + 8, s.height * 0.88, s.width / 2, s.height);
    canvas.drawPath(
        string,
        Paint()
          ..color = Colors.white70
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    canvas.drawOval(
        Rect.fromLTWH(s.width * 0.2, s.height * 0.1, s.width * 0.16, s.height * 0.12),
        Paint()..color = Colors.white54);
  }

  @override
  bool shouldRepaint(covariant _BalloonPainter old) => old.color != color;
}
