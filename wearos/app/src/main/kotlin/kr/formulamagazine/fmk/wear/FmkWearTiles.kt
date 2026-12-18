package kr.formulamagazine.fmk.wear

import android.content.Context
import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.DimensionBuilders.sp
import androidx.wear.protolayout.DimensionBuilders.wrap
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.LayoutElementBuilders.Box
import androidx.wear.protolayout.LayoutElementBuilders.Column
import androidx.wear.protolayout.LayoutElementBuilders.FontStyle
import androidx.wear.protolayout.LayoutElementBuilders.LayoutElement
import androidx.wear.protolayout.LayoutElementBuilders.Row
import androidx.wear.protolayout.LayoutElementBuilders.Spacer
import androidx.wear.protolayout.LayoutElementBuilders.Text
import androidx.wear.protolayout.ModifiersBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture

// 타일 2종 — 워치 페이스 옆으로 넘겨 보는 한 화면짜리 카드.
// 폰이 넘겨준 데이터만 그린다(네트워크 없음). 데이터가 바뀌면 FmkWearData.refreshSurfaces 가
// 다시 그리게 하고, 그와 별개로 30분마다 새로 그려 D-day·다음 세션이 넘어가게 한다.
//
// 타일은 Compose 가 아니라 ProtoLayout 이라 글자 폭을 재지 못한다 — 긴 글자는 한 줄 +
// 말줄임으로 두고, 좁은 자리엔 짧은 라벨(fmkShortSessionName, TLA)을 쓴다.

private const val RESOURCES_VERSION = "1"
private const val FRESHNESS_MS = 30 * 60_000L

private const val WHITE = 0xFFFAFAFA.toInt()
private const val TEXT = 0xFFD4D4D8.toInt()
private const val DIM = 0xFFA1A1AA.toInt()

private fun text(
    value: String,
    size: Float,
    color: Int = TEXT,
    weight: Int = LayoutElementBuilders.FONT_WEIGHT_NORMAL,
    maxLines: Int = 1,
): LayoutElement = Text.Builder()
    .setText(value)
    .setMaxLines(maxLines)
    .setOverflow(LayoutElementBuilders.TEXT_OVERFLOW_ELLIPSIZE_END)
    .setMultilineAlignment(LayoutElementBuilders.TEXT_ALIGN_CENTER)
    .setFontStyle(
        FontStyle.Builder().setSize(sp(size)).setWeight(weight).setColor(argb(color)).build()
    )
    .build()

private fun gap(height: Float): LayoutElement = Spacer.Builder().setHeight(dp(height)).build()

/** 타일 어디를 눌러도 워치 앱이 열린다. */
private fun openApp(context: Context): ModifiersBuilders.Clickable = ModifiersBuilders.Clickable.Builder()
    .setId("open")
    .setOnClick(
        ActionBuilders.LaunchAction.Builder()
            .setAndroidActivity(
                ActionBuilders.AndroidActivity.Builder()
                    .setPackageName(context.packageName)
                    .setClassName(MainActivity::class.java.name)
                    .build()
            )
            .build()
    )
    .build()

private fun tile(context: Context, content: LayoutElement): ListenableFuture<TileBuilders.Tile> {
    val root = Box.Builder()
        .setWidth(expand())
        .setHeight(expand())
        .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
        .setVerticalAlignment(LayoutElementBuilders.VERTICAL_ALIGN_CENTER)
        .setModifiers(
            ModifiersBuilders.Modifiers.Builder()
                .setClickable(openApp(context))
                // 둥근 화면 가장자리에서 글자가 잘리지 않게.
                .setPadding(ModifiersBuilders.Padding.Builder().setAll(dp(26f)).build())
                .build()
        )
        .addContent(content)
        .build()
    return Futures.immediateFuture(
        TileBuilders.Tile.Builder()
            .setResourcesVersion(RESOURCES_VERSION)
            .setFreshnessIntervalMillis(FRESHNESS_MS)
            .setTileTimeline(TimelineBuilders.Timeline.fromLayoutElement(root))
            .build()
    )
}

private fun emptyTile(context: Context) = tile(
    context,
    Column.Builder()
        .addContent(text("비아 포뮬러", 15f, WHITE, LayoutElementBuilders.FONT_WEIGHT_BOLD))
        .addContent(gap(4f))
        .addContent(text("휴대폰에서 앱을 한 번 열어 주세요", 12f, DIM, maxLines = 2))
        .build()
)

private val noResources: ListenableFuture<ResourceBuilders.Resources> =
    Futures.immediateFuture(ResourceBuilders.Resources.Builder().setVersion(RESOURCES_VERSION).build())

/** 일정 타일 — 다음 세션과 D-day. */
class FmkScheduleTileService : TileService() {
    override fun onTileRequest(requestParams: RequestBuilders.TileRequest): ListenableFuture<TileBuilders.Tile> {
        val now = System.currentTimeMillis()
        val payload = FmkWearData.payload(this, now)
        if (payload.isEmpty) return emptyTile(this)
        val next = payload.nextRow(now)
        val column = Column.Builder()
            .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
            .addContent(
                text(
                    "${payload.scheduleGpFlag} ${payload.scheduleGpName}".trim(),
                    13f, DIM, LayoutElementBuilders.FONT_WEIGHT_MEDIUM,
                )
            )
            .addContent(gap(2f))
        if (next == null) {
            column.addContent(text("다음 일정이 아직 없습니다", 13f, TEXT, maxLines = 2))
        } else {
            column
                .addContent(text(next.name, 15f, WHITE, LayoutElementBuilders.FONT_WEIGHT_BOLD))
                .addContent(text(fmkDdayLabel(next.startMs, now), 34f, WHITE, LayoutElementBuilders.FONT_WEIGHT_BOLD))
                .addContent(text("${next.date} ${next.time}", 14f, TEXT, LayoutElementBuilders.FONT_WEIGHT_MEDIUM))
                .addContent(text(payload.zoneLabel, 10f, DIM))
        }
        return tile(this, column.build())
    }

    override fun onTileResourcesRequest(
        requestParams: RequestBuilders.ResourcesRequest,
    ): ListenableFuture<ResourceBuilders.Resources> = noResources
}

/** 순위 타일 — 드라이버 Top 3 와 MY DRIVER. */
class FmkStandingsTileService : TileService() {
    override fun onTileRequest(requestParams: RequestBuilders.TileRequest): ListenableFuture<TileBuilders.Tile> {
        val store = FmkWearData.store(this)
        val rows = FmkPayload.standings(store, "stDriver").take(3)
        if (rows.isEmpty()) return emptyTile(this)
        val column = Column.Builder()
            .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
            .addContent(text("드라이버 순위", 12f, DIM, LayoutElementBuilders.FONT_WEIGHT_MEDIUM))
            .addContent(gap(4f))
        for (row in rows) column.addContent(standingRow(row.position, row.compactName, row.points, row.teamColorArgb))
        val mine = FmkPayload.myDriver(store)
        // MY DRIVER 가 Top 3 밖이면 한 줄 더 — 안에 있으면 같은 줄을 두 번 그리지 않는다.
        if (mine.ready && rows.none { it.position == mine.position }) {
            column.addContent(gap(3f))
            column.addContent(standingRow(mine.position, mine.code, mine.points, mine.colorArgb, label = "MY"))
        }
        return tile(this, column.build())
    }

    private fun standingRow(position: Int, name: String, points: String, color: Int, label: String? = null): LayoutElement =
        Row.Builder()
            .setWidth(wrap())
            .setVerticalAlignment(LayoutElementBuilders.VERTICAL_ALIGN_CENTER)
            .addContent(text(label ?: "P$position", 12f, DIM, LayoutElementBuilders.FONT_WEIGHT_BOLD))
            .addContent(Spacer.Builder().setWidth(dp(6f)).build())
            // 팀 컬러는 세로 줄 하나로만.
            .addContent(
                Box.Builder().setWidth(dp(2f)).setHeight(dp(14f))
                    .setModifiers(
                        ModifiersBuilders.Modifiers.Builder()
                            .setBackground(ModifiersBuilders.Background.Builder().setColor(argb(color)).build())
                            .build()
                    )
                    .build()
            )
            .addContent(Spacer.Builder().setWidth(dp(6f)).build())
            .addContent(text(name, 16f, WHITE, LayoutElementBuilders.FONT_WEIGHT_BOLD))
            .addContent(Spacer.Builder().setWidth(dp(8f)).build())
            .addContent(text(if (label == null) points else "P$position · $points", 13f, TEXT))
            .build()

    override fun onTileResourcesRequest(
        requestParams: RequestBuilders.ResourcesRequest,
    ): ListenableFuture<ResourceBuilders.Resources> = noResources
}
