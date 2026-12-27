import SwiftUI
import WidgetKit

// WEC 위젯 2종 — 일정(다음 라운드·D-day)과 MY WEC TEAM(고른 제조사의 순위·포인트).
// Android FmkWecScheduleWidgetProvider / FmkWecTeamWidgetProvider 의 iOS 대응이고,
// 생김새는 MY PICKS 위젯(FmkMyPicksWidgets.swift)의 부품을 그대로 쓴다.
//
// 데이터는 앱이 저장한 wec* 키만 읽는다(lib/services/wec_widget_payload.dart 와 수동
// 동기화). 위젯은 네트워크를 쓰지 않는다 — 라운드 목록 전체를 받아 두고, 날짜가
// 바뀔 때마다 '다음 라운드'와 D-day 를 스스로 다시 계산한다.
// WEC 팔로우를 끈 기기에선 '탭해서 열기' 안내 + fmkwidget://wecfollow(앱의 Via Endurance — 들어가면 켜진다).

/// 제네시스 마그마(lib/theme/app_colors.dart `genesisMagma`) — 일정 위젯의 세로 줄.
private let fmkWecMagma = Color(argb: 0xFFF2_542D)

struct FmkWecRound: Decodable {
  let round: Int
  let name: String
  let circuit: String
  let date: String
  /// 주말 첫날(서킷 현지 달력 날짜), 20270326.
  let ymd: Int
  /// 주말이 끝난 것으로 보는 시각(epoch 초 — 32비트 Int 에도 들어가게 Double 로 읽는다).
  let overAt: Double
  /// 레이스 시작 시각 문자열('일 03:00', 앱이 기기 시간대로 만든 것). 발표 전엔 빈 문자열.
  let time: String

  /// 주말 첫날까지 남은 날 수(오늘이면 0, 지났으면 음수). 앱의 `WecRound.daysUntil`
  /// 과 같은 규칙 — 서킷 현지 날짜와 기기의 오늘 날짜를 달력 날짜끼리 뺀다.
  func daysUntil(_ now: Date) -> Int {
    // 기기 달력이 불기·일본 연호여도 연도가 서기로 나오게 그레고리력으로 뽑는다.
    var local = Calendar(identifier: .gregorian)
    local.timeZone = .current
    let today = local.dateComponents([.year, .month, .day], from: now)
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC") ?? .current
    var start = DateComponents()
    start.year = ymd / 10000
    start.month = ymd / 100 % 100
    start.day = ymd % 100
    guard let from = utc.date(from: today), let to = utc.date(from: start) else { return 0 }
    return Int((to.timeIntervalSince(from) / 86_400).rounded())
  }
}

struct FmkWecCarResult: Identifiable {
  let car: String
  let position: String
  var id: String { car }
}

struct FmkWecData {
  var following = false
  var season = 0
  var zoneLabel = ""
  var rounds: [FmkWecRound] = []
  var teamNameEn = ""
  var teamNameKo = ""
  var teamColorArgb = 0
  var teamPosition = 0
  var teamPoints = ""
  /// 순위가 지난 시즌 최종일 때 그 연도(개막 전). 아니면 0.
  var teamStandingsSeason = 0
  var teamCars = ""
  var lastResults: [FmkWecCarResult] = []

  var teamTitle: String {
    !teamNameEn.isEmpty ? teamNameEn.uppercased() : (teamNameKo.isEmpty ? "—" : teamNameKo)
  }
  var teamAccent: Color { teamColorArgb == 0 ? fmkWecMagma : Color(argb: teamColorArgb) }
  var teamKicker: String {
    teamStandingsSeason > 0 ? "MY WEC TEAM · \(teamStandingsSeason)" : "MY WEC TEAM"
  }

  /// 아직 끝나지 않은 가장 가까운 라운드. 시즌이 끝났으면 nil.
  func nextRound(at date: Date) -> FmkWecRound? {
    rounds.first { $0.overAt > date.timeIntervalSince1970 }
  }

  static func load() -> FmkWecData {
    let store = UserDefaults(suiteName: fmkAppGroupId)
    func str(_ key: String) -> String { store?.string(forKey: key) ?? "" }
    func num(_ key: String) -> Int { store?.integer(forKey: key) ?? 0 }
    var data = FmkWecData()
    data.following = num("wecFollowing") == 1
    guard data.following else { return data }
    data.season = num("wecSeason")
    data.zoneLabel = str("wecZoneLabel")
    if let raw = str("wecRoundsJson").data(using: .utf8) {
      data.rounds = (try? JSONDecoder().decode([FmkWecRound].self, from: raw)) ?? []
    }
    data.teamNameEn = str("wecTeamNameEn")
    data.teamNameKo = str("wecTeamNameKo")
    data.teamColorArgb = num("wecTeamColor")
    data.teamPosition = num("wecTeamPos")
    data.teamPoints = str("wecTeamPts")
    data.teamStandingsSeason = num("wecTeamStandingsSeason")
    data.teamCars = str("wecTeamCars")
    data.lastResults = (1...2).compactMap { index in
      let car = str("wecTeamLast\(index)Car")
      return car.isEmpty
        ? nil : FmkWecCarResult(car: car, position: str("wecTeamLast\(index)Pos"))
    }
    return data
  }
}

struct FmkWecEntry: TimelineEntry {
  let date: Date
  let data: FmkWecData
}

struct FmkWecProvider: TimelineProvider {
  func placeholder(in context: Context) -> FmkWecEntry {
    FmkWecEntry(date: Date(), data: .load())
  }
  func getSnapshot(in context: Context, completion: @escaping (FmkWecEntry) -> Void) {
    completion(FmkWecEntry(date: Date(), data: .load()))
  }
  func getTimeline(in context: Context, completion: @escaping (Timeline<FmkWecEntry>) -> Void) {
    let data = FmkWecData.load()
    let now = Date()
    // 지금 + 앞으로 사흘의 자정: D-day 가 날짜가 바뀔 때 넘어가게 미리 그려 둔다.
    var dates = [now]
    let calendar = Calendar.current
    let midnight = calendar.startOfDay(for: now)
    for day in 1...3 {
      if let next = calendar.date(byAdding: .day, value: day, to: midnight) {
        dates.append(next)
      }
    }
    completion(
      Timeline(
        entries: dates.map { FmkWecEntry(date: $0, data: data) },
        policy: .after(now.addingTimeInterval(24 * 3600))))
  }
}

/// 아직 Via Endurance 에 들어온 적 없는 기기의 안내. 탭하면 앱이 Endurance 로 열린다.
private struct FmkWecEmptyView: View {
  let kicker: String
  let hint: String
  var body: some View {
    FmkPlainLayout(compact: true) {
      VStack(alignment: .leading, spacing: 4) {
        FmkKicker(text: kicker)
        Spacer(minLength: 0)
        Text("Via Endurance")
          .font(.system(size: 16, weight: .heavy))
          .foregroundColor(FmkTheme.white)
        Text(hint)
          .font(.system(size: 10.5, weight: .semibold))
          .foregroundColor(FmkTheme.dim)
          .lineSpacing(1)
        Spacer(minLength: 0)
        Text("홈 제목 › Via Endurance")
          .font(.system(size: 9, weight: .bold))
          .foregroundColor(FmkTheme.ghost)
      }
    }
  }
}

private func fmkWecDeeplink(following: Bool) -> URL? {
  URL(string: following ? "fmkwidget://wec?homeWidget" : "fmkwidget://wecfollow?homeWidget")
}

@available(iOSApplicationExtension 16.0, *)
private func fmkWecIsAccessory(_ family: WidgetFamily) -> Bool {
  family == .accessoryInline || family == .accessoryRectangular
}

// ── WEC 일정 ──

struct FmkWecScheduleWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "FmkWecScheduleWidget", provider: FmkWecProvider()) { entry in
      FmkWecScheduleView(entry: entry)
    }
    .configurationDisplayName("WEC 일정")
    .description("다음 WEC 레이스와 D-day 를 보여줍니다. 앱 홈 제목에서 Via Endurance 를 열면 표시됩니다.")
    .supportedFamilies(fmkMyPicksFamilies)
    .contentMarginsDisabled()
  }
}

struct FmkWecScheduleView: View {
  @Environment(\.widgetFamily) private var family
  let entry: FmkWecEntry

  private var data: FmkWecData { entry.data }
  private var next: FmkWecRound? { data.nextRound(at: entry.date) }

  private var isAccessory: Bool {
    if #available(iOSApplicationExtension 16.0, *) { return fmkWecIsAccessory(family) }
    return false
  }

  /// 'D-12', 주말이 시작됐으면 'D-DAY'.
  private func dday(_ round: FmkWecRound) -> String {
    let days = round.daysUntil(entry.date)
    return days > 0 ? "D-\(days)" : "D-DAY"
  }

  /// '일 03:00 KST'. 시작 시각이 발표되기 전엔 빈 문자열.
  private func startLabel(_ round: FmkWecRound) -> String {
    round.time.isEmpty ? "" : [round.time, data.zoneLabel].filter { !$0.isEmpty }.joined(separator: " ")
  }

  var body: some View {
    Group {
      if isAccessory {
        if #available(iOSApplicationExtension 16.0, *) {
          accessoryBody.fmkAccessoryBackground()
        }
      } else if !data.following {
        FmkWecEmptyView(kicker: "WEC", hint: "탭해서 열면\n다음 레이스가 표시됩니다")
          .fmkWidgetBackground()
      } else if family == .systemSmall {
        smallBody.fmkMyPicksBackground(accent: fmkWecMagma)
      } else {
        mediumBody.fmkMyPicksBackground(accent: fmkWecMagma)
      }
    }
    .widgetURL(fmkWecDeeplink(following: data.following))
  }

  /// 2×2: 킥커 → 라운드 이름(최대 2줄) → 날짜 → 아래 큰 D-day.
  private var smallBody: some View {
    FmkPlainLayout(compact: true) {
      VStack(alignment: .leading, spacing: 0) {
        FmkKicker(text: next.map { "WEC · R\($0.round)" } ?? "WEC")
        Spacer(minLength: 2)
        FmkCodeHeadline(code: next?.name ?? "시즌 종료", accent: fmkWecMagma, size: 20, lines: 2)
        Text(next?.date ?? (data.season > 0 ? "\(data.season) 시즌" : ""))
          .font(.system(size: 10.5, weight: .bold))
          .foregroundColor(FmkTheme.dim)
          .lineLimit(1)
          .padding(.top, 4)
        Spacer(minLength: 4)
        if let next = next {
          Text(dday(next))
            .font(.system(size: 30, weight: .heavy))
            .foregroundColor(FmkTheme.white)
            .fmkMonoDigits()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
      }
    }
  }

  /// 4×2: 왼쪽 라운드 이름·서킷·날짜, 오른쪽 D-day 와 레이스 시작 시각.
  private var mediumBody: some View {
    FmkPlainLayout(compact: false) {
      HStack(spacing: 14) {
        VStack(alignment: .leading, spacing: 0) {
          FmkKicker(
            text: next.map { "WEC · ROUND \($0.round)/\(data.rounds.count)" } ?? "WEC")
          Spacer(minLength: 2)
          FmkCodeHeadline(
            code: next?.name ?? "시즌 종료", accent: fmkWecMagma, size: 24, lines: 2)
          Text(
            next.map { [$0.circuit, $0.date].filter { !$0.isEmpty }.joined(separator: " · ") }
              ?? (data.season > 0 ? "\(data.season) 시즌" : "")
          )
          .font(.system(size: 11.5, weight: .bold))
          .foregroundColor(FmkTheme.dim)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
          .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        if let next = next {
          VStack(alignment: .trailing, spacing: 0) {
            Text("RACE")
              .font(.system(size: 9, weight: .bold))
              .foregroundColor(FmkTheme.dim)
            Text(dday(next))
              .font(.system(size: 30, weight: .heavy))
              .foregroundColor(FmkTheme.white)
              .fmkMonoDigits()
              .lineLimit(1)
              .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            // 레이스 시작 시각은 발표 전엔 없다 — 라벨까지 숨긴다.
            if !startLabel(next).isEmpty {
              Text("START")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(FmkTheme.dim)
              Text(startLabel(next))
                .font(.system(size: 13, weight: .heavy))
                .foregroundColor(FmkTheme.text)
                .fmkMonoDigits()
                .lineLimit(1)
            }
          }
          .frame(width: 104, alignment: .trailing)
        }
      }
    }
  }

  @available(iOSApplicationExtension 16.0, *)
  @ViewBuilder
  private var accessoryBody: some View {
    if family == .accessoryInline {
      if !data.following {
        Text("🏁 Via Endurance 열기")
      } else if let next = next {
        Text("🏁 WEC \(next.name) \(dday(next))")
      } else {
        Text("🏁 WEC 시즌 종료")
      }
    } else {
      VStack(alignment: .leading, spacing: 1) {
        Text(next.map { "WEC · R\($0.round)" } ?? "WEC")
          .font(.system(size: 11, weight: .heavy)).lineLimit(1)
        Text(
          !data.following ? "탭해서 Via Endurance 열기" : (next?.name ?? "시즌 종료")
        )
        .font(.system(size: 12, weight: .semibold)).lineLimit(1)
        if data.following, let next = next {
          Text("\(dday(next)) · \(next.date)")
            .font(.system(size: 12, weight: .heavy)).fmkMonoDigits().lineLimit(1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

// ── MY WEC TEAM ──

struct FmkWecTeamWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "FmkWecTeamWidget", provider: FmkWecProvider()) { entry in
      FmkWecTeamView(entry: entry)
    }
    .configurationDisplayName("MY WEC TEAM")
    .description("내 WEC 팀의 제조사 순위·포인트와 지난 레이스 성적을 보여줍니다. WEC 화면의 MY TEAM 에서 고르세요.")
    .supportedFamilies(fmkMyPicksFamilies)
    .contentMarginsDisabled()
  }
}

struct FmkWecTeamView: View {
  @Environment(\.widgetFamily) private var family
  let entry: FmkWecEntry

  private var data: FmkWecData { entry.data }
  private var found: Bool { data.teamPosition > 0 }

  private var isAccessory: Bool {
    if #available(iOSApplicationExtension 16.0, *) { return fmkWecIsAccessory(family) }
    return false
  }

  var body: some View {
    Group {
      if isAccessory {
        if #available(iOSApplicationExtension 16.0, *) {
          accessoryBody.fmkAccessoryBackground()
        }
      } else if !data.following {
        FmkWecEmptyView(kicker: "MY WEC TEAM", hint: "탭해서 열면\n순위·포인트가 표시됩니다")
          .fmkWidgetBackground()
      } else if family == .systemSmall {
        smallBody.fmkMyPicksBackground(accent: data.teamAccent)
      } else {
        mediumBody.fmkMyPicksBackground(accent: data.teamAccent)
      }
    }
    .widgetURL(fmkWecDeeplink(following: data.following))
  }

  /// 2×2: 킥커 → 제조사명 → 차 번호 → 하단 [P8 ··· 14 PTS].
  private var smallBody: some View {
    FmkPlainLayout(compact: true) {
      VStack(alignment: .leading, spacing: 0) {
        FmkKicker(text: data.teamKicker)
        Spacer(minLength: 2)
        FmkCodeHeadline(code: data.teamTitle, accent: data.teamAccent, size: 22, lines: 2)
        if !data.teamCars.isEmpty {
          Text(data.teamCars)
            .font(.system(size: 10.5, weight: .bold))
            .foregroundColor(FmkTheme.dim)
            .lineLimit(1)
            .padding(.top, 4)
        }
        Spacer(minLength: 4)
        FmkStatLine(
          found: found, position: data.teamPosition, points: data.teamPoints, compact: true)
      }
    }
  }

  /// 4×2: 좌측 팀 블록(제조사명 + P·PTS) + 우측 지난 레이스의 두 대 성적.
  private var mediumBody: some View {
    FmkPlainLayout(compact: false) {
      HStack(spacing: 14) {
        VStack(alignment: .leading, spacing: 0) {
          FmkKicker(text: data.teamKicker)
          Spacer(minLength: 2)
          FmkCodeHeadline(code: data.teamTitle, accent: data.teamAccent, size: 26, lines: 2)
          HStack(alignment: .lastTextBaseline, spacing: 8) {
            Text(found ? "P\(data.teamPosition)" : "—")
              .font(.system(size: 26, weight: .heavy))
              .foregroundColor(FmkTheme.white).fmkMonoDigits()
            if found && !data.teamPoints.isEmpty {
              HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text(data.teamPoints)
                  .font(.system(size: 17, weight: .heavy))
                  .foregroundColor(FmkTheme.white).fmkMonoDigits()
                Text("PTS")
                  .font(.system(size: 9, weight: .bold))
                  .foregroundColor(FmkTheme.dim)
              }
            }
          }
          .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        VStack(spacing: 6) {
          if data.lastResults.isEmpty {
            // 시즌 첫 레이스 전: 성적이 없으니 다음 라운드와 D-day 를 보여준다
            // (차 번호만 떠 있으면 칸이 비어 보였다).
            nextRoundPanel
          } else {
            ForEach(data.lastResults) { result in
              HStack(spacing: 6) {
                Text(result.car)
                  .font(.system(size: 17, weight: .heavy))
                  .foregroundColor(FmkTheme.white)
                  .lineLimit(1)
                  .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                Text(result.position.isEmpty ? "—" : result.position)
                  .font(.system(size: 16, weight: .heavy))
                  .foregroundColor(FmkTheme.text)
                  .fmkMonoDigits()
                  .lineLimit(1)
                  .minimumScaleFactor(0.7)
              }
              .padding(.horizontal, 10)
              .frame(maxHeight: .infinity)
              .background(RoundedRectangle(cornerRadius: 9).fill(FmkTheme.card))
            }
          }
        }
        .frame(width: 126)
      }
    }
  }

  /// 4×2 오른쪽 칸(지난 레이스 성적이 없을 때): 'NEXT · R1' → 라운드 이름 → D-day.
  private var nextRoundPanel: some View {
    let next = data.nextRound(at: entry.date)
    let days = next?.daysUntil(entry.date) ?? 0
    return VStack(alignment: .leading, spacing: 0) {
      Text(next.map { "NEXT · R\($0.round)" } ?? "WEC")
        .font(.system(size: 9, weight: .bold))
        .tracking(1.2)
        .foregroundColor(FmkTheme.dim)
        .lineLimit(1)
      Text(next?.name ?? "시즌 종료")
        .font(.system(size: 13, weight: .heavy))
        .foregroundColor(FmkTheme.text)
        .lineLimit(2)
        .minimumScaleFactor(0.8)
        .padding(.top, 4)
      Spacer(minLength: 2)
      if next != nil {
        Text(days > 0 ? "D-\(days)" : "D-DAY")
          .font(.system(size: 22, weight: .heavy))
          .foregroundColor(FmkTheme.white)
          .fmkMonoDigits()
          .lineLimit(1)
          .minimumScaleFactor(0.7)
      }
    }
    .padding(10)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .background(RoundedRectangle(cornerRadius: 9).fill(FmkTheme.card))
  }

  @available(iOSApplicationExtension 16.0, *)
  @ViewBuilder
  private var accessoryBody: some View {
    if family == .accessoryInline {
      Text(
        data.following
          // 순위표에 없는 제조사(개막 전 신규 참가)는 이름만 — '— · pts' 가 남지 않게.
          ? (found && !data.teamPoints.isEmpty
            ? "🏁 \(data.teamTitle) P\(data.teamPosition) · \(data.teamPoints)pts"
            : "🏁 \(data.teamTitle)")
          : "🏁 Via Endurance 열기")
    } else {
      VStack(alignment: .leading, spacing: 1) {
        Text(data.teamKicker)
          .font(.system(size: 11, weight: .heavy)).lineLimit(1)
        Text(data.following ? data.teamTitle : "탭해서 Via Endurance 열기")
          .font(.system(size: 12, weight: .semibold)).lineLimit(1)
        if data.following && found {
          Text("P\(data.teamPosition) · \(data.teamPoints) PTS")
            .font(.system(size: 12, weight: .heavy)).fmkMonoDigits().lineLimit(1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}
