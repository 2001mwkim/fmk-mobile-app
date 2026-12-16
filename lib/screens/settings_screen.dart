import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kDebugMode;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/display_time.dart';
import '../app_version.dart';
import '../data/races.dart' as race_data;
import '../data/season.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_card.dart';
import '../widgets/app_chip.dart';
import '../widgets/app_ui.dart';
import '../widgets/home_season_recap_card.dart';
import '../widgets/my_picks_card.dart';
import '../services/live_activity_service.dart';
import '../services/live_session_controller.dart';
import '../services/notification_settings_controller.dart';
import '../services/app_theme_controller.dart';
import '../services/notification_service.dart';
import '../services/position_debug_service.dart' show kPositionDebugUrl;
import '../services/widget_theme_controller.dart';
import 'position_debug_screen.dart';

const String _instagramUrl = 'https://www.instagram.com/formula_magazine.kr';
const String _contactEmail = 'contact@formulamagazine.kr';
const String _f1dbUrl = 'https://github.com/f1db/f1db';
const String _privacyPolicyUrl = 'https://www.formulamagazine.kr/privacy';

/// 비공식 앱·상표 고지(앱 정보 카드 하단). 테스트가 존재를 확인한다.
const String kUnofficialAppNotice =
    '비아 포뮬러는 포뮬러 매거진 코리아가 운영하는 비공식 팬 앱으로, '
    'Formula 1 그룹 및 FIA 와 제휴·후원 관계가 없습니다. '
    'F1, FORMULA ONE, FORMULA 1, FIA FORMULA ONE WORLD CHAMPIONSHIP, '
    'GRAND PRIX 및 관련 표장은 Formula One Licensing B.V. 의 상표입니다.';

// 웹 설정 페이지 전용 색.
final Color _muted = AppColors.muted; // #7880a0
final Color _sectionMuted = AppColors.textMuted; // 섹션 제목/배지 텍스트
final Color _nameMuted = AppColors.nameMuted; // #aab0cc
final Color _tileSurface = AppColors.tileSurface; // #0e1018
final Color _fmkDivider = AppColors.divider; // white/7
final Color _faintBorder = AppColors.faintBorder; // white/6

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: AppLayout.pagePadding(context),
          children: [
            const _BackButtonRow(),
            const SizedBox(height: 14),
            const _Header(),
            const SizedBox(height: 20),
            // MY PICKS — 홈 위젯(MY DRIVER/MY TEAM)의 선택 진입점. 위젯 딥링크
            // fmkwidget://mypicks 가 이 화면을 연다(app.dart). 세션 알림은 홈
            // 헤더의 알림 버튼 → NotificationSettingsScreen 으로 이동했다.
            const _Section(title: 'MY PICKS', child: MyPicksCard()),
            // 홈의 리캡 카드는 다음 시즌 개막과 함께 내려가므로 여기에 상시
            // 진입점을 둔다(isSeasonRecapAvailable 주석 참고).
            if (isSeasonRecapAvailable(DateTime.now())) ...const [
              SizedBox(height: 20),
              _Section(title: '시즌 리캡', child: _SeasonRecapEntryCard()),
            ],
            const SizedBox(height: 20),
            const _Section(title: '테마', child: _AppThemeCard()),
            const SizedBox(height: 20),
            const _Section(title: '위젯', child: _WidgetThemeCard()),
            if (LiveActivityBridge.isAndroid) ...const [
              SizedBox(height: 20),
              _Section(title: 'Now Bar', child: _NowBarCard()),
            ],
            const SizedBox(height: 20),
            const _Section(title: '포뮬러 매거진 코리아', child: _FmkCard()),
            const SizedBox(height: 20),
            const _Section(title: '앱 정보', child: _AppInfoCard()),
            // 개발 빌드에서만 노출되는 Now Bar(라이브 액티비티) 데모 검증 도구.
            if (kDebugMode) ...const [
              SizedBox(height: 20),
              _Section(title: '개발자 (디버그)', child: _DebugLiveActivityCard()),
              SizedBox(height: 20),
              _Section(title: '라이브 연결 (디버그)', child: _DebugLivePollCard()),
              SizedBox(height: 20),
              // Position.z feasibility POC(2026-09) — 프로덕션 기능 아님.
              _Section(title: 'Position 실험 (디버그)', child: _DebugPositionCard()),
            ],
          ],
        ),
      ),
    );
  }
}

/// 세션별 알림을 한곳에서 관리하는 전용 화면.
class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: const [
            _BackButtonRow(),
            SizedBox(height: 14),
            _Header(title: '알림 설정'),
            SizedBox(height: 20),
            _Section(title: '세션 알림', child: _NotificationCard()),
          ],
        ),
      ),
    );
  }
}

class _BackButtonRow extends StatelessWidget {
  const _BackButtonRow();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => Navigator.of(context).maybePop(),
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.border),
            ),
            child: Icon(Icons.chevron_left, size: 24, color: AppColors.white),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({this.title = '설정'});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'VIA FORMULA',
            style: TextStyle(
              fontSize: 11,
              color: _muted,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.6,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(
              fontSize: 26,
              color: AppColors.white,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 12,
              color: _sectionMuted,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// 앱 내부 색 테마 선택 카드. 위젯 테마와 별개다(홈 위젯은 네이티브 팔레트).
/// 전환 시 MaterialApp 이 키 교체로 리마운트되므로(app.dart) 스낵바 대신
/// 화면 전체가 즉시 새 팔레트로 바뀌는 것 자체가 피드백이다.
class _AppThemeCard extends StatefulWidget {
  const _AppThemeCard();

  @override
  State<_AppThemeCard> createState() => _AppThemeCardState();
}

class _AppThemeCardState extends State<_AppThemeCard> {
  AppThemeMode _mode = appThemeController.mode;
  bool _saving = false;

  Future<void> _save(AppThemeMode mode) async {
    if (_saving || mode == _mode) return;
    setState(() {
      _mode = mode;
      _saving = true;
    });
    // 리마운트로 내비게이션 스택이 사라지므로, 설정 화면 복원을 예약한다.
    appThemeController.markReopenSettings();
    try {
      await appThemeController.save(mode);
    } catch (_) {
      // prefs 저장 실패해도 팔레트는 이미 적용됨 — 다음 실행에만 못 미침.
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardHeaderRow(title: '앱 테마', badge: '색상'),
          const SizedBox(height: 16),
          IgnorePointer(
            ignoring: _saving,
            child: Opacity(
              opacity: _saving ? 0.65 : 1,
              child: AppSegmentedControl<AppThemeMode>(
                values: AppThemeMode.values,
                selected: _mode,
                labelFor: (mode) => mode.label,
                onChanged: _save,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '다크는 기본 디자인, 라이트는 흰 배경에 레드 라인, 포매코는 포뮬러 매거진 코리아 스타일(검정 배경에 옐로 라인)이에요.',
            style: TextStyle(
              fontSize: 11.5,
              color: _muted,
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _WidgetThemeCard extends StatefulWidget {
  const _WidgetThemeCard();

  @override
  State<_WidgetThemeCard> createState() => _WidgetThemeCardState();
}

class _WidgetThemeCardState extends State<_WidgetThemeCard> {
  WidgetThemeMode _mode = WidgetThemeMode.dark;
  int _transparency = 0;
  bool _loading = true;
  bool _saving = false;

  // 배경 투명도는 Android 위젯만 지원한다 — iOS WidgetKit 은 홈 화면 위젯
  // 배경을 투명하게 만들 수 없어서 컨트롤 자체를 숨긴다.
  bool get _supportsTransparency =>
      defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mode = await widgetThemeController.load();
    final transparency = await widgetThemeController.loadTransparency();
    if (!mounted) return;
    setState(() {
      _mode = mode;
      _transparency = transparency;
      _loading = false;
    });
  }

  Future<void> _saveTransparency(int percent) async {
    if (_loading || _saving || percent == _transparency) return;
    final previous = _transparency;
    setState(() {
      _transparency = percent;
      _saving = true;
    });
    try {
      await widgetThemeController.saveTransparency(percent);
    } catch (_) {
      if (!mounted) return;
      setState(() => _transparency = previous);
      _showSnackBar(context, '위젯 투명도를 저장하지 못했습니다.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _save(WidgetThemeMode mode) async {
    if (_loading || _saving || mode == _mode) return;
    final previous = _mode;
    setState(() {
      _mode = mode;
      _saving = true;
    });
    try {
      await widgetThemeController.save(mode);
      if (!mounted) return;
      _showSnackBar(context, '위젯 테마를 ${mode.label} 모드로 변경했습니다.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _mode = previous);
      _showSnackBar(context, '위젯 테마를 저장하지 못했습니다.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardHeaderRow(title: '위젯 테마', badge: '화면 모드'),
          const SizedBox(height: 16),
          IgnorePointer(
            ignoring: _loading || _saving,
            child: Opacity(
              opacity: _loading || _saving ? 0.65 : 1,
              child: AppSegmentedControl<WidgetThemeMode>(
                values: WidgetThemeMode.values,
                selected: _mode,
                labelFor: (mode) => mode.label,
                onChanged: _save,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '홈 화면 위젯의 색상만 바뀌어요. 앱 내부 색상은 위의 앱 테마에서 바꿀 수 있어요.',
            style: TextStyle(
              fontSize: 11.5,
              color: _muted,
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (_supportsTransparency) ...[
            const SizedBox(height: 20),
            const _CardHeaderRow(title: '위젯 배경', badge: '홈 화면'),
            const SizedBox(height: 16),
            IgnorePointer(
              ignoring: _loading || _saving,
              child: Opacity(
                opacity: _loading || _saving ? 0.65 : 1,
                child: AppSegmentedControl<int>(
                  values: widgetTransparencySteps,
                  selected: _transparency,
                  labelFor: (percent) => percent == 0 ? '불투명' : '투명',
                  onChanged: _saveTransparency,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '투명으로 하면 배경 없이 글씨만 배경화면 위에 보여요. 밝은 배경화면엔 라이트, 어두운 배경화면엔 다크 테마가 잘 어울려요.',
              style: TextStyle(
                fontSize: 11.5,
                color: _muted,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NotificationCard extends StatefulWidget {
  const _NotificationCard();

  @override
  State<_NotificationCard> createState() => _NotificationCardState();
}

class _NotificationCardState extends State<_NotificationCard> {
  NotificationPreferences _preferences = const NotificationPreferences();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final preferences = await notificationSettingsController.load();
    if (!mounted) return;
    setState(() {
      _preferences = preferences;
      _loading = false;
    });
  }

  Future<void> _apply(
    NotificationPreferences next, {
    bool announce = true,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);

    NotificationSettingsUpdateResult result;
    try {
      result = await notificationSettingsController.apply(next);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showSnackBar(context, '알림 설정을 저장하지 못했습니다.');
      return;
    }

    if (!mounted) return;
    setState(() {
      _preferences = result.preferences;
      _saving = false;
    });

    if (result.permissionDenied) {
      _showSnackBar(context, '알림 권한이 꺼져 있어 알림을 켤 수 없습니다.');
    } else if (!announce) {
      return;
    } else if (result.preferences.hasAnyEnabled) {
      _showSnackBar(context, '알림 예약을 업데이트했습니다.');
    } else {
      _showSnackBar(context, '예약된 세션 알림을 취소했습니다.');
    }
  }

  void _toggle(SessionCategory category, bool enabled) =>
      _apply(_preferences.withCategory(category, enabled));

  @override
  Widget build(BuildContext context) {
    final lead = _preferences.leadMinutes;
    final enabled = !_loading && !_saving;
    return AppCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              child: _CardHeaderRow(
                title: '알림 설정',
                description: '세션 시작 $lead분 전에 로컬 알림을 보냅니다. 시각은 ${displayZoneNameKo()} 기준입니다.',
                badge: '로컬 알림',
              ),
            ),
            const _RowDivider(),
            _NotificationToggleRow(
              title: '프랙티스',
              description: 'FP1, FP2, FP3 시작 $lead분 전에 알림',
              value: _preferences.contains(SessionCategory.practice),
              enabled: enabled,
              onChanged: (value) => _toggle(SessionCategory.practice, value),
            ),
            const _RowDivider(),
            _NotificationToggleRow(
              title: '퀄리파잉',
              description: '퀄리파잉 시작 $lead분 전에 알림',
              value: _preferences.contains(SessionCategory.qualifying),
              enabled: enabled,
              onChanged: (value) => _toggle(SessionCategory.qualifying, value),
            ),
            const _RowDivider(),
            _NotificationToggleRow(
              title: '스프린트',
              description: '스프린트 퀄리파잉·스프린트 시작 $lead분 전에 알림',
              value: _preferences.contains(SessionCategory.sprint),
              enabled: enabled,
              onChanged: (value) => _toggle(SessionCategory.sprint, value),
            ),
            const _RowDivider(),
            _NotificationToggleRow(
              title: '레이스',
              description: '레이스 시작 $lead분 전에 알림',
              value: _preferences.contains(SessionCategory.race),
              enabled: enabled,
              onChanged: (value) => _toggle(SessionCategory.race, value),
            ),
            const _RowDivider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '알림 시점',
                    style: AppType.headline.copyWith(color: AppColors.white),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<int>(
                      segments: [
                        for (final minutes in notificationLeadMinuteOptions)
                          ButtonSegment<int>(
                            value: minutes,
                            label: Text(
                              minutes == 60 ? '1시간 전' : '$minutes분 전',
                            ),
                          ),
                      ],
                      selected: {lead},
                      showSelectedIcon: false,
                      onSelectionChanged: enabled
                          ? (selection) => _apply(
                              _preferences.copyWith(
                                leadMinutes: selection.first,
                              ),
                            )
                          : null,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const _RowDivider(),
            _NotificationToggleRow(
              title: '결과 알림',
              description: '켠 세션이 끝나면 결과가 나왔다고 알려요. 순위는 알림에 넣지 않아요.',
              value: _preferences.resultReminders,
              enabled: enabled,
              onChanged: (value) =>
                  _apply(_preferences.copyWith(resultReminders: value)),
            ),
            if (_preferences.hasAnyEnabled) ...[
              const _RowDivider(),
              _GrandPrixMuteList(
                preferences: _preferences,
                enabled: enabled,
                onChanged: (raceId, on) => _apply(
                  _preferences.withRaceMuted(raceId, !on),
                  announce: false,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 다가오는 그랑프리별 알림 켜기/끄기. 새벽 GP 하나만 끄고 싶을 때 쓴다.
class _GrandPrixMuteList extends StatelessWidget {
  const _GrandPrixMuteList({
    required this.preferences,
    required this.enabled,
    required this.onChanged,
  });

  final NotificationPreferences preferences;
  final bool enabled;
  final void Function(String raceId, bool on) onChanged;

  /// 목록 길이. 알림은 다음 3개 GP 까지만 예약되므로 그보다 조금 넉넉히.
  static const int _visibleCount = 6;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final upcoming = race_data.races
        .where((race) {
          if (race.isCancelled) return false;
          final end = race_data.getRaceWeekendEndDate(race);
          return end != null && end.isAfter(now);
        })
        .take(_visibleCount)
        .toList();
    if (upcoming.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
          child: Text(
            '그랑프리별 알림',
            style: AppType.headline.copyWith(color: AppColors.white),
          ),
        ),
        for (final race in upcoming)
          SwitchListTile.adaptive(
            key: ValueKey('gp-notification-${race.id}'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 18),
            title: Text(
              race.nameKo,
              style: AppType.body.copyWith(color: AppColors.white),
            ),
            subtitle: Text(
              '${race.startDate.substring(5).replaceAll('-', '.')} ~ '
              '${race.endDate.substring(5).replaceAll('-', '.')}',
              style: AppType.caption.copyWith(
                color: AppColors.textMuted,
                fontFeatures: AppType.tabular,
              ),
            ),
            value: !preferences.isRaceMuted(race.id),
            onChanged: enabled ? (on) => onChanged(race.id, on) : null,
          ),
        const SizedBox(height: 6),
      ],
    );
  }
}

class _NotificationToggleRow extends StatelessWidget {
  const _NotificationToggleRow({
    required this.title,
    required this.description,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final String title;
  final String description;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12,
                    color: _muted,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch.adaptive(
            value: value,
            activeThumbColor: AppColors.red,
            inactiveThumbColor: _nameMuted,
            inactiveTrackColor: _tileSurface,
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }
}

class _CardHeaderRow extends StatelessWidget {
  const _CardHeaderRow({
    required this.title,
    this.description = '',
    required this.badge,
  });

  final String title;
  final String description;
  final String badge;

  @override
  Widget build(BuildContext context) {
    // 배지는 제목 줄에만 두고 설명은 카드 전체 폭을 쓰게 한다.
    // (설명까지 배지 옆 좁은 컬럼에 넣으면 불필요한 줄바꿈이 생긴다.)
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  color: AppColors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 12),
            AppChip(label: badge, variant: AppChipVariant.neutral),
          ],
        ),
        if (description.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            description,
            style: TextStyle(
              fontSize: 12,
              color: _muted,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }
}

class _FmkCard extends StatelessWidget {
  const _FmkCard();

  static const BorderRadius _radius = BorderRadius.all(Radius.circular(16));

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: AppColors.card, borderRadius: _radius),
      foregroundDecoration: BoxDecoration(
        borderRadius: _radius,
        border: Border.fromBorderSide(
          BorderSide(color: AppColors.red.withValues(alpha: 0.2)), // red-500/20
        ),
      ),
      child: ClipRRect(
        borderRadius: _radius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'FORMULA MAGAZINE KOREA',
                    style: TextStyle(
                      fontSize: 10,
                      color: AppColors.redSoft,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    '한국 F1 팬을 위한 모터스포츠 미디어',
                    style: TextStyle(
                      fontSize: 18,
                      color: AppColors.white,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.3,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    '포매코는 F1 뉴스, 카드뉴스, 레이스 가이드를 한국 팬들에게 쉽고 빠르게 전합니다.',
                    style: TextStyle(
                      fontSize: 12,
                      color: _nameMuted,
                      height: 1.45,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0x1A000000), // black/10
                border: Border(top: BorderSide(color: _fmkDivider)),
              ),
              child: Column(
                children: [
                  // 채널을 용도별로 하나씩만 둔다: 제휴=이메일, 제보=인스타 DM.
                  // (별도 '인스타그램 보러가기' 행은 제보 행이 대신한다.)
                  _LinkRow(
                    title: '제휴 및 문의',
                    subtitle: _contactEmail,
                    onTap: () => _openExternalUri(
                      context,
                      Uri(scheme: 'mailto', path: _contactEmail),
                    ),
                  ),
                  const _RowDivider(),
                  _LinkRow(
                    title: '오류 제보 / 기능 제안',
                    subtitle: '문의는 인스타그램 DM으로 보내주세요',
                    onTap: () =>
                        _openExternalUri(context, Uri.parse(_instagramUrl)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeasonRecapEntryCard extends StatelessWidget {
  const _SeasonRecapEntryCard();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: _LinkRow(
        key: const ValueKey('settings-season-recap'),
        title: '$kRecapSeason 시즌 리캡',
        subtitle: '나의 $kRecapSeason 시즌 다시 보기',
        onTap: () => openSeasonRecap(context),
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    super.key,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 10,
                          color: _muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: _muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppInfoCard extends StatelessWidget {
  const _AppInfoCard();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            Container(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: _faintBorder)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '비아 포뮬러',
                          style: TextStyle(
                            fontSize: 15,
                            color: AppColors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        kAppVersionLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontFamily: 'Pretendard',
                          color: _muted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 6),
                  Text(
                    'F1 일정과 결과를 내 시간대로 확인하는 팬용 캘린더입니다.',
                    style: TextStyle(
                      fontSize: 12,
                      color: _muted,
                      height: 1.45,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            _DlRow(
              label: '데이터 출처',
              value: 'F1DB · CC BY 4.0',
              showTopBorder: false,
              onTap: () => _openExternalUri(context, Uri.parse(_f1dbUrl)),
            ),
            // 번들 자산 라이선스 표기(전문: assets/flags/LICENSE.md).
            const _DlRow(label: '국기 아이콘', value: 'flag-icons · MIT'),
            // 기기 시간대를 따른다(한국에선 KST) — display_time.dart.
            _DlRow(
              label: '시간 기준',
              value: isDisplayKst()
                  ? '한국시간 KST'
                  : '기기 시간대 ${displayZoneLabel()}',
            ),
            _DlRow(
              label: '개인정보 처리방침',
              value: '보기',
              onTap: () =>
                  _openExternalUri(context, Uri.parse(_privacyPolicyUrl)),
            ),
            // 비공식 앱·상표 고지 — 서드파티 F1 앱(Box Box 등)의 업계 관행이자
            // App Store 5.2.1(지식재산) 심사 대비. 스토어 설명에도 같은 문구를 둔다.
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: _faintBorder)),
              ),
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
              child: Text(
                kUnofficialAppNotice,
                style: TextStyle(
                  fontSize: 11,
                  color: _muted,
                  height: 1.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DlRow extends StatelessWidget {
  const _DlRow({
    required this.label,
    required this.value,
    this.onTap,
    this.showTopBorder = true,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool showTopBorder;

  @override
  Widget build(BuildContext context) {
    final row = Container(
      decoration: BoxDecoration(
        border: showTopBorder
            ? Border(top: BorderSide(color: _faintBorder))
            : null,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: _muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12,
                color: _nameMuted,
                fontWeight: FontWeight.w700,
                decoration: onTap == null ? null : TextDecoration.underline,
                decorationColor: AppColors.white.withValues(
                  alpha: 0.2,
                ), // white/20
              ),
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return row;

    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    return Container(height: 1, color: _fmkDivider);
  }
}

Future<void> _openExternalUri(BuildContext context, Uri uri) async {
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    opened = false;
  }

  if (opened || !context.mounted) return;

  _showSnackBar(context, '외부 링크를 열 수 없습니다.');
}

void _showSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
  );
}

/// 디버그 전용: Now Bar(라이브 액티비티) 렌더링을 실제 라이브 세션 없이 확인.
/// 프로덕션 빌드에서는 노출되지 않는다(kDebugMode 가드).
/// 라이브 폴링 진단(디버그 전용) — 0.1.6 NXDOMAIN 사고 때 어느 endpoint 를
/// 타는지 밖에서 알 수 없어 원인 파악이 늦었다. 현재 1순위 endpoint 와
/// 연속 실패 횟수를 보여줘 폴백/백오프 동작을 기기에서 바로 확인한다.
class _DebugLivePollCard extends StatelessWidget {
  const _DebugLivePollCard();

  static String _fmtTime(DateTime? value) {
    if (value == null) return '—';
    final local = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: liveSessionController,
      builder: (context, _) {
        final c = liveSessionController;
        // 호스트만 표시 — 행 폭에 전체 URL 은 안 들어간다.
        final host = Uri.tryParse(c.activeUrl)?.host ?? c.activeUrl;
        return AppCard(
          child: Column(
            children: [
              _DlRow(label: '현재 endpoint', value: host, showTopBorder: false),
              _DlRow(
                label: '연속 실패',
                value: c.consecutiveFailures == 0
                    ? '없음'
                    : '${c.consecutiveFailures}회 (백오프 중)',
              ),
              _DlRow(label: '마지막 시도', value: _fmtTime(c.lastFetchedAt)),
              _DlRow(label: '마지막 성공', value: _fmtTime(c.lastSuccessAt)),
            ],
          ),
        );
      },
    );
  }
}

/// Position.z 실험 화면 진입점(디버그 전용, 2026-09 POC).
/// 프로덕션 라이브 센터에는 추가하지 않는다 — 실험이 끝나면 통째로 제거한다.
class _DebugPositionCard extends StatelessWidget {
  const _DebugPositionCard();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        children: [
          InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const PositionDebugScreen(),
              ),
            ),
            child: const _DlRow(
              label: 'Position 트랙맵 열기',
              value: '열기',
              showTopBorder: false,
            ),
          ),
          const _DlRow(label: 'endpoint', value: kPositionDebugUrl),
        ],
      ),
    );
  }
}

class _DebugLiveActivityCard extends StatefulWidget {
  const _DebugLiveActivityCard();

  @override
  State<_DebugLiveActivityCard> createState() => _DebugLiveActivityCardState();
}

class _DebugLiveActivityCardState extends State<_DebugLiveActivityCard> {
  // Now Bar 표현 선택. 기본 '자동'이 출시 값이고 나머지는 기기별 모양 확인용이다.
  // 실제 세션 없이 카드를 띄우려면 tools/nowbar_sim_server.mjs(가짜 live.json 서버)를 쓴다.
  static const _designLabels = {
    'auto': '자동 (17+ Metric · 16 진행 바)',
    'metric': 'Metric (안드로이드 17)',
    'progress': '진행 바',
  };
  String _design = 'auto';

  @override
  void initState() {
    super.initState();
    LiveActivityBridge.debugDesign().then((design) {
      if (mounted) setState(() => _design = design);
    });
  }

  Future<void> _cycleDesign() async {
    const designs = LiveActivityBridge.designs;
    final next = designs[(designs.indexOf(_design) + 1) % designs.length];
    await LiveActivityBridge.debugSetDesign(next);
    if (!mounted) return;
    setState(() => _design = next);
    _showSnackBar(context, '표현: ${_designLabels[next]} — 카드를 새로 띄울 때 적용됩니다');
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        children: [
          _DlRow(
            label: 'Now Bar 표현',
            value: _designLabels[_design] ?? _design,
            showTopBorder: false,
            onTap: _cycleDesign,
          ),
          _DlRow(
            label: 'Now Bar 카드 내리기',
            value: '내리기',
            onTap: () async {
              await LiveActivityBridge.debugStop();
              if (context.mounted) _showSnackBar(context, '카드를 내렸습니다');
            },
          ),
        ],
      ),
    );
  }
}

class _NowBarCard extends StatefulWidget {
  const _NowBarCard();

  @override
  State<_NowBarCard> createState() => _NowBarCardState();
}

class _NowBarCardState extends State<_NowBarCard> with WidgetsBindingObserver {
  Map<String, dynamic>? _status;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    try {
      final status = await LiveActivityBridge.status();
      if (mounted) {
        setState(() {
          _status = status;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Now Bar 상태를 확인하지 못했습니다');
    }
  }

  Future<void> _toggle(bool enabled) async {
    setState(() => _busy = true);
    try {
      await LiveActivityBridge.setEnabled(enabled);
      await _refresh();
    } catch (_) {
      if (mounted) _showSnackBar(context, '설정을 저장하지 못했습니다');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final supported = _status?['supported'] == true;
    final enabled = _status?['enabled'] == true;
    final blocked = _status?['blocked'] == true;
    final allowed = _status?['allowed'] == true;
    final description =
        _error ??
        (_status == null
            ? '기기 지원 상태 확인 중…'
            : !supported
            ? 'Android 16 이상 갤럭시에서 사용할 수 있습니다.'
            : blocked
            ? '이 기기에서 Now Bar 표시가 확인되지 않았습니다. 시스템 설정 확인 후 다시 켜주세요.'
            : !allowed
            ? '시스템 설정에서 앱 알림과 실시간 알림을 허용해주세요.'
            : enabled
            ? '세션 진행 중 랩·남은 시간, 선두, 깃발 상황과 내 드라이버 순위를 표시합니다. 세션 시작 후 앱을 한 번 열어주세요.'
            : '잠금화면에서 세션 진행 상황과 선두, 내 드라이버 순위를 확인하세요.');
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Now Bar 경기 정보'),
            subtitle: Text(description),
            value: enabled,
            onChanged: _busy || _status == null || (!supported && !enabled)
                ? null
                : _toggle,
          ),
          if (supported && (!allowed || blocked))
            TextButton(
              onPressed: () async {
                try {
                  await LiveActivityBridge.openSettings();
                } catch (_) {
                  if (context.mounted) {
                    _showSnackBar(context, '휴대전화 설정에서 앱의 알림 설정을 열어주세요');
                  }
                }
              },
              child: const Text('시스템 알림 설정 열기'),
            ),
          if (_error != null || supported)
            TextButton(onPressed: _refresh, child: const Text('상태 다시 확인')),
        ],
      ),
    );
  }
}
