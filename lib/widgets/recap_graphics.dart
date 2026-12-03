import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../data/country_flags.dart';
import '../models/licensed_image.dart';
import '../theme/app_colors.dart';
import 'circuit_map.dart';
import 'licensed_image_view.dart';

/// 시즌 리캡 전용 그래픽 부품(2026-12 리디자인).
///
/// 첫 버전은 장마다 "작은 글 + 큰 글"뿐이라 밋밋했다. 음악 앱 연말 리캡들이
/// 사진 콜라주·스티커·도형으로 장마다 다른 그림을 만드는 것을 참고해, 우리가
/// 권리 걱정 없이 쓸 수 있는 재료(서킷 지도·국기·팀 컬러·직접 그린 도형·
/// 라이선스 확인한 사진)로 장마다 다른 그림을 만든다. 공식 로고는 쓰지 않는다.
///
/// 리캡은 테마와 무관한 검정 표면이라 여기 색은 전부 `pureWhite`·팀 컬러다.

/// 팀 컬러 면 위에 올릴 글자색. 밝은 팀 컬러(하스·메르세데스 등) 위 흰 글씨는
/// 읽히지 않는다.
Color recapOnAccent(Color accent) =>
    accent.computeLuminance() > 0.45 ? Colors.black : AppColors.pureWhite;

/// 어두운 팀 컬러(레드불 남색 등)는 검정 바탕에서 선·글자로 쓰면 묻힌다.
/// 선과 강조 글자에는 이 밝힌 색을 쓴다.
Color recapBrightAccent(Color accent) {
  final hsl = HSLColor.fromColor(accent);
  return hsl.lightness >= 0.5 ? accent : hsl.withLightness(0.55).toColor();
}

/// 장의 바탕색. 전부 검정이면 넘겨도 같은 화면처럼 보여서, 몇 장은 팀 컬러를
/// 꽉 채우거나(solid) 밝은 종이색(light)으로 바꾼다.
enum RecapTone { dark, solid, light }

/// 밝은 장의 종이색과 그 위 글자색.
const Color recapPaper = Color(0xFFF3EEE4);
const Color recapPaperInk = Color(0xFF141414);

/// 그 장의 글자색. dark → 흰색, light → 검정, solid → 팀 컬러 위에서 읽히는 쪽.
Color recapInkFor(RecapTone tone, Color accent) => switch (tone) {
  RecapTone.dark => AppColors.pureWhite,
  RecapTone.light => recapPaperInk,
  RecapTone.solid => recapOnAccent(accent),
};

/// 장의 글자색을 아래 위젯들에 내려 준다. 리캡 글자·도형은 `pureWhite` 를 직접
/// 쓰지 말고 이 값을 읽을 것(밝은 장에서 안 보인다).
class RecapInk extends InheritedWidget {
  const RecapInk({super.key, required this.ink, required super.child});

  final Color ink;

  static Color of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RecapInk>()?.ink ??
      AppColors.pureWhite;

  @override
  bool updateShouldNotify(RecapInk oldWidget) => oldWidget.ink != ink;
}

/// 리캡 전용 굵기. 앱의 "w700 을 넘기지 말 것" 규칙의 예외다(2026-12 결정) —
/// 리캡은 공유되는 포스터라 큰 글자·숫자만 Pretendard ExtraBold/Black 을 쓴다.
const FontWeight recapHeavy = FontWeight.w900;
const FontWeight recapStrong = FontWeight.w800;

enum RecapBackdropStyle { glow, stripes, checker, rings, night, grid }

/// 장 배경. 검정 + 팀 컬러 빛은 공통이고, 그 위에 장마다 다른 도형을 얹는다.
class RecapBackdrop extends StatelessWidget {
  const RecapBackdrop({
    super.key,
    required this.accent,
    required this.style,
    this.variant = 0,
    this.tone = RecapTone.dark,
  });

  final Color accent;
  final RecapBackdropStyle style;
  final RecapTone tone;

  /// 장 번호. 빛이 번지는 모서리를 장마다 바꾼다.
  final int variant;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _BackdropPainter(accent, style, variant, tone),
      child: const SizedBox.expand(),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.accent, this.style, this.variant, this.tone);

  final Color accent;
  final RecapBackdropStyle style;
  final int variant;
  final RecapTone tone;

  static const List<Alignment> _glow = [
    Alignment(-0.9, -1.0),
    Alignment(1.0, -0.8),
    Alignment(-1.0, 0.2),
    Alignment(0.9, -1.1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final night = style == RecapBackdropStyle.night;
    final dark = tone == RecapTone.dark;
    if (dark) {
      canvas.drawRect(rect, Paint()..color = Colors.black);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: night ? const Alignment(0.6, -1.0) : _glow[variant % 4],
            radius: 1.5,
            colors: [
              // 새벽 장은 팀 컬러 대신 밤하늘 남색으로 분위기를 바꾼다.
              (night ? const Color(0xFF27306B) : accent).withValues(alpha: 0.6),
              Colors.black,
            ],
          ).createShader(rect),
      );
    } else if (tone == RecapTone.solid) {
      canvas.drawRect(rect, Paint()..color = accent);
      // 아래로 갈수록 살짝 어둡게 — 납작한 단색보다 깊이가 생긴다.
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withValues(alpha: 0),
              Colors.black.withValues(alpha: 0.28),
            ],
          ).createShader(rect),
      );
    } else {
      canvas.drawRect(rect, Paint()..color = recapPaper);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: _glow[variant % 4],
            radius: 1.2,
            colors: [
              accent.withValues(alpha: 0.22),
              accent.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    }
    // 도형 색: 검정 장은 흰색, 단색 장은 그 위 글자색, 밝은 장은 팀 컬러.
    // 밝은 바탕에서는 같은 투명도가 덜 보여서 조금 더 진하게 칠한다.
    final white = switch (tone) {
      RecapTone.dark => AppColors.pureWhite,
      RecapTone.solid => recapOnAccent(accent),
      RecapTone.light => accent,
    };
    final boost = dark ? 1.0 : 1.7;
    switch (style) {
      case RecapBackdropStyle.glow:
        break;
      case RecapBackdropStyle.stripes:
        // 오른쪽 위를 가로지르는 레이싱 스트라이프.
        canvas.save();
        canvas.translate(size.width, 0);
        canvas.rotate(-math.pi / 5);
        final bands = [
          (0.0, 46.0, (dark ? accent : white).withValues(alpha: dark ? 0.95 : 0.2)),
          (56.0, 16.0, white.withValues(alpha: dark ? 0.85 : 0.3)),
          (82.0, 8.0, (dark ? accent : white).withValues(alpha: dark ? 0.6 : 0.15)),
        ];
        for (final (offset, width, color) in bands) {
          canvas.drawRect(
            Rect.fromLTWH(-size.height, 150 + offset, size.height * 2, width),
            Paint()..color = color,
          );
        }
        canvas.restore();
      case RecapBackdropStyle.checker:
        // 오른쪽 아래로 사라지는 체커기.
        const cell = 26.0;
        canvas.save();
        canvas.translate(size.width, size.height);
        canvas.rotate(-math.pi / 9);
        for (var row = 0; row < 7; row++) {
          for (var col = 0; col < 12; col++) {
            if ((row + col).isOdd) continue;
            final fade = (1 - col / 12) * (1 - row / 9);
            canvas.drawRect(
              Rect.fromLTWH(-(col + 1) * cell + 40, -(row + 1) * cell - 60,
                  cell, cell),
              Paint()..color = white.withValues(alpha: 0.16 * fade * boost),
            );
          }
        }
        canvas.restore();
      case RecapBackdropStyle.rings:
        final center = Offset(size.width * 0.86, size.height * 0.34);
        for (var i = 1; i <= 7; i++) {
          canvas.drawCircle(
            center,
            i * 54.0,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = i.isEven ? 1 : 2
              ..color = white.withValues(alpha: (0.09 - i * 0.008) * boost),
          );
        }
      case RecapBackdropStyle.night:
        // 별 — 장을 다시 그려도 같은 자리에 찍히도록 씨앗을 고정한다.
        final random = math.Random(7);
        for (var i = 0; i < 70; i++) {
          final position = Offset(
            random.nextDouble() * size.width,
            random.nextDouble() * size.height * 0.7,
          );
          canvas.drawCircle(
            position,
            0.6 + random.nextDouble() * 1.3,
            Paint()
              ..color = white.withValues(
                alpha: 0.25 + random.nextDouble() * 0.55,
              ),
          );
        }
      case RecapBackdropStyle.grid:
        // 스타팅 그리드 칸(ㄷ자) 두 줄.
        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = white.withValues(alpha: 0.09 * boost);
        for (var i = 0; i < 9; i++) {
          final left = i.isEven;
          final x = size.width - (left ? 150.0 : 78.0);
          final y = 90.0 + i * 82.0;
          canvas.drawPath(
            Path()
              ..moveTo(x, y + 34)
              ..lineTo(x, y)
              ..lineTo(x + 56, y)
              ..lineTo(x + 56, y + 34),
            paint,
          );
        }
    }
  }

  @override
  bool shouldRepaint(covariant _BackdropPainter old) =>
      old.accent != accent ||
      old.style != style ||
      old.variant != variant ||
      old.tone != tone;
}

/// 기울어진 스티커 라벨. 장 머리말을 작은 회색 글씨 대신 색 면으로 만든다.
class RecapSticker extends StatelessWidget {
  const RecapSticker(
    this.text, {
    super.key,
    required this.color,
    this.angle = -0.035,
  });

  final String text;
  final Color color;
  final double angle;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: recapOnAccent(color),
            fontSize: 13,
            fontWeight: recapStrong,
            letterSpacing: 0.6,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}

/// 동그란 국기.
class RecapFlag extends StatelessWidget {
  const RecapFlag({
    super.key,
    required this.countryKo,
    required this.size,
    this.dimmed = false,
  });

  final String countryKo;
  final double size;

  /// 안 본 레이스: 흑백 + 흐리게.
  final bool dimmed;

  static const ColorFilter _greyscale = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  @override
  Widget build(BuildContext context) {
    final asset = getCountryFlagAsset(countryKo);
    Widget flag = asset == null
        ? ColoredBox(color: AppColors.pureWhite.withValues(alpha: 0.2))
        : SvgPicture.asset(asset, fit: BoxFit.cover);
    if (dimmed) {
      flag = Opacity(
        opacity: 0.3,
        child: ColorFiltered(colorFilter: _greyscale, child: flag),
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(child: flag),
    );
  }
}

/// 한 칸이 레이스 하나인 고리. 챙겨본 레이스만 불이 들어온다.
class RecapSegmentRing extends StatelessWidget {
  const RecapSegmentRing({
    super.key,
    required this.lit,
    required this.color,
    required this.child,
    this.progress = 1,
  });

  final List<bool> lit;
  final Color color;
  final Widget child;

  /// 0→1 로 가면서 칸이 차례로 켜진다.
  final double progress;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(
        painter: _SegmentRingPainter(lit, color, progress),
        child: Center(child: child),
      ),
    );
  }
}

class _SegmentRingPainter extends CustomPainter {
  _SegmentRingPainter(this.lit, this.color, this.progress);

  final List<bool> lit;
  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final count = lit.length;
    if (count == 0) return;
    const stroke = 16.0;
    final rect = (Offset.zero & size).deflate(stroke / 2 + 2);
    const gap = 0.05;
    final sweep = math.pi * 2 / count - gap;
    final shown = (count * progress).ceil();
    for (var i = 0; i < count; i++) {
      final on = lit[i] && i < shown;
      canvas.drawArc(
        rect,
        -math.pi / 2 + i * (sweep + gap) + gap / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = on ? color : AppColors.pureWhite.withValues(alpha: 0.13),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SegmentRingPainter old) =>
      old.progress != progress || old.lit != lit || old.color != color;
}

final Map<String, String> _circuitSvgByRaceId = {};

/// 리캡에 쓸 서킷 지도를 미리 읽어 둔다. 없는 에셋은 조용히 건너뛴다.
Future<void> precacheRecapCircuits(Iterable<String> raceIds) async {
  for (final id in raceIds) {
    if (_circuitSvgByRaceId.containsKey(id)) continue;
    try {
      _circuitSvgByRaceId[id] = await rootBundle.loadString(
        'assets/circuits/$id.svg',
      );
    } catch (_) {
      // 지도가 없는 그랑프리 — 그 장은 지도 없이 나온다.
    }
  }
}

/// 서킷 지도(번들 SVG)를 한 가지 색으로 그린다.
class RecapCircuit extends StatelessWidget {
  const RecapCircuit({super.key, required this.raceId, required this.color});

  final String raceId;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ColorFiltered(
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      child: SvgCircuitMap(
        assetPath: 'assets/circuits/$raceId.svg',
        source: _circuitSvgByRaceId[raceId],
        showPlaceholder: false,
      ),
    );
  }
}

/// 흰 테두리 사진(폴라로이드). 살짝 기울여 스크랩북처럼 붙인다.
class RecapPolaroid extends StatelessWidget {
  const RecapPolaroid({
    super.key,
    required this.image,
    required this.caption,
    this.angle = 0.05,
    this.aspectRatio = 4 / 3,
  });

  final LicensedImage image;
  final String caption;
  final double angle;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
        decoration: BoxDecoration(
          color: AppColors.pureWhite,
          borderRadius: BorderRadius.circular(3),
          boxShadow: const [
            BoxShadow(
              color: Color(0x99000000),
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: aspectRatio,
              child: Image.network(
                image.imageUrl,
                fit: BoxFit.cover,
                alignment: licensedImageAlignment(image.objectPosition),
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: Color(0xFF1C1C1E)),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.black,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 동그란 사진 스티커. 사진 한 장을 여러 장에서 다른 모습으로 다시 쓰려고
/// 흑백으로 바꾼 뒤 팀 컬러를 입힌다(듀오톤) — [tint] 가 null 이면 흑백 그대로.
class RecapPhotoSticker extends StatelessWidget {
  const RecapPhotoSticker({
    super.key,
    required this.image,
    required this.size,
    this.tint,
    this.angle = -0.06,
  });

  final LicensedImage image;
  final double size;
  final Color? tint;
  final double angle;

  // 흑백 + 밝기 올림(팀 컬러를 곱하면 어두워지므로 미리 띄운다).
  static const ColorFilter _mono = ColorFilter.matrix(<double>[
    0.30, 0.95, 0.10, 0, 30, //
    0.30, 0.95, 0.10, 0, 30, //
    0.30, 0.95, 0.10, 0, 30, //
    0, 0, 0, 1, 0, //
  ]);

  @override
  Widget build(BuildContext context) {
    Widget photo = ColorFiltered(
      colorFilter: _mono,
      child: Image.network(
        image.imageUrl,
        fit: BoxFit.cover,
        alignment: licensedImageAlignment(image.objectPosition),
        errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xFF2C2C2E)),
      ),
    );
    final tint = this.tint;
    if (tint != null) {
      photo = ColorFiltered(
        colorFilter: ColorFilter.mode(tint, BlendMode.multiply),
        child: photo,
      );
    }
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: RecapInk.of(context),
          shape: BoxShape.circle,
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 14,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: ClipOval(child: photo),
      ),
    );
  }
}

/// 직관 티켓. 현장에 다녀온 그랑프리마다 한 장 — 종이 티켓처럼 양옆이 파이고
/// 오른쪽에 절취선이 있다.
class RecapTicket extends StatelessWidget {
  const RecapTicket({
    super.key,
    required this.countryKo,
    required this.title,
    required this.subtitle,
    required this.date,
    required this.stub,
    required this.accent,
    this.angle = 0,
  });

  final String countryKo;
  final String title;
  final String subtitle;
  final String date;

  /// 오른쪽 조각에 크게 찍는 글자(라운드 "R3").
  final String stub;
  final Color accent;
  final double angle;

  static const double _stubWidth = 84;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: ClipPath(
        clipper: const _TicketClipper(_stubWidth),
        child: Container(
          height: 112,
          color: recapPaper,
          child: Row(
            children: [
              Container(width: 8, color: accent),
              const SizedBox(width: 12),
              RecapFlag(countryKo: countryKo, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        maxLines: 1,
                        style: const TextStyle(
                          color: recapPaperInk,
                          fontSize: 21,
                          fontWeight: recapHeavy,
                          height: 1.15,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: recapPaperInk.withValues(alpha: 0.7),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      date,
                      style: const TextStyle(
                        color: recapPaperInk,
                        fontSize: 12.5,
                        fontWeight: recapStrong,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              // 절취선.
              CustomPaint(
                size: const Size(1, double.infinity),
                painter: _DashPainter(recapPaperInk.withValues(alpha: 0.35)),
              ),
              SizedBox(
                width: _stubWidth,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '직관',
                      style: TextStyle(
                        color: recapPaperInk.withValues(alpha: 0.7),
                        fontSize: 11.5,
                        fontWeight: recapStrong,
                        letterSpacing: 1,
                      ),
                    ),
                    Text(
                      stub,
                      style: const TextStyle(
                        color: recapPaperInk,
                        fontSize: 28,
                        fontWeight: recapHeavy,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Icon(Icons.verified_rounded, size: 18, color: accent),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TicketClipper extends CustomClipper<Path> {
  const _TicketClipper(this.stubWidth);

  final double stubWidth;

  @override
  Path getClip(Size size) {
    const radius = 14.0;
    const notch = 9.0;
    final x = size.width - stubWidth;
    final body = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(radius),
        ),
      );
    // 절취선 위아래의 반원 홈.
    final holes = Path()
      ..addOval(Rect.fromCircle(center: Offset(x, 0), radius: notch))
      ..addOval(Rect.fromCircle(center: Offset(x, size.height), radius: notch));
    return Path.combine(PathOperation.difference, body, holes);
  }

  @override
  bool shouldReclip(covariant _TicketClipper old) => old.stubWidth != stubWidth;
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    for (var y = 14.0; y < size.height - 12; y += 9) {
      canvas.drawLine(Offset(0, y), Offset(0, y + 4.5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) => old.color != color;
}

class RecapStamp {
  const RecapStamp({
    required this.countryKo,
    required this.label,
    required this.watched,
    this.attended = false,
    this.favorite = false,
  });

  final String countryKo;
  final String label;
  final bool watched;
  final bool attended;
  final bool favorite;
}

/// 그랑프리 여권 도장판. 챙겨본 레이스는 색 국기, 안 본 레이스는 흐린 흑백.
class RecapStampGrid extends StatelessWidget {
  const RecapStampGrid({super.key, required this.stamps, required this.accent});

  final List<RecapStamp> stamps;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 높이에 맞는 가장 큰 칸 크기를 고른다(작은 화면에서도 넘치지 않게).
        var columns = 5;
        late double cell;
        const labelHeight = 20.0;
        for (; columns <= 8; columns++) {
          cell = constraints.maxWidth / columns;
          final rows = (stamps.length / columns).ceil();
          if (rows * (cell + labelHeight) <= constraints.maxHeight) break;
        }
        final diameter = math.min(cell - 14, 64.0);
        return Center(
          child: Wrap(
            children: [
              for (var i = 0; i < stamps.length; i++)
                SizedBox(
                  width: cell,
                  height: cell + labelHeight,
                  child: _Stamp(
                    stamp: stamps[i],
                    diameter: diameter,
                    accent: accent,
                    // 도장은 반듯하게 찍히지 않는다 — 칸마다 조금씩 돌린다.
                    angle: ((i * 37) % 11 - 5) * 0.022,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Stamp extends StatelessWidget {
  const _Stamp({
    required this.stamp,
    required this.diameter,
    required this.accent,
    required this.angle,
  });

  final RecapStamp stamp;
  final double diameter;
  final Color accent;
  final double angle;

  @override
  Widget build(BuildContext context) {
    final ink = RecapInk.of(context);
    final ring = stamp.attended
        ? accent
        : ink.withValues(alpha: stamp.watched ? 0.9 : 0.18);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Transform.rotate(
          angle: stamp.watched ? angle : 0,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                padding: EdgeInsets.all(stamp.attended ? 3 : 2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: ring,
                    width: stamp.attended ? 3 : 1.5,
                  ),
                ),
                child: RecapFlag(
                  countryKo: stamp.countryKo,
                  size: diameter - (stamp.attended ? 12 : 7),
                  dimmed: !stamp.watched,
                ),
              ),
              if (stamp.favorite)
                Positioned(
                  right: -5,
                  top: -5,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: ink,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.star_rounded,
                      size: 14,
                      color: recapOnAccent(ink),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        // 긴 이름(사우디아라비아)은 자르지 않고 칸 폭에 맞게 줄인다.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              stamp.label,
              maxLines: 1,
              style: TextStyle(
                color: ink.withValues(
                  alpha: stamp.watched ? 0.85 : 0.35,
                ),
                fontSize: 10,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class RecapBoardRow {
  const RecapBoardRow({
    required this.position,
    required this.name,
    required this.points,
    required this.color,
    this.highlight = false,
  });

  final int position;
  final String name;
  final num points;
  final Color color;
  final bool highlight;
}

/// 챔피언십 순위 막대. 내 드라이버 줄만 팀 컬러로 채운다.
class RecapLeaderboard extends StatelessWidget {
  const RecapLeaderboard({super.key, required this.rows, this.progress = 1});

  final List<RecapBoardRow> rows;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final max = rows.fold<num>(1, (m, r) => r.points > m ? r.points : m);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 26,
                  child: Text(
                    '${row.position}',
                    style: TextStyle(
                      color: AppColors.pureWhite.withValues(
                        alpha: row.highlight ? 1 : 0.55,
                      ),
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width =
                          constraints.maxWidth *
                          (0.3 + 0.7 * row.points / max) *
                          (0.35 + 0.65 * progress);
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          width: width,
                          height: row.highlight ? 54 : 40,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: row.highlight
                                ? row.color
                                : AppColors.pureWhite.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: row.highlight
                                ? null
                                : Border(
                                    left: BorderSide(
                                      color: row.color,
                                      width: 4,
                                    ),
                                  ),
                          ),
                          alignment: Alignment.centerLeft,
                          child: Text(
                            row.name,
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            softWrap: false,
                            style: TextStyle(
                              color: row.highlight
                                  ? recapOnAccent(row.color)
                                  : AppColors.pureWhite.withValues(alpha: 0.8),
                              fontSize: row.highlight ? 19 : 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                SizedBox(
                  width: 50,
                  child: Text(
                    row.points == row.points.roundToDouble()
                        ? '${row.points.round()}'
                        : row.points.toStringAsFixed(1),
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: AppColors.pureWhite.withValues(
                        alpha: row.highlight ? 1 : 0.55,
                      ),
                      fontSize: row.highlight ? 17 : 14,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class RecapTile {
  const RecapTile({
    required this.label,
    required this.value,
    this.icon,
    this.filled = false,
  });

  final String label;
  final String value;
  final IconData? icon;

  /// 팀 컬러로 채운 강조 칸.
  final bool filled;
}

/// 숫자 타일. [columns] 칸씩 줄을 나누고, 마지막 줄은 남는 칸끼리 폭을 나눈다.
class RecapTiles extends StatelessWidget {
  const RecapTiles({
    super.key,
    required this.tiles,
    required this.accent,
    this.columns = 2,
    this.compact = false,
  });

  final List<RecapTile> tiles;
  final Color accent;
  final int columns;

  /// 요약 장처럼 칸이 많을 때: 값 글씨를 줄인다.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final rows = <List<RecapTile>>[];
    for (var i = 0; i < tiles.length; i += columns) {
      rows.add(tiles.sublist(i, math.min(i + columns, tiles.length)));
    }
    final gap = compact ? 8.0 : 10.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var r = 0; r < rows.length; r++)
          Padding(
            padding: EdgeInsets.only(top: r == 0 ? 0 : gap),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var c = 0; c < rows[r].length; c++) ...[
                    if (c > 0) SizedBox(width: gap),
                    Expanded(child: _tile(context, rows[r][c])),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _tile(BuildContext context, RecapTile tile) {
    final ink = RecapInk.of(context);
    final foreground = tile.filled ? recapOnAccent(accent) : ink;
    return Container(
      padding: EdgeInsets.fromLTRB(14, compact ? 10 : 14, 12, compact ? 10 : 14),
      decoration: BoxDecoration(
        color: tile.filled
            ? accent
            : ink.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              if (tile.icon != null) ...[
                Icon(
                  tile.icon,
                  size: compact ? 14 : 16,
                  color: foreground.withValues(alpha: 0.75),
                ),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(
                  tile.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground.withValues(alpha: 0.75),
                    fontSize: compact ? 11.5 : 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 3 : 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              tile.value,
              maxLines: 1,
              style: TextStyle(
                color: foreground,
                fontSize: compact ? 22 : 44,
                fontWeight: recapStrong,
                height: 1.1,
                letterSpacing: compact ? -0.2 : -1,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class RecapResult {
  const RecapResult({
    required this.countryKo,
    required this.label,
    required this.finish,
    required this.classified,
    required this.scored,
  });

  final String countryKo;
  final String label;
  final int finish;
  final bool classified;
  final bool scored;
}

/// 레이스별 성적표 — 한 칸이 그랑프리 하나. 우승은 흰 칸, 포디움은 팀 컬러 칸.
class RecapResultGrid extends StatelessWidget {
  const RecapResultGrid({
    super.key,
    required this.results,
    required this.accent,
  });

  final List<RecapResult> results;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        var columns = 4;
        late double width;
        late double height;
        const gap = 6.0;
        for (; columns <= 8; columns++) {
          width = (constraints.maxWidth - gap * (columns - 1)) / columns;
          height = width * 0.92;
          final rows = (results.length / columns).ceil();
          if (rows * height + (rows - 1) * gap <= constraints.maxHeight) break;
        }
        return Center(
          child: Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final result in results)
                SizedBox(
                  width: width - 0.01,
                  height: height,
                  child: _cell(result, width),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _cell(RecapResult result, double width) {
    final win = result.classified && result.finish == 1;
    final podium = result.classified && result.finish <= 3;
    final Color background;
    final Color foreground;
    if (win) {
      background = AppColors.pureWhite;
      foreground = Colors.black;
    } else if (podium) {
      background = accent;
      foreground = recapOnAccent(accent);
    } else if (result.scored) {
      background = AppColors.pureWhite.withValues(alpha: 0.16);
      foreground = AppColors.pureWhite;
    } else {
      background = AppColors.pureWhite.withValues(alpha: 0.05);
      foreground = AppColors.pureWhite.withValues(alpha: 0.5);
    }
    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              RecapFlag(countryKo: result.countryKo, size: width * 0.24),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  result.label,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  softWrap: false,
                  style: TextStyle(
                    color: foreground.withValues(alpha: 0.7),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              result.classified ? 'P${result.finish}' : 'DNF',
              style: TextStyle(
                color: foreground,
                fontSize: result.classified ? 22 : 15,
                fontWeight: FontWeight.w700,
                height: 1.0,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 팀메이트 맞대결 한 줄: 양 끝 숫자 + 가운데 갈라진 막대.
class RecapDuelBar extends StatelessWidget {
  const RecapDuelBar({
    super.key,
    required this.label,
    required this.wins,
    required this.losses,
    required this.color,
    this.progress = 1,
  });

  final String label;
  final int wins;
  final int losses;
  final Color color;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final total = wins + losses;
    final share = total == 0 ? 0.5 : wins / total;
    // 가운데(0.5)에서 실제 비율로 벌어지는 애니메이션.
    final shown = 0.5 + (share - 0.5) * progress;
    const number = TextStyle(
      color: AppColors.pureWhite,
      fontSize: 48,
      fontWeight: recapHeavy,
      height: 1.0,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('$wins', style: number),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.pureWhite.withValues(alpha: 0.7),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            Text(
              '$losses',
              style: number.copyWith(
                color: AppColors.pureWhite.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(7),
          child: SizedBox(
            height: 14,
            child: Row(
              // 자식이 없는 색 상자는 늘려 주지 않으면 높이 0 으로 사라진다.
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: (shown * 1000).round().clamp(1, 999),
                  child: ColoredBox(color: color),
                ),
                const SizedBox(width: 3),
                Expanded(
                  flex: ((1 - shown) * 1000).round().clamp(1, 999),
                  child: ColoredBox(
                    color: AppColors.pureWhite.withValues(alpha: 0.22),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 톱니 테두리 배지(로제트). 관람 유형·팬 유형 장의 주인공.
class RecapEmblem extends StatelessWidget {
  const RecapEmblem({
    super.key,
    required this.icon,
    required this.color,
    this.size = 190,
    this.iconColor,
  });

  final IconData icon;
  final Color color;
  final double size;

  /// 기본은 배지 색 위에서 읽히는 흑/백. 단색 장의 흰 배지엔 팀 컬러를 준다.
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _EmblemPainter(color),
        child: Center(
          child: Icon(
            icon,
            size: size * 0.4,
            color: iconColor ?? recapOnAccent(color),
          ),
        ),
      ),
    );
  }
}

class _EmblemPainter extends CustomPainter {
  _EmblemPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    const points = 18;
    final path = Path();
    for (var i = 0; i < points * 2; i++) {
      final radius = i.isEven ? outer : outer * 0.88;
      final angle = math.pi * i / points - math.pi / 2;
      final point = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      i == 0 ? path.moveTo(point.dx, point.dy) : path.lineTo(point.dx, point.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawCircle(
      center,
      outer * 0.72,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = recapOnAccent(color).withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(covariant _EmblemPainter old) => old.color != color;
}

/// 구불구불한 도로와 양 끝 핀 — "서울에서 부산까지 n번 왕복".
class RecapRoad extends StatelessWidget {
  const RecapRoad({
    super.key,
    required this.color,
    required this.from,
    required this.to,
    this.progress = 1,
  });

  final Color color;
  final String from;
  final String to;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _RoadPainter(color, from, to, progress, RecapInk.of(context)),
      child: const SizedBox.expand(),
    );
  }
}

class _RoadPainter extends CustomPainter {
  _RoadPainter(this.color, this.from, this.to, this.progress, this.ink);

  /// 도로·핀 색(그 장의 글자색).
  final Color ink;
  final Color color;
  final String from;
  final String to;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final start = Offset(w * 0.12, h * 0.16);
    final end = Offset(w * 0.86, h * 0.84);
    final road = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(w * 0.95, h * 0.1, w * 0.9, h * 0.5, w * 0.5, h * 0.5)
      ..cubicTo(w * 0.05, h * 0.5, w * 0.1, h * 0.92, end.dx, end.dy);
    canvas.drawPath(
      road,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 26
        ..strokeCap = StrokeCap.round
        ..color = ink.withValues(alpha: 0.1),
    );
    // 중앙선 점선.
    final metric = road.computeMetrics().first;
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = ink.withValues(alpha: 0.5);
    for (var d = 0.0; d < metric.length; d += 22) {
      canvas.drawPath(metric.extractPath(d, d + 11), dash);
    }
    // 달려온 구간.
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
    final head = metric.getTangentForOffset(metric.length * progress);
    if (head != null) {
      canvas.drawCircle(head.position, 9, Paint()..color = ink);
      canvas.drawCircle(head.position, 5, Paint()..color = color);
    }
    _pin(canvas, start, from, above: true);
    _pin(canvas, end, to, above: false);
  }

  void _pin(Canvas canvas, Offset at, String label, {required bool above}) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: recapOnAccent(ink),
          fontSize: 13,
          fontWeight: FontWeight.w700,
          // TextPainter 는 앱 테마 글꼴을 물려받지 않는다.
          fontFamily: 'Pretendard',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final box = Rect.fromCenter(
      center: at + Offset(0, above ? -30 : 30),
      width: painter.width + 18,
      height: painter.height + 10,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(8)),
      Paint()..color = ink,
    );
    painter.paint(canvas, box.topLeft + const Offset(9, 5));
  }

  @override
  bool shouldRepaint(covariant _RoadPainter old) =>
      old.progress != progress || old.color != color || old.ink != ink;
}

/// 라운드별 누적 포인트 그래프. 왼쪽에서 오른쪽으로 그려진다.
class RecapPointsChart extends StatelessWidget {
  const RecapPointsChart({
    super.key,
    required this.values,
    required this.color,
    this.progress = 1,
  });

  final List<num> values;
  final Color color;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _ChartPainter(values, color, progress),
      child: const SizedBox.expand(),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.values, this.color, this.t);

  final List<num> values;
  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final max = values.fold<num>(1, (m, v) => v > m ? v : m).toDouble();
    const top = 12.0;
    final height = size.height - top - 4;
    Offset at(int i) => Offset(
      values.length == 1 ? 0 : size.width * i / (values.length - 1),
      top + height - height * (values[i] / max),
    );
    // 가로 눈금.
    for (var i = 0; i <= 3; i++) {
      final y = top + height * i / 3;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = AppColors.pureWhite.withValues(alpha: i == 3 ? 0.3 : 0.1)
          ..strokeWidth = 1,
      );
    }
    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      line.lineTo(at(i).dx, at(i).dy);
    }
    final metrics = line.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final metric = metrics.first;
    final shown = metric.extractPath(0, metric.length * t);
    final end =
        metric.getTangentForOffset(metric.length * t)?.position ?? at(0);

    final fill = Path.from(shown)
      ..lineTo(end.dx, top + height)
      ..lineTo(0, top + height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.6), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      shown,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = AppColors.pureWhite,
    );
    // 라운드마다 점 — 포인트를 딴 주말과 빈손인 주말이 보인다.
    for (var i = 0; i < values.length; i++) {
      if (at(i).dx > end.dx + 0.5) break;
      canvas.drawCircle(at(i), 3, Paint()..color = Colors.black);
      canvas.drawCircle(
        at(i),
        3,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = AppColors.pureWhite,
      );
    }
    canvas.drawCircle(end, 8, Paint()..color = color);
    canvas.drawCircle(
      end,
      8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = AppColors.pureWhite,
    );
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) =>
      old.t != t || old.values != values || old.color != color;
}

/// 앱 서명: 아이콘 + "비아 포뮬러". 공유된 이미지가 어느 앱에서 나왔는지 알린다.
class RecapBrand extends StatelessWidget {
  const RecapBrand({super.key, required this.caption, this.large = false});

  final String caption;

  /// 마지막 요약 장: 아이콘과 글자를 키운다.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final ink = RecapInk.of(context);
    final icon = large ? 44.0 : 24.0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: icon,
          height: icon,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(icon * 0.24),
            // 아이콘 바탕이 검정이라 검정 장에서 경계가 사라진다.
            border: Border.all(
              color: ink.withValues(alpha: 0.28),
            ),
          ),
          child: Image.asset('assets/icon/app_icon.png', fit: BoxFit.cover),
        ),
        SizedBox(width: large ? 12 : 8),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '비아 포뮬러',
                style: TextStyle(
                  color: ink,
                  fontSize: large ? 24 : 15,
                  fontWeight: recapStrong,
                  height: 1.15,
                  letterSpacing: -0.2,
                ),
              ),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: ink.withValues(alpha: 0.6),
                  fontSize: large ? 12 : 10.5,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
