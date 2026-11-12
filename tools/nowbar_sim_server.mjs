#!/usr/bin/env node
// Now Bar 검증용 가짜 live.json 서버 (의존성 없음, Node 18+).
//
// 실제 F1 세션이 없어도 삼성 Now Bar 검증 TC 를 찍을 수 있게, collector 의
// /live.json 과 같은 모양의 스냅샷을 단계별로 내보낸다. 앱(홈·라이브 센터)과
// Now Bar 서비스가 모두 이 서버를 폴링하므로 앱을 강제 종료하거나 화면을 꺼도
// 실제 경기 때와 같은 경로로 카드가 갱신된다.
//
// 사용법:
//   node tools/nowbar_sim_server.mjs            # 8787 포트
//   adb reverse tcp:8787 tcp:8787               # 폰의 localhost:8787 → 노트북
//   flutter run  (디버그 빌드의 기본 LIVE_JSON_URL 이 http://localhost:8787/live.json)
//
// 조작: 터미널에서 명령을 치거나 같은 이름의 HTTP 경로를 부른다.
//   race | quali | sprint | fp | cancel | redend   시나리오 시작(1단계)
//   n (또는 빈 줄)   다음 단계        p   이전 단계
//   idle             세션 없음        off  통신 장애 흉내(503) 켜기/끄기
//   s                현재 상태        예) curl localhost:8787/sim/n
//
// 릴리스 빌드와 무관하다 — 앱에는 시뮬레이션 코드가 들어가지 않는다.

import http from 'node:http';
import readline from 'node:readline';

const PORT = Number(process.env.PORT ?? 8787);
const MY = (process.argv.find((a) => a.startsWith('--my='))?.slice(5) ?? 'HAM').toUpperCase();

// 2026 라인업(앱 lib/data/drivers.dart 와 같은 TLA·한글 이름).
const DRIVERS = {
  NOR: ['1', '랜도 노리스'], VER: ['3', '막스 베르스타펜'], LEC: ['16', '샤를 르클레르'],
  PIA: ['81', '오스카 피아스트리'], HAM: ['44', '루이스 해밀턴'], RUS: ['63', '조지 러셀'],
  ANT: ['12', '키미 안토넬리'], SAI: ['55', '카를로스 사인츠'], ALO: ['14', '페르난도 알론소'],
  GAS: ['10', '피에르 가슬리'], ALB: ['23', '알렉산더 알본'], HAD: ['6', '아이작 하자르'],
  HUL: ['27', '니코 휠켄베르크'], BEA: ['87', '올리버 베어만'], OCO: ['31', '에스테반 오콘'],
  LAW: ['30', '리암 로슨'], STR: ['18', '랜스 스트롤'], COL: ['43', '프랑코 콜라핀토'],
  BOR: ['5', '가브리엘 보르톨레토'], LIN: ['41', '아비드 린드블라드'],
  PER: ['11', '세르히오 페레스'], BOT: ['77', '발테리 보타스'],
};
const BASE = Object.keys(DRIVERS);

/** MY 드라이버를 지정 순위에 놓은 순서. 나머지는 기본 순서를 유지한다. */
function order({ leader = 'NOR', myPosition = 5 } = {}) {
  const rest = BASE.filter((c) => c !== MY && c !== leader);
  const list = [leader, ...rest];
  if (MY !== leader) list.splice(myPosition - 1, 0, MY);
  return list;
}

const RACE = { sessionType: 'Race', sessionName: 'Race', totalLaps: 71 };
const SPRINT = { sessionType: 'Race', sessionName: 'Sprint', totalLaps: 24 };
const QUALI = { sessionType: 'Qualifying', sessionName: 'Qualifying' };
const FP1 = { sessionType: 'Practice', sessionName: 'Practice 1' };

// label 은 영상 자막·엑셀 대조용. track: 1 그린, 4 SC, 5 레드, 6 VSC. minutes: 남은 시간 시작값.
const SCENARIOS = {
  race: [
    { ...RACE, label: 'TC-01 레이스 시작 · LAP 1/71', lap: 1 },
    { ...RACE, label: 'TC-04 LAP 12/71', lap: 12 },
    { ...RACE, label: 'TC-04 LAP 13/71 (랩 갱신)', lap: 13 },
    { ...RACE, label: 'TC-05 세이프티카', lap: 14, track: '4' },
    { ...RACE, label: 'TC-05 그린 복귀', lap: 17 },
    { ...RACE, label: 'TC-05 VSC', lap: 25, track: '6' },
    { ...RACE, label: 'TC-05 VSC 해제', lap: 26 },
    { ...RACE, label: 'TC-06 레드 플래그 · 세션 중단', lap: 30, track: '5', clockStopped: true },
    { ...RACE, label: 'TC-06 재개', lap: 31 },
    { ...RACE, label: 'TC-08 순위 변동 (선두 VER, MY P5→P4)', lap: 45, leader: 'VER', myPosition: 4 },
    { ...RACE, label: 'TC-12 체커기 · 결과 표시 (5분 뒤 자동 제거)', lap: 71, leader: 'VER', myPosition: 4, status: 'ended' },
  ],
  quali: [
    { ...QUALI, label: 'TC-02 퀄리파잉 Q1 시작', part: 1, minutes: 18 },
    { ...QUALI, label: 'Q1 종료 (단계 사이)', part: 1, minutes: 0, status: 'ended', clockStopped: true },
    { ...QUALI, label: 'TC-07 Q2', part: 2, minutes: 15, myPosition: 4 },
    { ...QUALI, label: 'Q2 종료 (단계 사이)', part: 2, minutes: 0, status: 'ended', clockStopped: true, myPosition: 4 },
    { ...QUALI, label: 'TC-07 Q3', part: 3, minutes: 12, leader: 'VER', myPosition: 3 },
    { ...QUALI, label: 'TC-12 퀄리파잉 종료 · 폴 포지션', part: 3, minutes: 0, status: 'ended', clockStopped: true, leader: 'VER', myPosition: 3 },
  ],
  sprint: [
    { ...SPRINT, label: '스프린트 시작 · LAP 1/24', lap: 1 },
    { ...SPRINT, label: '스프린트 LAP 12/24', lap: 12 },
    { ...SPRINT, label: '스프린트 종료', lap: 24, status: 'ended' },
  ],
  fp: [
    { ...FP1, label: 'TC-02 FP1 시작', minutes: 60 },
    { ...FP1, label: 'FP1 레드 플래그 (피드 Aborted → inactive)', minutes: 41, track: '5', clockStopped: true, status: 'inactive' },
    { ...FP1, label: 'FP1 재개', minutes: 41 },
    { ...FP1, label: 'FP1 종료', minutes: 0, status: 'ended', clockStopped: true },
  ],
  cancel: [
    { ...FP1, label: 'TC-15 세션 진행 중', minutes: 60 },
    { ...FP1, label: 'TC-15 세션 취소 (inactive) → 카드 제거', minutes: 60, status: 'inactive', clockStopped: true },
  ],
  redend: [
    { ...RACE, label: 'TC-16 레이스 진행 · LAP 20/71', lap: 20 },
    { ...RACE, label: 'TC-16 레드 플래그', lap: 21, track: '5', clockStopped: true },
    { ...RACE, label: 'TC-16 재개 없이 종료 · 결과 표시', lap: 21, status: 'ended', clockStopped: true },
  ],
};

const state = { scenario: null, index: 0, stepStartedAt: Date.now(), endedAt: null, offline: false };

function clock(ms) {
  const total = Math.max(0, Math.floor(ms / 1000));
  const pad = (n) => String(n).padStart(2, '0');
  return `${pad(Math.floor(total / 3600))}:${pad(Math.floor((total % 3600) / 60))}:${pad(total % 60)}`;
}

function driver(code, index, step) {
  const [racingNumber, displayName] = DRIVERS[code];
  const race = step.sessionType === 'Race';
  const lap = `1:1${1 + Math.floor(index / 8)}.${String(100 + index * 37).slice(-3)}`;
  return {
    position: index + 1, racingNumber, code, displayName,
    gapToLeader: index === 0 ? null : race ? `+${(index * 2.468).toFixed(3)}` : `+${(index * 0.123).toFixed(3)}`,
    interval: index === 0 || !race ? null : `+${(0.8 + (index % 5) * 0.217).toFixed(3)}`,
    lapTime: race ? null : lap, displayTime: race ? null : lap,
    lastLapTime: lap, bestLapTime: lap,
    compound: 'MEDIUM', tyreAge: 8 + index, pitStops: 1, inPit: false, retired: false,
    qualifyingEliminatedIn: null, source: 'timing-data',
  };
}

function snapshot() {
  const now = new Date();
  const steps = SCENARIOS[state.scenario];
  if (!steps) {
    return { status: 'inactive', mode: 'unknown', raceId: null, raceName: null, sessionType: null,
      sessionName: null, topThree: [], classification: [], updatedAt: now.toISOString() };
  }
  const step = steps[state.index];
  const status = step.status ?? 'live';
  const classification = order(step).map((code, i) => driver(code, i, step));
  const elapsed = step.clockStopped ? 0 : Date.now() - state.stepStartedAt;
  // 레이스는 2시간 제한 시계, 그 밖은 단계가 정한 남은 시간에서 흘러간다.
  const startMs = (step.minutes ?? (step.sessionType === 'Race' ? 120 - (step.lap ?? 0) * 1.5 : 0)) * 60_000;
  const ended = status === 'ended';
  return {
    status,
    mode: ended ? 'latest-ended-session' : 'live-candidate',
    raceId: 'brazil-2026',
    raceName: 'São Paulo Grand Prix',
    sessionKey: 'sim',
    sessionType: step.sessionType,
    sessionName: step.sessionName,
    qualifyingPart: step.part ?? null,
    topThree: classification.slice(0, 3).map((d) => ({ ...d, source: 'classification-fallback' })),
    classification,
    trackStatus: step.track ?? '1',
    remainingTime: clock(startMs - elapsed),
    clockStopped: Boolean(step.clockStopped),
    raceControlMessages: [],
    recentLapStarts: [],
    ...(step.sessionType === 'Race' ? { currentLap: step.lap, totalLaps: step.totalLaps } : {}),
    ...(ended && state.endedAt
      ? { endedAt: new Date(state.endedAt).toISOString(),
          visibleUntil: new Date(state.endedAt + 30 * 60_000).toISOString() }
      : {}),
    updatedAt: now.toISOString(),
  };
}

function describe() {
  if (!state.scenario) return `세션 없음(idle)${state.offline ? ' · 통신 장애 ON' : ''}`;
  const steps = SCENARIOS[state.scenario];
  return `[${state.scenario} ${state.index + 1}/${steps.length}] ${steps[state.index].label}` +
    (state.offline ? ' · 통신 장애 ON' : '');
}

function enter(scenario, index) {
  state.scenario = scenario;
  state.index = index;
  state.stepStartedAt = Date.now();
  const step = scenario ? SCENARIOS[scenario][index] : null;
  state.endedAt = step?.status === 'ended' ? Date.now() : null;
}

function command(raw) {
  const cmd = raw.trim().toLowerCase();
  if (cmd in SCENARIOS) enter(cmd, 0);
  else if (cmd === '' || cmd === 'n' || cmd === 'next') {
    if (!state.scenario) return '시나리오를 먼저 고르세요: ' + Object.keys(SCENARIOS).join(' | ');
    const last = SCENARIOS[state.scenario].length - 1;
    if (state.index >= last) return `마지막 단계입니다. ${describe()}`;
    enter(state.scenario, state.index + 1);
  } else if (cmd === 'p' || cmd === 'prev') {
    if (state.scenario && state.index > 0) enter(state.scenario, state.index - 1);
  } else if (cmd === 'idle') enter(null, 0);
  else if (cmd === 'off') state.offline = !state.offline;
  else if (cmd !== 's' && cmd !== 'status') {
    return `알 수 없는 명령: ${cmd}  (${Object.keys(SCENARIOS).join(' | ')} | n | p | idle | off | s)`;
  }
  return describe();
}

const server = http.createServer((req, res) => {
  const url = new URL(req.url ?? '/', 'http://localhost');
  if (url.pathname.startsWith('/sim/')) {
    const message = command(decodeURIComponent(url.pathname.slice(5)));
    console.log(message);
    res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end(message + '\n');
    return;
  }
  if (url.pathname !== '/live.json') {
    // 순위·투표·좌표 등 다른 endpoint 는 없다 — 앱은 해당 카드를 숨긴다.
    res.writeHead(404, { 'Content-Type': 'application/json' });
    res.end('{"error":"not found"}');
    return;
  }
  if (state.offline) {
    res.writeHead(503, { 'Content-Type': 'application/json' });
    res.end('{"error":"simulated outage"}');
    return;
  }
  const delay = Number(url.searchParams.get('delay') ?? 0) || 0;
  const body = {
    snapshot: snapshot(),
    lastSession: null,
    collector: { connectionStatus: 'connected', connected: true, connecting: false,
      updatedAt: new Date().toISOString() },
    // 지연 재생 계약(라이브 센터 영상 싱크) — 시뮬레이션은 지연 없이 같은 스냅샷을 준다.
    ...(delay > 0
      ? { playback: { requestedDelaySeconds: delay, appliedDelaySeconds: delay,
          capturedAt: new Date().toISOString() } }
      : {}),
  };
  res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
  res.end(JSON.stringify(body));
});

server.listen(PORT, () => {
  console.log(`Now Bar 시뮬레이션 서버: http://localhost:${PORT}/live.json  (MY=${MY})`);
  console.log(`명령: ${Object.keys(SCENARIOS).join(' | ')} | n(다음) | p(이전) | idle | off | s`);
  console.log(describe());
});

if (process.stdin.isTTY) {
  readline.createInterface({ input: process.stdin }).on('line', (line) => console.log(command(line)));
}
