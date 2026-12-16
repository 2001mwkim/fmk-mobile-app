import SwiftUI
import WidgetKit

// Schedule timeline projected from the locally saved season calendar.
struct FmkHomeEntry: TimelineEntry {
  let date: Date
  let payload: FmkPayload
  let live: FmkLiveState?
}

struct FmkHomeProvider: TimelineProvider {
  func placeholder(in context: Context) -> FmkHomeEntry {
    let now = Date()
    return FmkHomeEntry(date: now, payload: FmkPayload.load().schedule(at: now), live: nil)
  }

  func getSnapshot(in context: Context, completion: @escaping (FmkHomeEntry) -> Void) {
    let now = Date()
    completion(FmkHomeEntry(date: now, payload: FmkPayload.load().schedule(at: now), live: nil))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<FmkHomeEntry>) -> Void) {
    let payload = FmkPayload.load()
    let now = Date()
    let entries = payload.scheduleEntryDates(from: now).map { date in
      FmkHomeEntry(date: date, payload: payload.schedule(at: date), live: nil)
    }
    // Extend the horizon daily; pre-rendered entries cover delayed reloads.
    completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(24 * 3600))))
  }

  static func inLiveWindow(payload: FmkPayload, now: Date) -> Bool {
    payload.sessions.contains { row in
      guard let start = row.start, let end = row.end else { return false }
      return now >= start.addingTimeInterval(-5 * 60)
        && now <= end.addingTimeInterval(40 * 60)
    }
  }
}

struct FmkHomeWidget: Widget {
  // 잠금화면(accessory) 패밀리는 iOS 16+ — 익스텐션 최소 버전(15)보다
  // 높아서 가용성 분기로 추가한다.
  private var families: [WidgetFamily] {
    if #available(iOSApplicationExtension 16.0, *) {
      return [
        .systemSmall, .systemMedium,
        .accessoryInline, .accessoryCircular, .accessoryRectangular,
      ]
    }
    return [.systemSmall, .systemMedium]
  }

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "FmkHomeWidget", provider: FmkHomeProvider()) { entry in
      FmkHomeWidgetView(entry: entry)
    }
    .configurationDisplayName("일정")
    .description("다음 그랑프리 세션 일정을 보여줍니다.")
    .supportedFamilies(families)
    .contentMarginsDisabled()
  }
}

struct FmkHomeWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: FmkHomeEntry

  private var deeplink: URL? {
    URL(string: entry.live != nil ? "fmkwidget://live?homeWidget" : "fmkwidget://home?homeWidget")
  }

  /// 잠금화면(accessory) 패밀리 여부 — iOS 16 미만에선 항상 false.
  private var isAccessory: Bool {
    if #available(iOSApplicationExtension 16.0, *) {
      return family == .accessoryInline || family == .accessoryCircular
        || family == .accessoryRectangular
    }
    return false
  }

  var body: some View {
    Group {
      if isAccessory {
        // 잠금화면: 시스템이 모노크롬/비브런트로 그린다 — 배경 없음.
        if #available(iOSApplicationExtension 16.0, *) {
          FmkLockWidgetView(entry: entry, family: family)
            .fmkAccessoryBackground()
        }
      } else if entry.payload.isEmpty {
        FmkEmptyView().fmkWidgetBackground()
      } else if let live = entry.live {
        (family == .systemSmall
          ? AnyView(FmkLiveCompactView(live: live))
          : AnyView(FmkLiveView(live: live)))
          .fmkWidgetBackground()
      } else {
        (family == .systemSmall
          ? AnyView(FmkScheduleCompactView(entry: entry))
          : AnyView(FmkScheduleView(entry: entry)))
          .fmkWidgetBackground()
      }
    }
    .widgetURL(deeplink)
  }
}

// ── 잠금화면(accessory) 뷰 — 작은 공간·모노크롬 제약에 맞춘 축약판 ──

@available(iOSApplicationExtension 16.0, *)
struct FmkLockWidgetView: View {
  let entry: FmkHomeEntry
  let family: WidgetFamily

  /// 다음 세션(하이라이트) 행 — 콤팩트 뷰와 같은 선택 규칙.
  private var nextRow: FmkSessionRow? {
    entry.payload.nextScheduleRow(at: entry.date)
  }

  /// 다음 세션까지 남은 일수(당일 0). 정보 없으면 nil.
  private var daysLeft: Int? {
    guard let start = nextRow?.start else { return nil }
    let calendar = FmkPayload.scheduleTimeCalendar
    let days = calendar.dateComponents(
      [.day], from: calendar.startOfDay(for: entry.date),
      to: calendar.startOfDay(for: start)
    ).day
    return days.map { max($0, 0) }
  }

  var body: some View {
    switch family {
    case .accessoryInline:
      // 시계 위 한 줄. 이모지+텍스트만 허용되는 가장 작은 표면.
      if let live = entry.live {
        Text(live.isLive
          ? "🔴 LIVE P1 \(live.rows.first?.name ?? "—")"
          : "🏁 \(live.badgeText) P1 \(live.rows.first?.name ?? "—")")
      } else if let row = nextRow {
        Text("🏁 \(row.name) \(row.date) \(row.time)")
      } else {
        Text(entry.payload.isEmpty ? "🏁 비아 포뮬러" : "🏁 다음 일정 없음")
      }
    case .accessoryCircular:
      VStack(spacing: 0) {
        if let live = entry.live {
          Text("LAP").font(.system(size: 10, weight: .heavy))
          Text("\(live.lapCurrent)")
            .font(.system(size: 16, weight: .heavy)).fmkMonoDigits()
        } else {
          // 당일은 "오늘" 대신 "D-DAY" — D-3 → D-1 → D-DAY 로 표기가 이어지게.
          // 원형 안에서 5글자가 잘리지 않도록 축소 허용.
          Text(daysLeft.map { $0 == 0 ? "D-DAY" : "D-\($0)" } ?? "—")
            .font(.system(size: 15, weight: .heavy)).fmkMonoDigits()
            .lineLimit(1).minimumScaleFactor(0.7)
          // 원형 슬롯엔 한글 풀네임이 들어가지 않는다 — 약어로.
          Text(nextRow.map { fmkCompactSessionName($0) } ?? "")
            .font(.system(size: 9, weight: .semibold))
            .lineLimit(1).minimumScaleFactor(0.7)
        }
      }
    default: // .accessoryRectangular
      VStack(alignment: .leading, spacing: 1) {
        if let live = entry.live {
          Text(live.isLive ? "● LIVE \(live.gpName)" : "\(live.badgeText) \(live.gpName)")
            .font(.system(size: 12, weight: .heavy)).lineLimit(1)
          Text("P1 \(live.rows.first?.name ?? "—")")
            .font(.system(size: 13, weight: .bold)).lineLimit(1)
          if live.lapTotal > 0 {
            Text("LAP \(live.lapCurrent) / \(live.lapTotal)")
              .font(.system(size: 11, weight: .semibold)).fmkMonoDigits()
          }
        } else {
          Text(entry.payload.scheduleGpName.isEmpty
            ? entry.payload.gpName : entry.payload.scheduleGpName)
            .font(.system(size: 12, weight: .heavy)).lineLimit(1)
          Text(nextRow.map { "\($0.name) · \($0.date)" } ?? "다음 세션 없음")
            .font(.system(size: 12, weight: .semibold)).lineLimit(1)
          Text(nextRow?.time ?? "")
            .font(.system(size: 15, weight: .heavy)).fmkMonoDigits()
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

/// 앱 실행 전(데이터 미저장) 안내 — 런처가 빈 화면을 그리지 않게 한다.
struct FmkEmptyView: View {
  var body: some View {
    VStack(spacing: 6) {
      Text("비아 포뮬러")
        .font(.system(size: 13, weight: .heavy))
        .foregroundColor(FmkTheme.white)
      Text("앱을 한 번 실행하면\n일정이 표시됩니다")
        .font(.system(size: 11, weight: .semibold))
        .foregroundColor(FmkTheme.dim)
        .multilineTextAlignment(.center)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

// ── 일정 화면(Android widget_fmk_default 대응) ──

struct FmkScheduleView: View {
  let entry: FmkHomeEntry

  var body: some View {
    let payload = entry.payload
    // 진행 중인 세션도 강조 대상이다 — 다음 세션만 강조하면 레이스가 달리는
    // 2시간 동안 5행 전부 '지난 일정' 색으로 흐려져 위젯이 꺼진 것처럼 보인다.
    let focus = payload.nextScheduleIndex(at: entry.date)
    // 행들이 위젯 높이를 균등하게 채운다(.frame(maxHeight: .infinity)) —
    // 고정 spacing 만 쓰면 systemMedium 하단이 빈 공간으로 남는다.
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 6) {
        Text(payload.scheduleGpFlag.isEmpty ? payload.gpFlag : payload.scheduleGpFlag)
          .font(.system(size: 14))
        Text(payload.scheduleGpName.isEmpty ? payload.gpName : payload.scheduleGpName)
          .font(.system(size: 15, weight: .heavy))
          .foregroundColor(FmkTheme.white)
          .lineLimit(1)
        Spacer(minLength: 0)
      }
      .padding(.bottom, 4)

      if payload.sessions.isEmpty {
        Text("다음 일정이 없습니다")
          .font(.system(size: 13, weight: .medium))
          .foregroundColor(FmkTheme.dim)
          .frame(maxHeight: .infinity)
      }

      ForEach(Array(payload.sessions.enumerated()), id: \.offset) { index, row in
        let isNext = focus == index
        let isPast = focus.map { index < $0 } ?? (row.start != nil)
        HStack(spacing: 7) {
          Circle()
            .fill(FmkTheme.red)
            .frame(width: 5, height: 5)
            .opacity(isNext ? 1 : 0)
          Text(row.name)
            .font(.system(size: 13, weight: isNext ? .heavy : .semibold))
            .foregroundColor(isNext ? FmkTheme.white : (isPast ? FmkTheme.ghost : FmkTheme.text))
            .lineLimit(1)
          Spacer(minLength: 4)
          Text(row.date)
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(isPast ? FmkTheme.ghost : FmkTheme.dim)
          Text(row.time)
            .font(.system(size: 14, weight: .heavy))
            .foregroundColor(isNext ? FmkTheme.red : (isPast ? FmkTheme.ghost : FmkTheme.white))
            .fmkMonoDigits()
        }
        .frame(maxHeight: .infinity)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
  }
}

struct FmkScheduleCompactView: View {
  let entry: FmkHomeEntry

  var body: some View {
    let payload = entry.payload
    let row = payload.nextScheduleRow(at: entry.date)

    VStack(alignment: .leading, spacing: 3) {
      Text("VIA FORMULA")
        .font(.system(size: 9, weight: .heavy))
        .foregroundColor(FmkTheme.red)
        .kerning(0.8)
      HStack(spacing: 4) {
        Text(payload.scheduleGpFlag.isEmpty ? payload.gpFlag : payload.scheduleGpFlag)
          .font(.system(size: 12))
        Text(payload.scheduleGpName.isEmpty ? payload.gpName : payload.scheduleGpName)
          .font(.system(size: 12, weight: .bold))
          .foregroundColor(FmkTheme.text)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      Spacer(minLength: 0)
      // systemSmall 은 '프리 프랙티스 1' 이 잘려서 약어(FP1)로 보여준다.
      Text(fmkCompactSessionName(row))
        .font(.system(size: 13, weight: .semibold))
        .foregroundColor(FmkTheme.dim)
        .lineLimit(1)
      Text(row?.time ?? "—")
        .font(.system(size: 26, weight: .heavy))
        .foregroundColor(FmkTheme.white)
        .fmkMonoDigits()
      Text(row.map { $0.date.isEmpty ? fmkScheduleZoneLabel() : "\($0.date) · \(fmkScheduleZoneLabel())" } ?? fmkScheduleZoneLabel())
        .font(.system(size: 10, weight: .medium))
        .foregroundColor(FmkTheme.dim)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .padding(13)
  }
}

// ── 라이브/결과 화면(Android widget_fmk_live 대응) ──

struct FmkLiveView: View {
  let live: FmkLiveState

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 7) {
        Text(live.badgeText)
          .font(.system(size: 10, weight: .heavy))
          .foregroundColor(.white) // 레드 배지 위 — 양쪽 모드 공통 흰색
          .padding(.horizontal, 7)
          .padding(.vertical, 2.5)
          .background(Capsule().fill(FmkTheme.red))
        Text(live.gpName)
          .font(.system(size: 14, weight: .heavy))
          .foregroundColor(FmkTheme.white)
          .lineLimit(1)
        Spacer(minLength: 0)
        if live.isLive && live.lapTotal > 0 {
          Text("\(live.lapCurrent)")
            .font(.system(size: 14, weight: .heavy))
            .foregroundColor(FmkTheme.white)
            .fmkMonoDigits()
          Text("/ \(live.lapTotal) LAP")
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(FmkTheme.dim)
        }
      }
      .padding(.bottom, 6)

      // 순위 행이 남은 높이를 균등하게 나눠 위젯을 가득 채운다.
      ForEach(live.rows) { row in
        HStack(spacing: 8) {
          Text("\(row.position)")
            .font(.system(size: 14, weight: .heavy))
            .foregroundColor(FmkTheme.dim)
            .frame(width: 14, alignment: .center)
            .fmkMonoDigits()
          RoundedRectangle(cornerRadius: 1.5)
            .fill(Color(argb: row.colorArgb))
            .frame(width: 3.5, height: 16)
          Text(row.name)
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(FmkTheme.white)
            .lineLimit(1)
          Spacer(minLength: 4)
          Text(row.time.isEmpty ? "—" : row.time)
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(FmkTheme.text)
            .fmkMonoDigits()
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 9).fill(FmkTheme.card))
        .padding(.vertical, 2)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
  }
}

struct FmkLiveCompactView: View {
  let live: FmkLiveState

  var body: some View {
    let leader = live.rows.first
    VStack(alignment: .leading, spacing: 3) {
      Text(live.badgeText)
        .font(.system(size: 8, weight: .heavy))
        .foregroundColor(.white) // 레드 배지 위 — 양쪽 모드 공통 흰색
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(FmkTheme.red))
      Text(live.gpName)
        .font(.system(size: 11, weight: .bold))
        .foregroundColor(FmkTheme.text)
        .lineLimit(1)
      Spacer(minLength: 0)
      Text(live.isLive ? "P1" : "우승")
        .font(.system(size: 10, weight: .semibold))
        .foregroundColor(FmkTheme.dim)
      Text(leader?.name ?? "—")
        .font(.system(size: 16, weight: .heavy))
        .foregroundColor(FmkTheme.white)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
      Text(
        live.isLive && live.lapTotal > 0
          ? "LAP \(live.lapCurrent) / \(live.lapTotal)"
          : (leader?.time.isEmpty == false ? leader!.time : "—")
      )
      .font(.system(size: 10, weight: .semibold))
      .foregroundColor(FmkTheme.dim)
      .fmkMonoDigits()
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .padding(12)
  }
}
