package kr.formulamagazine.fmk.wear

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import androidx.wear.compose.foundation.lazy.ScalingLazyColumn
import androidx.wear.compose.foundation.lazy.ScalingLazyListScope
import androidx.wear.compose.foundation.lazy.rememberScalingLazyListState
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.Text
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

// 워치 앱 화면 — 좌우로 넘기는 4쪽(일정 / 라이브·결과 / 순위 / MY). 애플워치
// `FmkWatchRootView.swift` 와 같은 구성이다. 데이터는 전부 폰이 넘겨준 것이고
// 네트워크는 라이브 쪽의 세션 창 fetch 뿐이다.

/** 워치는 항상 검은 배경이라 다크 값만 둔다(애플워치 FmkWatchTheme 와 같은 값). 노란색 금지. */
object FmkWearColors {
    val white = Color(0xFFFAFAFA)
    val text = Color(0xFFD4D4D8)
    val dim = Color(0xFFA1A1AA)
    val ghost = Color(0xFF52525B)
    val red = Color(0xFFEF4444)
    val card = Color(0x1FFFFFFF)
}

private fun style(size: Int, weight: FontWeight = FontWeight.Normal, color: Color = FmkWearColors.text) =
    TextStyle(fontSize = size.sp, fontWeight = weight, color = color)

/** 시간·순위·포인트용 — 숫자 폭을 고정해 줄마다 자리가 흔들리지 않게. */
private fun digits(size: Int, weight: FontWeight = FontWeight.SemiBold, color: Color = FmkWearColors.text) =
    style(size, weight, color).copy(fontFeatureSettings = "tnum")

@Composable
fun FmkWearApp() {
    val context = LocalContext.current
    val revision by FmkWearData.revision.collectAsState()
    // 30초마다 '지금'을 갱신해 다음 세션 강조·D-day 가 화면을 켜 둔 채로도 넘어가게 한다.
    var nowMs by remember { mutableLongStateOf(System.currentTimeMillis()) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) {
                nowMs = System.currentTimeMillis()
                delay(30_000)
            }
        }
    }
    val store = remember(revision) { FmkWearData.store(context) }
    val payload = remember(store, nowMs) { FmkPayload.load(store).scheduleAt(nowMs) }

    MaterialTheme {
        Box(Modifier.fillMaxSize().background(Color.Black)) {
            if (payload.isEmpty) {
                EmptyPage()
            } else {
                val pager = rememberPagerState { 4 }
                HorizontalPager(state = pager, modifier = Modifier.fillMaxSize()) { page ->
                    when (page) {
                        0 -> SchedulePage(payload, nowMs)
                        1 -> LivePage(payload, store, nowMs, visible = pager.currentPage == 1)
                        2 -> StandingsPage(store)
                        else -> MyPicksPage(store)
                    }
                }
                PageDots(count = 4, current = pager.currentPage, modifier = Modifier.align(Alignment.BottomCenter))
            }
        }
    }
}

@Composable
private fun PageDots(count: Int, current: Int, modifier: Modifier = Modifier) {
    Row(modifier.padding(bottom = 5.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        repeat(count) { index ->
            Box(
                Modifier.size(5.dp).clip(CircleShape)
                    .background(if (index == current) FmkWearColors.white else FmkWearColors.ghost)
            )
        }
    }
}

/** 둥근 화면에서 글자가 가장자리에 잘리지 않도록 좌우 여백을 화면 폭에 비례해 준다. */
@Composable
private fun PageColumn(content: ScalingLazyListScope.() -> Unit) {
    val state = rememberScalingLazyListState(initialCenterItemIndex = 0, initialCenterItemScrollOffset = 0)
    val config = LocalConfiguration.current
    val round = config.isScreenRound
    val side = if (round) (config.screenWidthDp * 0.09f).dp else 8.dp
    ScalingLazyColumn(
        modifier = Modifier.fillMaxSize().padding(horizontal = side),
        state = state,
        // 기본값(첫 항목을 화면 가운데에 둠)이면 위쪽 절반이 빈다 — 내용이 몇 줄뿐이라
        // 위에서부터 채운다. 아래 여백은 쪽 표시 점과 둥근 모서리를 피하는 만큼.
        autoCentering = null,
        contentPadding = PaddingValues(top = if (round) 26.dp else 8.dp, bottom = if (round) 40.dp else 20.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp),
        horizontalAlignment = Alignment.Start,
        content = content,
    )
}

@Composable
private fun EmptyPage() {
    Column(
        Modifier.fillMaxSize().padding(24.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text("비아 포뮬러", style = style(16, FontWeight.Bold, FmkWearColors.white))
        Spacer(Modifier.height(6.dp))
        Text(
            "휴대폰에서 앱을 한 번 열면\n일정·순위가 워치로 전달됩니다.",
            style = style(12, color = FmkWearColors.dim),
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun PageTitle(text: String) {
    Text(
        text,
        style = style(11, FontWeight.Bold, FmkWearColors.dim),
        modifier = Modifier.fillMaxWidth(),
        textAlign = TextAlign.Center,
    )
}

// ── 일정 ──
@Composable
private fun SchedulePage(payload: FmkPayload, nowMs: Long) {
    val nextIndex = payload.nextScheduleIndex(nowMs)
    PageColumn {
        item { PageTitle("일정") }
        item {
            Text(
                "${payload.scheduleGpFlag} ${payload.scheduleGpName}".trim(),
                style = style(14, FontWeight.Bold, FmkWearColors.white),
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.fillMaxWidth(),
                textAlign = TextAlign.Center,
            )
        }
        if (payload.sessions.isEmpty()) {
            item { Text("다음 일정이 아직 없습니다", style = style(12, color = FmkWearColors.dim)) }
        }
        items(payload.sessions.size) { index ->
            val row = payload.sessions[index]
            val isNext = index == nextIndex
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp))
                    .background(if (isNext) FmkWearColors.card else Color.Transparent)
                    .padding(horizontal = 6.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    Modifier.width(2.dp).height(22.dp)
                        .background(if (isNext) FmkWearColors.red else FmkWearColors.ghost)
                )
                Spacer(Modifier.width(6.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        row.name,
                        style = style(
                            12,
                            if (isNext) FontWeight.Bold else FontWeight.SemiBold,
                            if (isNext) FmkWearColors.white else FmkWearColors.text,
                        ),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(row.date, style = style(10, color = FmkWearColors.dim), maxLines = 1)
                }
                Text(row.time, style = digits(13, color = if (isNext) FmkWearColors.white else FmkWearColors.text))
            }
        }
        item {
            Text(
                if (payload.zoneLabel == "KST") "한국시간(KST)" else "현지 시간(${payload.zoneLabel})",
                style = style(10, color = FmkWearColors.ghost),
                modifier = Modifier.fillMaxWidth(),
                textAlign = TextAlign.Center,
            )
        }
    }
}

// ── 라이브 · 결과 ──
// 우선순위: 세션 창 안 라이브(직접 fetch) → 폰이 result 모드로 저장한 Top 3 →
// 최근 확정 결과(lr* 키) → 그래도 없으면 다음 세션 안내.
@Composable
private fun LivePage(payload: FmkPayload, store: FmkStore, nowMs: Long, visible: Boolean) {
    val context = LocalContext.current
    var live by remember { mutableStateOf<FmkLiveState?>(null) }
    var loading by remember { mutableStateOf(false) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    // 이 쪽이 보이고 화면이 켜져 있을 때만 30초마다 받는다(세션 창 밖이면 요청 0).
    // 디바이스당 최대 시간당 120건, 전부 Cloudflare.
    LaunchedEffect(visible, lifecycle) {
        if (!visible) return@LaunchedEffect
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) {
                val now = System.currentTimeMillis()
                val current = FmkWearData.payload(context, now)
                if (current.inLiveWindow(now)) {
                    if (live == null) loading = true
                    val fetched = withContext(Dispatchers.IO) { FmkWearData.fetchLiveState(context, current, now) }
                    // 실패(null)면 직전 화면을 유지한다 — 워치는 연결이 자주 끊긴다.
                    if (fetched != null) live = fetched
                    loading = false
                } else {
                    live = null
                }
                delay(30_000)
            }
        }
    }
    val shown = live ?: payload.storedResultState ?: FmkPayload.latestResultState(store)
    val next = payload.nextRow(nowMs)

    PageColumn {
        if (shown != null) {
            item {
                Row(
                    Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        shown.badgeText,
                        style = style(10, FontWeight.Bold, Color.White),
                        modifier = Modifier.clip(RoundedCornerShape(4.dp))
                            // 레드는 '진행 중'에만 쓴다.
                            .background(if (shown.isLive) FmkWearColors.red else FmkWearColors.ghost)
                            .padding(horizontal = 6.dp, vertical = 2.dp),
                    )
                    if (shown.isLive && shown.lapTotal > 0) {
                        Spacer(Modifier.width(5.dp))
                        Text("LAP ${shown.lapCurrent}/${shown.lapTotal}", style = digits(10, color = FmkWearColors.dim))
                    }
                }
            }
            item {
                Text(
                    shown.gpName,
                    style = style(13, FontWeight.Bold, FmkWearColors.white),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.fillMaxWidth(),
                    textAlign = TextAlign.Center,
                )
            }
            items(shown.rows.size) { index ->
                val row = shown.rows[index]
                Row(Modifier.fillMaxWidth().padding(vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        "P${row.position}",
                        style = digits(12, FontWeight.Bold, FmkWearColors.dim),
                        modifier = Modifier.width(24.dp),
                    )
                    Box(Modifier.width(2.dp).height(16.dp).background(Color(row.colorArgb)))
                    Spacer(Modifier.width(5.dp))
                    Text(
                        row.name,
                        style = style(13, FontWeight.SemiBold, FmkWearColors.white),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    Spacer(Modifier.width(4.dp))
                    Text(row.time, style = digits(11, FontWeight.Normal))
                }
            }
            if (!shown.isLive && next != null) {
                item {
                    Row(Modifier.fillMaxWidth().padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text("다음", style = style(10, FontWeight.Bold, FmkWearColors.dim))
                        Spacer(Modifier.width(4.dp))
                        Text(
                            "${fmkShortSessionName(next)} ${next.date} ${next.time}",
                            style = style(11),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f),
                        )
                        Text(fmkDdayLabel(next.startMs, nowMs), style = digits(11, FontWeight.Bold, FmkWearColors.white))
                    }
                }
            }
        } else {
            item { PageTitle(if (loading) "라이브 불러오는 중" else "라이브 · 결과") }
            if (next != null) {
                item { NextSessionCard(payload, next, nowMs) }
            }
            item {
                Text(
                    "세션 시작 5분 전부터 라이브 순위가, 끝나면 결과 Top 3 가 표시됩니다.",
                    style = style(10, color = FmkWearColors.ghost),
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }
    }
}

@Composable
private fun NextSessionCard(payload: FmkPayload, row: FmkSessionRow, nowMs: Long) {
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(FmkWearColors.card).padding(8.dp)
    ) {
        Text("다음 세션", style = style(10, FontWeight.Bold, FmkWearColors.dim))
        Text(
            "${payload.scheduleGpFlag} ${payload.scheduleGpName}".trim(),
            style = style(13, FontWeight.Bold, FmkWearColors.white),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(row.name, style = style(12, FontWeight.SemiBold), maxLines = 1, modifier = Modifier.weight(1f))
            Text(fmkDdayLabel(row.startMs, nowMs), style = digits(15, FontWeight.Bold, FmkWearColors.white))
        }
        Text("${row.date} ${row.time} ${payload.zoneLabel}", style = digits(11, FontWeight.Normal, FmkWearColors.dim))
    }
}

// ── 순위 ──
@Composable
private fun StandingsPage(store: FmkStore) {
    var showTeams by remember { mutableStateOf(false) }
    val rows = remember(store, showTeams) { FmkPayload.standings(store, if (showTeams) "stTeam" else "stDriver") }
    PageColumn {
        // 둥근 화면 맨 위는 폭이 좁다 — 짧은 제목을 먼저 두어 토글이 잘리지 않게 내린다.
        item { PageTitle("순위") }
        item {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Toggle("드라이버", !showTeams, Modifier.weight(1f)) { showTeams = false }
                Toggle("팀", showTeams, Modifier.weight(1f)) { showTeams = true }
            }
        }
        if (rows.isEmpty()) {
            item { Text("순위 데이터 없음", style = style(12, color = FmkWearColors.dim)) }
        }
        items(rows.size) { index ->
            val row = rows[index]
            Row(Modifier.fillMaxWidth().padding(vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    "${row.position}",
                    style = digits(13, FontWeight.Bold, FmkWearColors.dim),
                    modifier = Modifier.width(16.dp),
                    textAlign = TextAlign.End,
                )
                Spacer(Modifier.width(5.dp))
                Box(Modifier.width(2.dp).height(16.dp).background(Color(row.teamColorArgb)))
                Spacer(Modifier.width(5.dp))
                Text(
                    row.name,
                    style = style(13, FontWeight.SemiBold, FmkWearColors.white),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                if (row.changeLabel.isNotEmpty()) {
                    Text(row.changeLabel, style = style(9, FontWeight.Bold, Color(row.changeColorArgb)))
                    Spacer(Modifier.width(3.dp))
                }
                Text(row.points, style = digits(12))
            }
        }
        item {
            Text(
                "Top 5 · 전체 순위는 휴대폰 앱에서",
                style = style(10, color = FmkWearColors.ghost),
                modifier = Modifier.fillMaxWidth(),
                textAlign = TextAlign.Center,
            )
        }
    }
}

@Composable
private fun Toggle(title: String, selected: Boolean, modifier: Modifier, onClick: () -> Unit) {
    Text(
        title,
        style = style(12, FontWeight.Bold, if (selected) Color.Black else FmkWearColors.dim),
        textAlign = TextAlign.Center,
        modifier = modifier.clip(RoundedCornerShape(8.dp))
            .background(if (selected) FmkWearColors.white else FmkWearColors.card)
            .clickable(onClick = onClick)
            .padding(vertical = 6.dp),
    )
}

// ── MY PICKS ──
@Composable
private fun MyPicksPage(store: FmkStore) {
    val driver = remember(store) { FmkPayload.myDriver(store) }
    val team = remember(store) { FmkPayload.myTeam(store) }
    PageColumn {
        item { PageTitle("MY PICKS") }
        item {
            PickCard(
                title = "MY DRIVER",
                ready = driver.ready,
                name = if (driver.isSet) driver.code else "미설정",
                sub = if (driver.isSet) driver.nameEn else "휴대폰 앱 설정에서 선택",
                position = driver.position,
                points = driver.points,
                gap = driver.gap,
                change = driver.changeLabel,
                changeColor = driver.changeColorArgb,
                color = driver.colorArgb,
            )
        }
        item {
            PickCard(
                title = "MY TEAM",
                ready = team.ready,
                name = if (team.isSet) team.teamEn else "미설정",
                sub = if (team.isSet) team.drivers.joinToString(" · ") { "${it.code} P${it.position}" }
                else "휴대폰 앱 설정에서 선택",
                position = team.position,
                points = team.points,
                gap = team.gap,
                change = team.changeLabel,
                changeColor = team.changeColorArgb,
                color = team.colorArgb,
            )
        }
    }
}

@Composable
private fun PickCard(
    title: String, ready: Boolean, name: String, sub: String, position: Int,
    points: String, gap: String, change: String, changeColor: Int, color: Int,
) {
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(FmkWearColors.card).padding(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // 팀 컬러는 맨 왼쪽 세로 줄 하나로만 쓴다(폰 위젯과 같은 원칙).
        Box(Modifier.width(3.dp).height(48.dp).background(if (ready) Color(color) else FmkWearColors.ghost))
        Spacer(Modifier.width(7.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = style(9, FontWeight.Bold, FmkWearColors.dim))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    name,
                    style = style(15, FontWeight.Bold, FmkWearColors.white),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
                if (ready) {
                    Spacer(Modifier.width(5.dp))
                    Text("P$position", style = digits(13, FontWeight.Bold))
                    if (change.isNotEmpty()) {
                        Spacer(Modifier.width(3.dp))
                        Text(change, style = style(9, FontWeight.Bold, Color(changeColor)))
                    }
                }
            }
            Text(sub, style = style(10, color = FmkWearColors.dim), maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (ready) {
                Text(
                    "$points PTS" + if (gap.isEmpty()) "" else " · $gap",
                    style = digits(10),
                    maxLines = 1,
                )
            }
        }
    }
}
