import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_card.dart';
import '../widgets/app_chip.dart';

// 웹 직관 페이지 전용 색.
final Color _muted = AppColors.muted; // #7880a0
final Color _subtitle = AppColors.heroSub; // #8088a8 (헤더 설명)
final Color _descMuted = AppColors.textMuted; // #959bb6 (가이드 설명)
final Color _nameMuted = AppColors.nameMuted; // #aab0cc
final Color _tileSurface = AppColors.tileSurface; // #0e1018

class VisitScreen extends StatelessWidget {
  const VisitScreen({super.key});

  static const List<_VisitGuide> _guides = [
    _VisitGuide(title: '일본 그랑프리', description: '근본 넘치는 스즈카 서킷에서 펼쳐지는 그랑프리'),
    _VisitGuide(title: '중국 그랑프리', description: '상하이 여행을 함께 즐길 수 있는 그랑프리'),
    _VisitGuide(title: '싱가포르 그랑프리', description: '야경과 공연을 함께 즐기는 나이트 그랑프리'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: AppLayout.pagePadding(context),
          children: [
            const _VisitHeader(),
            const SizedBox(height: 14),
            const _GuideProgressCard(),
            const SizedBox(height: 12),
            for (final guide in VisitScreen._guides) ...[
              _VisitGuideCard(guide: guide),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}

class _VisitHeader extends StatelessWidget {
  const _VisitHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'FORMULA MAGAZINE KOREA',
            style: AppType.caption.copyWith(
              color: _muted,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.6,
            ),
          ),
          SizedBox(height: 4),
          Text(
            '직관 가이드',
            style: AppType.largeTitle.copyWith(color: AppColors.white),
          ),
          SizedBox(height: 8),
          Text(
            '포뮬러 매거진 코리아가 준비하는 아시아 그랑프리 직관 정보',
            style: AppType.subhead.copyWith(color: _subtitle),
          ),
        ],
      ),
    );
  }
}

class _GuideProgressCard extends StatelessWidget {
  const _GuideProgressCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: AppRadius.cardBorder,
      ),
      child: Padding(
        padding: EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'GUIDE IN PROGRESS',
              style: AppType.caption.copyWith(
                color: AppColors.textMuted,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.5,
              ),
            ),
            SizedBox(height: 8),
            Text(
              '아시아 그랑프리 직관 정보 준비 중',
              style: AppType.headline.copyWith(
                color: AppColors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: 8),
            Text(
              '이동, 숙소, 서킷 접근성, 여행 동선을 함께 볼 수 있는 가이드를 순차적으로 준비하고 있습니다.',
              style: AppType.subhead.copyWith(color: _nameMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _VisitGuideCard extends StatelessWidget {
  const _VisitGuideCard({required this.guide});

  final _VisitGuide guide;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  guide.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.headline.copyWith(color: AppColors.white),
                ),
              ),
              const SizedBox(width: 12),
              const AppChip(label: '가이드 준비 중', variant: AppChipVariant.neutral),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            guide.description,
            // 설명 문장은 큰 글씨에서 한 줄에 안 들어간다 — 자르지 않고 내려 쓴다.
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppType.subhead.copyWith(color: _descMuted),
          ),
          const SizedBox(height: 16),
          const _RelatedGrandPrixRow(),
        ],
      ),
    );
  }
}

class _RelatedGrandPrixRow extends StatelessWidget {
  const _RelatedGrandPrixRow();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _tileSurface,
        borderRadius: AppRadius.mediumBorder,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '관련 그랑프리',
            style: AppType.caption.copyWith(
              color: _nameMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            '직관 정보 준비 중',
            style: AppType.caption.copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _VisitGuide {
  const _VisitGuide({required this.title, required this.description});

  final String title;
  final String description;
}
