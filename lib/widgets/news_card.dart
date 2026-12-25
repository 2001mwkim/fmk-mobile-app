import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/news_item.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import 'app_card.dart';

/// 한국어 브리핑 소식 카드 — 출처·발행 시각, 제목, 2~3줄 브리핑, 원문 링크.
///
/// 원래 소식 탭(F1 뉴스)의 카드였다. 그 탭은 2026-07 에 라이브 센터로 바뀌었고
/// F1 뉴스 수집도 2026-12 에 없앴다 — 지금은 제네시스 팔로우 화면의 팀 소식이 쓴다.
/// 정책은 그대로다: 원문 전문 없이 브리핑과 출처·원문 링크만 보여준다.
class NewsCard extends StatelessWidget {
  const NewsCard({super.key, required this.item, required this.now});

  final NewsItem item;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      onTap: () => _openOriginal(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 출처 · 발행 시간 (출처 명시 정책). 유사 기사가 묶인 경우
          // "Motorsport.com 외 1곳"처럼 함께 보도한 출처 수를 표시한다.
          Row(
            children: [
              Flexible(
                child: Text(
                  item.relatedSources.isEmpty
                      ? item.sourceName
                      : '${item.sourceName} 외 ${item.relatedSources.length}곳',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.caption.copyWith(
                    color: AppColors.nameMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                ' · ${newsRelativeTimeKo(item.publishedAt, now)}',
                style: AppType.caption.copyWith(color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // 본문(제목+브리핑) 왼쪽 + 썸네일 오른쪽. 썸네일은 출처가 RSS 로
          // 직접 제공한 이미지만 서버가 내려준다(크롤링 금지 정책).
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 제목은 한국어(titleKo)만 표시한다. 빈 값이면(AI 미생성/
                    // 구버전 응답) 영어 원문 제목으로 대체하지 않고 제목 영역을
                    // 생략 — 브리핑이 본문 역할을 한다.
                    // 타이포: 뉴스 피드 톤 — 제목은 촘촘하게(height 1.18),
                    // 요약은 태그 제거로 확보된 공간을 써서 더 크고 읽기 좋게.
                    if (item.titleKo.isNotEmpty) ...[
                      Text(
                        item.titleKo,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.headline.copyWith(
                          color: AppColors.white,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 7),
                    ],
                    Text(
                      item.aiBriefKo,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        color: AppColors.nameMuted,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              if (item.thumbnailUrl != null) ...[
                const SizedBox(width: 12),
                _NewsThumbnail(url: item.thumbnailUrl!),
              ],
            ],
          ),
          // 태그 칩은 표시하지 않는다(정보 가치 대비 공간 소모 — tags 데이터는
          // 향후 필터/검색용으로 모델에 유지). 하단은 원문 보기만 우측 정렬.
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '원문 보기',
                  style: AppType.caption.copyWith(
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(width: 4),
                Icon(Icons.open_in_new, size: 13, color: AppColors.textMuted),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openOriginal(BuildContext context) async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(item.originalLink),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }

    if (opened || !context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('원문 링크를 열지 못했습니다.')));
  }
}

/// 카드 우측 썸네일. 로드 실패(핫링크 차단 등) 시 깨진 아이콘 대신
/// 톤에 맞는 placeholder 박스를 유지해 레이아웃이 흔들리지 않게 한다.
class _NewsThumbnail extends StatelessWidget {
  const _NewsThumbnail({required this.url});

  final String url;

  static const double _size = 72;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: AppRadius.mediumBorder,
      child: Image.network(
        url,
        width: _size,
        height: _size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          width: _size,
          height: _size,
          color: AppColors.tileSurface,
          child: Icon(
            Icons.image_not_supported_outlined,
            size: 18,
            color: AppColors.muted,
          ),
        ),
      ),
    );
  }
}

/// 발행 시각의 상대 표시(예: '2시간 전'). 일주일 이상 지난 소식은 날짜로 표기.
String newsRelativeTimeKo(DateTime publishedAt, DateTime now) {
  final diff = now.difference(publishedAt);
  if (diff.inMinutes < 1) return '방금 전';
  if (diff.inMinutes < 60) return '${diff.inMinutes}분 전';
  if (diff.inHours < 24) return '${diff.inHours}시간 전';
  if (diff.inDays < 7) return '${diff.inDays}일 전';
  return '${publishedAt.month}.${publishedAt.day}';
}
