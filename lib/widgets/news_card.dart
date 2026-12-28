import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/news_item.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import 'app_card.dart';

/// 한국어 브리핑 소식 카드 — 제목, 두 줄 브리핑, 출처·발행 시각(누르면 원문).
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
    // 2026-12 줄임: 카드가 화면을 너무 차지한다는 피드백 — 제목을 주인공으로 두고
    // 브리핑은 한 단계 작은 글자로 두 줄만, 출처·시각과 원문 표시는 맨 아래 한 줄로
    // 합쳤다(예전엔 위 출처 줄 + 아래 '원문 보기' 줄이 따로 있었다).
    final hasTitle = item.titleKo.isNotEmpty;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 12),
      onTap: () => _openOriginal(context),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 제목은 한국어(titleKo)만 표시한다. 빈 값이면(AI 미생성/
                // 구버전 응답) 영어 원문 제목으로 대체하지 않고 제목 영역을
                // 생략 — 그때는 브리핑이 본문 역할이라 세 줄까지 보여준다.
                if (hasTitle) ...[
                  Text(
                    item.titleKo,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.headline.copyWith(
                      color: AppColors.white,
                      height: 1.28,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  item.aiBriefKo,
                  maxLines: hasTitle ? 2 : 3,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.subhead.copyWith(
                    color: hasTitle ? AppColors.nameMuted : AppColors.white,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                const SizedBox(height: 8),
                // 출처 · 발행 시간 (출처 명시 정책). 유사 기사가 묶인 경우
                // "Motorsport.com 외 1곳"처럼 함께 보도한 출처 수를 표시한다.
                // 끝의 아이콘은 카드를 누르면 원문이 바깥 브라우저로 열린다는 표시.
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
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                    Text(
                      ' · ${newsRelativeTimeKo(item.publishedAt, now)}',
                      style: AppType.caption.copyWith(color: AppColors.muted),
                    ),
                    const SizedBox(width: 5),
                    Icon(
                      Icons.open_in_new,
                      size: 12,
                      color: AppColors.muted,
                      semanticLabel: '원문 보기',
                    ),
                  ],
                ),
              ],
            ),
          ),
          // 썸네일은 출처가 RSS 로 직접 제공한 이미지만 서버가 내려준다
          // (크롤링 금지 정책).
          if (item.thumbnailUrl != null) ...[
            const SizedBox(width: 12),
            _NewsThumbnail(url: item.thumbnailUrl!),
          ],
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

  static const double _size = 64;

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
