import 'package:flutter/material.dart';

import '../models/race.dart';
import '../models/season_recap.dart';
import '../services/race_results_repository.dart';
import '../theme/app_colors.dart';

/// 리캡 시작 전 설문(2026-12) — "나의 시즌"을 만들 재료를 세 번에 나눠 묻는다.
///
/// 1) 챙겨본 레이스(기본 전부 선택 — 안 본 것만 해제) + 퀄리파잉/연습 주행 포함 여부
/// 2) 가장 좋았던 레이스 하나(선택)
/// 3) 현장에서 직접 본 그랑프리(선택)
///
/// 앱은 실제 시청 여부를 모른다. 그래서 스스로 고르게 하고, 숫자는 그 선택과 실제
/// 경기 시간에서만 계산한다(다른 사용자와의 비교·순위는 만들지 않는다).
/// 리캡 화면과 같은 검정 표면이라 테마와 무관하게 `pureWhite` 계열만 쓴다.
class RecapSetupView extends StatefulWidget {
  const RecapSetupView({
    super.key,
    required this.results,
    required this.accent,
    required this.onDone,
    this.initial,
    this.onCancel,
  });

  /// 이미 한 설문을 고치러 들어온 경우. 있으면 '건너뛰기' 자리에 '취소'가 뜬다 —
  /// 건너뛰기는 저장된 선택을 지우는 동작이라, 고치다 말고 누르면 다 날아간다.
  final VoidCallback? onCancel;

  final SeasonRaceResults results;
  final Color accent;

  /// 다시 고칠 때 이전 선택을 채워 둔다.
  final WatchSelection? initial;

  /// 완료하면 선택을, 건너뛰면 null 을 넘긴다.
  final ValueChanged<WatchSelection?> onDone;

  @override
  State<RecapSetupView> createState() => _RecapSetupViewState();
}

class _RecapSetupViewState extends State<RecapSetupView> {
  late final List<Race> _races = completedRaces(widget.results);
  late Set<String> _watched;
  late bool _qualifying;
  late bool _practice;
  String? _favorite;
  late Set<String> _attended;
  int _step = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _watched =
        initial?.watchedRaceIds.toSet() ?? _races.map((r) => r.id).toSet();
    _qualifying = initial?.includeQualifying ?? false;
    _practice = initial?.includePractice ?? false;
    _favorite = initial?.favoriteRaceId;
    _attended = initial?.attendedRaceIds.toSet() ?? {};
  }

  int get _minutes {
    var total = 0;
    for (final race in _races) {
      if (!_watched.contains(race.id)) continue;
      total += watchMinutesFor(
        race,
        widget.results,
        includeQualifying: _qualifying,
        includePractice: _practice,
      );
    }
    return total;
  }

  void _finish() {
    widget.onDone(
      WatchSelection(
        watchedRaceIds: _watched,
        includeQualifying: _qualifying,
        includePractice: _practice,
        // 안 본 레이스를 올해의 레이스로 남기지 않는다.
        favoriteRaceId: _watched.contains(_favorite) ? _favorite : null,
        attendedRaceIds: _attended,
      ),
    );
  }

  void _next() {
    if (_step == 0 && _watched.isEmpty) {
      // 한 경기도 안 봤다면 나머지 질문은 의미가 없다.
      _finish();
      return;
    }
    if (_step >= 2) {
      _finish();
      return;
    }
    setState(() => _step++);
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black,
        gradient: RadialGradient(
          center: const Alignment(-0.9, -1.1),
          radius: 1.4,
          colors: [widget.accent.withValues(alpha: 0.45), Colors.black],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (_step > 0)
                    IconButton(
                      tooltip: '이전',
                      onPressed: () => setState(() => _step--),
                      icon: const Icon(Icons.arrow_back_rounded),
                      color: AppColors.pureWhite,
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed:
                        widget.onCancel ?? () => widget.onDone(null),
                    child: Text(
                      widget.onCancel != null ? '취소' : '건너뛰기',
                      style: TextStyle(
                        color: AppColors.pureWhite.withValues(alpha: 0.7),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                '${_step + 1} / 3',
                style: TextStyle(
                  color: AppColors.pureWhite.withValues(alpha: 0.6),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                switch (_step) {
                  0 => '올해 어떤 레이스를\n챙겨봤나요?',
                  1 => '가장 좋았던 레이스는\n무엇이었나요?',
                  _ => '현장에서 직접 본\n그랑프리가 있나요?',
                },
                style: const TextStyle(
                  color: AppColors.pureWhite,
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                switch (_step) {
                  0 => '안 본 레이스만 눌러서 빼 주세요. 실제 경기 시간으로 계산해요.',
                  1 => '하나만 골라 주세요. 리캡 마지막 장에 들어가요.',
                  _ => '직관한 곳을 모두 골라 주세요. 없으면 그냥 완료를 눌러요.',
                },
                style: TextStyle(
                  color: AppColors.pureWhite.withValues(alpha: 0.7),
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              Expanded(child: _buildList()),
              if (_step == 0) ..._buildWatchFooter(),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.pureWhite,
                    foregroundColor: Colors.black,
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed: _next,
                  child: Text(_step >= 2 ? '완료하고 리캡 보기' : '다음'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildList() {
    final races = switch (_step) {
      0 => _races,
      1 => [
        for (final r in _races)
          if (_watched.contains(r.id)) r,
      ],
      _ => _races,
    };
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: races.length,
      itemBuilder: (context, index) {
        final race = races[index];
        final selected = switch (_step) {
          0 => _watched.contains(race.id),
          1 => _favorite == race.id,
          _ => _attended.contains(race.id),
        };
        return _RaceTile(
          race: race,
          selected: selected,
          // 새벽 레이스는 목록에서부터 티가 나게 — 리캡의 '새벽을 지킨 횟수' 예고.
          trailing: _step == 0 && isDawnRace(race) ? '새벽' : null,
          onTap: () => setState(() {
            switch (_step) {
              case 0:
                selected ? _watched.remove(race.id) : _watched.add(race.id);
              case 1:
                _favorite = selected ? null : race.id;
              default:
                selected ? _attended.remove(race.id) : _attended.add(race.id);
            }
          }),
        );
      },
    );
  }

  List<Widget> _buildWatchFooter() {
    final minutes = _minutes;
    return [
      const SizedBox(height: 8),
      _Toggle(
        label: '퀄리파잉·스프린트도 챙겨봤어요',
        value: _qualifying,
        onChanged: (v) => setState(() => _qualifying = v),
      ),
      _Toggle(
        label: '연습 주행까지 봤어요',
        value: _practice,
        onChanged: (v) => setState(() => _practice = v),
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          Expanded(
            child: Text(
              '레이스 ${_watched.length}개 · 약 ${minutes ~/ 60}시간 ${minutes % 60}분',
              style: const TextStyle(
                color: AppColors.pureWhite,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            onPressed: () => setState(() {
              _watched.length == _races.length
                  ? _watched.clear()
                  : _watched = _races.map((r) => r.id).toSet();
            }),
            child: Text(
              _watched.length == _races.length ? '전체 해제' : '전체 선택',
              style: TextStyle(
                color: AppColors.pureWhite.withValues(alpha: 0.8),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    ];
  }
}

class _RaceTile extends StatelessWidget {
  const _RaceTile({
    required this.race,
    required this.selected,
    required this.onTap,
    this.trailing,
  });

  final Race race;
  final bool selected;
  final VoidCallback onTap;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: AppColors.pureWhite.withValues(alpha: selected ? 0.16 : 0.05),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Text(
                    race.roundLabel,
                    style: TextStyle(
                      color: AppColors.pureWhite.withValues(alpha: 0.55),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    race.nameKo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.pureWhite.withValues(
                        alpha: selected ? 1 : 0.6,
                      ),
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (trailing != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Text(
                      trailing!,
                      style: TextStyle(
                        color: AppColors.pureWhite.withValues(alpha: 0.55),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 22,
                  color: AppColors.pureWhite.withValues(
                    alpha: selected ? 1 : 0.35,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: AppColors.pureWhite.withValues(alpha: 0.85),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: Colors.black,
              activeTrackColor: AppColors.pureWhite,
              inactiveThumbColor: AppColors.pureWhite.withValues(alpha: 0.7),
              inactiveTrackColor: AppColors.pureWhite.withValues(alpha: 0.15),
            ),
          ],
        ),
      ),
    );
  }
}
