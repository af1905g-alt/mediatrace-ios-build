package com.watchbridge.ui.screens

import android.content.Intent
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material.Icon
import androidx.compose.ui.text.style.TextAlign
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.Text
import com.watchbridge.R
import com.watchbridge.ams.AmsMediaManager
import com.watchbridge.ble.BondManager
import com.watchbridge.ble.ConnectionStateMachine.State
import com.watchbridge.health.HealthStore
import com.watchbridge.health.HealthSummary
import com.watchbridge.phone.Agenda
import com.watchbridge.phone.PhoneBattery
import com.watchbridge.phone.PhoneLink
import com.watchbridge.phone.Weather
import com.watchbridge.service.PhoneSwitch
import com.watchbridge.service.WatchBridgeService
import com.watchbridge.service.switchToIphone
import com.watchbridge.ui.CameraRemoteActivity
import com.watchbridge.ui.FindPhoneActivity
import com.watchbridge.ui.GlanceActivity
import com.watchbridge.ui.WorkoutActivity
import com.watchbridge.ui.components.CapsuleButton
import com.watchbridge.ui.components.CircleButton
import com.watchbridge.ui.components.NavigationRow
import com.watchbridge.ui.components.Platter
import com.watchbridge.ui.components.Ring
import com.watchbridge.ui.components.Spinner
import com.watchbridge.ui.components.WatchList
import com.watchbridge.ui.theme.NumberStyle
import com.watchbridge.ui.theme.SystemColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.withContext

/**
 * Like the Smart Stack of an Apple Watch: the iPhone, round buttons for what it can do, and
 * cards that show the thing itself instead of only its name.
 */
@Composable
fun HomeScreen(
    onNavigateToPairing: () -> Unit,
    onNavigateToSettings: () -> Unit,
    onNavigateToMedia: () -> Unit,
    onNavigateToHealth: () -> Unit,
    onNavigateToPhone: () -> Unit,
    onNavigateToShare: () -> Unit,
    onReconnect: () -> Unit,
    onTurnOnBluetooth: () -> Unit,
    onNavigateTo: (String) -> Unit = {}
) {
    val context = LocalContext.current
    val hasHealthSensors = remember { com.watchbridge.phone.HealthSensors.isInstalled(context) }
    val phone by PhoneSwitch.current(context).collectAsState()
    val noMedia = remember { MutableStateFlow(AmsMediaManager.MediaState()) }
    val media by (WatchBridgeService.mediaManager?.state ?: noMedia).collectAsState()
    val notStarted = remember { MutableStateFlow(State.IDLE) }
    val state by (WatchBridgeService.stateMachine?.state ?: notStarted).collectAsState()
    val unknown = remember { MutableStateFlow<PhoneBattery?>(null) }
    val battery by (WatchBridgeService.connectionManager?.phoneBattery ?: unknown).collectAsState()
    val weather by PhoneLink.weather.collectAsState()
    val agenda by PhoneLink.agenda.collectAsState()
    val now = System.currentTimeMillis() / 1000
    val usingAndroid = phone == PhoneSwitch.Phone.ANDROID
    val store = remember { HealthStore.get(context) }
    val revision by store.revision.collectAsState()
    val health by produceState(HealthSummary(), revision) {
        value = withContext(Dispatchers.IO) { HealthSummary.read(store) }
    }
    val goal by PhoneLink.stepGoal.collectAsState()
    fun open(activity: Class<*>) = context.startActivity(Intent(context, activity))

    val status = statusOf(state, usingAndroid)
    WatchList(null, status.color) {
        item { PhoneHeader(status, battery.takeIf { state == State.READY }) }

        if (usingAndroid) {
            item { CapsuleButton("切换到 iPhone", icon = R.drawable.ic_swap) { switchToIphone(context) } }
        } else when (state) {
            State.BLUETOOTH_OFF -> item {
                CapsuleButton("开启蓝牙", icon = R.drawable.ic_bluetooth, onClick = onTurnOnBluetooth)
            }
            State.IDLE, State.FAILED -> item {
                // A phone paired before is reconnected directly; pairing is only for a first phone
                val paired = remember(state) { BondManager(context).hasPairedPhone() }
                CapsuleButton(
                    if (paired) "重新连接" else "配对 iPhone", icon = R.drawable.ic_bluetooth,
                    onClick = if (paired) onReconnect else onNavigateToPairing
                )
            }
            State.DISCONNECTED, State.WAITING_TO_RECONNECT, State.WAITING_FOR_PHONE -> item {
                CapsuleButton("重新连接", icon = R.drawable.ic_bluetooth, onClick = onReconnect)
            }
            State.NOT_SHARING -> item {
                Text(
                    "在 iPhone 的「设置 > 蓝牙」中，点按此手表旁的 ⓘ 并开启 " +
                        "共享系统通知。",
                    style = MaterialTheme.typography.caption2,
                    color = SystemColors.SecondaryLabel,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp)
                )
            }
            else -> Unit
        }

        if (!usingAndroid) item {
            Row(
                Modifier.fillMaxWidth().padding(vertical = 4.dp),
                horizontalArrangement = Arrangement.spacedBy(9.dp, Alignment.CenterHorizontally)
            ) {
                CircleButton(R.drawable.ic_find, "查找 iPhone", SystemColors.Green) {
                    open(FindPhoneActivity::class.java)
                }
                CircleButton(R.drawable.ic_camera, "相机") { open(CameraRemoteActivity::class.java) }
                CircleButton(R.drawable.ic_swap, "与安卓配合使用") {
                    PhoneSwitch.use(context, PhoneSwitch.Phone.ANDROID)
                }
            }
        }

        // Today's verse first: something to read at a glance, once a day
        if (!usingAndroid) item {
            val verse by PhoneLink.verse.collectAsState()
            verse?.let { VerseCard(it) { onNavigateTo("verse") } }
        }
        item { ActivityCard(health, goal, onNavigateToHealth) }
        item {
            Platter(
                brush = Brush.linearGradient(listOf(Color(0xFF1F5C2E), Color(0xFF12351B))),
                onClick = { open(WorkoutActivity::class.java) }
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(painterResource(R.drawable.ic_run), null, Modifier.size(30.dp), tint = SystemColors.Green)
                    Column(Modifier.padding(start = 10.dp)) {
                        Text("运动", style = MaterialTheme.typography.title3)
                        Detail("地图、配速、心率")
                    }
                }
            }
        }

        if (!usingAndroid) {
            item {
                val book = remember { com.watchbridge.classic.Phonebook.get(context) }
                val calls by book.calls.collectAsState()
                Platter(onClick = onNavigateToPhone) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(painterResource(R.drawable.ic_phone), null, Modifier.size(28.dp), tint = SystemColors.Green)
                        Column(Modifier.padding(start = 10.dp)) {
                            Text("电话", style = MaterialTheme.typography.title3)
                            val last = calls.firstOrNull()
                            Detail(if (last != null) last.name.ifBlank { last.number } else "联系人与通话")
                        }
                    }
                }
            }
            item {
                Platter(onClick = onNavigateToShare) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(painterResource(R.drawable.ic_swap), null, Modifier.size(28.dp), tint = SystemColors.Indigo)
                        Column(Modifier.padding(start = 10.dp)) {
                            Text("共享", style = MaterialTheme.typography.title3)
                            Detail("剪贴板与文件")
                        }
                    }
                }
            }
            item {
                Platter(onClick = { onNavigateTo("voice") }) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(painterResource(R.drawable.ic_mic), null, Modifier.size(28.dp), tint = SystemColors.Orange)
                        Column(Modifier.padding(start = 10.dp)) {
                            Text("语音", style = MaterialTheme.typography.title3)
                            Detail("提醒事项与备忘录")
                        }
                    }
                }
            }
            item {
                Platter(onClick = { onNavigateTo("shortcuts") }) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(painterResource(R.drawable.ic_shortcuts), null, Modifier.size(28.dp), tint = SystemColors.Indigo)
                        Column(Modifier.padding(start = 10.dp)) {
                            Text("快捷指令", style = MaterialTheme.typography.title3)
                            Detail("在 iPhone 上运行")
                        }
                    }
                }
            }
            // Samsung's health sensors, where Galaxios Health is installed (health/README.md)
            if (hasHealthSensors) item {
                Platter(onClick = { com.watchbridge.phone.HealthSensors.open(context) }) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(painterResource(R.drawable.ic_health), null, Modifier.size(28.dp), tint = SystemColors.Pink)
                        Column(Modifier.padding(start = 10.dp)) {
                            Text("测量", style = MaterialTheme.typography.title3)
                            Detail("心率、血氧、压力、体成分")
                        }
                    }
                }
            }
            item {
                WeatherCard(weather, now) { context.startActivity(GlanceActivity.intent(context, calendar = false)) }
            }
            item {
                AgendaCard(agenda, now) { context.startActivity(GlanceActivity.intent(context, calendar = true)) }
            }
        }
        item { MediaCard(media, onNavigateToMedia) }
        item { NavigationRow("设置", R.drawable.ic_settings, SystemColors.Gray, onClick = onNavigateToSettings) }
    }
}

private class Status(val text: String, val detail: String?, val color: Color, val busy: Boolean = false)

private fun statusOf(state: State, usingAndroid: Boolean): Status {
    if (usingAndroid) return Status(
        "正在使用安卓", if (state == State.READY) "iPhone 处于静音" else "iPhone 未连接", SystemColors.Gray
    )
    return when (state) {
        State.IDLE -> Status("未连接", null, SystemColors.Gray)
        State.ADVERTISING -> Status("可配对", null, SystemColors.Blue, busy = true)
        State.CONNECTING, State.CONNECTED, State.RECONNECTING ->
            Status("连接中…", null, SystemColors.Blue, busy = true)
        State.READY -> Status("iPhone", "已连接", SystemColors.Green)
        State.NOT_SHARING -> Status("无通知", "iPhone 未共享这些内容", SystemColors.Orange)
        State.DISCONNECTED -> Status("已断开", null, SystemColors.Red)
        State.WAITING_TO_RECONNECT -> Status("已断开", "即将重试", SystemColors.Orange)
        State.WAITING_FOR_PHONE -> Status("超出范围", "靠近时自动连接", SystemColors.Orange)
        State.BLUETOOTH_OFF -> Status("蓝牙已关闭", null, SystemColors.Red)
        State.FAILED -> Status("未配对", null, SystemColors.Red)
    }
}

/** The iPhone with its battery around it, like the Batteries widget of iOS. */
@Composable
private fun PhoneHeader(status: Status, battery: PhoneBattery?) {
    Column(Modifier.fillMaxWidth().padding(top = 2.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        val color = when {
            battery == null -> status.color
            battery.isLow -> SystemColors.Red
            else -> SystemColors.Green
        }
        Box(
            if (battery == null) Modifier
            else Modifier.clearAndSetSemantics { contentDescription = battery.description },
            contentAlignment = Alignment.TopCenter
        ) {
            Ring((battery?.level ?: 0) / 100f, color, Modifier.size(60.dp), 6.dp) {
                if (status.busy) Spinner(size = 26.dp)
                else Icon(painterResource(R.drawable.ic_phone), null, Modifier.size(28.dp), tint = Color.White)
            }
            // On the ring, with the ring cut away around it
            if (battery?.isCharging == true) Box(
                Modifier.offset(y = (-5).dp).size(17.dp).background(Color.Black, CircleShape),
                contentAlignment = Alignment.Center
            ) { Icon(painterResource(R.drawable.ic_flash), null, Modifier.size(16.dp), tint = color) }
        }
        if (battery == null) {
            Text(status.text, style = MaterialTheme.typography.title2, modifier = Modifier.padding(top = 6.dp))
            if (status.detail != null) Detail(status.detail)
        } else {
            Text("${battery.level}%", style = NumberStyle, modifier = Modifier.padding(top = 5.dp))
            Detail("${status.text} · ${battery.status ?: status.detail}")
        }
    }
}

@Composable
private fun Detail(text: String) = Text(
    text, style = MaterialTheme.typography.caption1, color = MaterialTheme.colors.onSurfaceVariant,
    maxLines = 1, overflow = TextOverflow.Ellipsis
)

@Composable
private fun ActivityCard(health: HealthSummary, goal: Int, onClick: () -> Unit) = Platter(onClick = onClick) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Ring(health.steps.toFloat() / goal, SystemColors.Pink, Modifier.size(50.dp), 8.dp) {
            Icon(painterResource(R.drawable.ic_steps), null, Modifier.size(16.dp), tint = SystemColors.Pink)
        }
        Column(Modifier.padding(start = 12.dp)) {
            Text("%,d".format(health.steps), style = NumberStyle.copy(fontSize = 21.sp), color = SystemColors.Pink)
            Detail("of %,d steps".format(goal))
            if (health.bpm != null) Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(painterResource(R.drawable.ic_health), null, Modifier.size(12.dp), tint = SystemColors.Red)
                Text(
                    "${health.bpm} BPM", style = MaterialTheme.typography.caption1,
                    modifier = Modifier.padding(start = 4.dp)
                )
            }
        }
    }
}

@Composable
private fun WeatherCard(weather: Weather?, now: Long, onClick: () -> Unit) {
    val current = weather?.now(now)
    Platter(brush = skyOf(current?.second), onClick = onClick) {
        if (weather == null || current == null) {
            Text("天气", style = MaterialTheme.typography.title3)
            Detail("在 iPhone 应用中开启")
        } else Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(
                    weather.place, style = MaterialTheme.typography.caption1.copy(fontWeight = FontWeight.SemiBold),
                    maxLines = 1, overflow = TextOverflow.Ellipsis
                )
                Text("${current.first}°", style = MaterialTheme.typography.display3)
            }
            Column(horizontalAlignment = Alignment.End) {
                Image(painterResource(current.second.icon), current.second.title, Modifier.size(24.dp))
                Text("↑${weather.high}° ↓${weather.low}°", style = MaterialTheme.typography.caption3)
            }
        }
    }
}

@Composable
private fun AgendaCard(agenda: Agenda?, now: Long, onClick: () -> Unit) = Platter(onClick = onClick) {
    val context = LocalContext.current
    val next = agenda?.next(now)
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier.size(width = 4.dp, height = 34.dp)
                .background(next?.let { Color(it.color) } ?: SystemColors.Red, CircleShape)
        )
        Column(Modifier.padding(start = 9.dp)) {
            Text(
                next?.title ?: if (agenda == null) "日历" else "无即将到来的日程",
                style = MaterialTheme.typography.title3, maxLines = 1, overflow = TextOverflow.Ellipsis
            )
            Detail(
                when {
                    next != null -> dayAndTime(context, next)
                    agenda == null -> "在 iPhone 应用中开启"
                    agenda.reminders.isEmpty() -> "也没有其他内容"
                    else -> "${agenda.reminders.size} 条提醒" + if (agenda.reminders.size == 1) "" else "s"
                }
            )
        }
    }
}

@Composable
private fun MediaCard(media: AmsMediaManager.MediaState, onClick: () -> Unit) = Platter(onClick = onClick) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier.size(38.dp).background(
                Brush.linearGradient(listOf(Color(0xFFFB5C74), Color(0xFFFA233B))), RoundedCornerShape(9.dp)
            ),
            contentAlignment = Alignment.Center
        ) { Icon(painterResource(R.drawable.ic_music_note), null, Modifier.size(20.dp), tint = Color.White) }
        Column(Modifier.padding(start = 10.dp)) {
            Text(
                media.title.ifEmpty { media.playerName.ifEmpty { "正在播放" } },
                style = MaterialTheme.typography.title3, maxLines = 1, overflow = TextOverflow.Ellipsis
            )
            Detail(media.artist.ifEmpty { if (media.hasPlayer) media.playerName else "未播放" })
        }
    }
}

/** Today's verse from the Quran, as the iPhone sends it each day. */
@Composable
private fun VerseCard(verse: com.watchbridge.phone.Verse, onClick: () -> Unit) {
    Platter(
        brush = Brush.linearGradient(listOf(Color(0xFF1C3B36), Color(0xFF0F2420))),
        onClick = onClick
    ) {
        Column {
            Text("今日经文", style = MaterialTheme.typography.caption1, color = SystemColors.Teal)
            Text(
                verse.english, style = MaterialTheme.typography.body2, maxLines = 3,
                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis, modifier = Modifier.padding(top = 2.dp)
            )
            Detail(verse.reference)
        }
    }
}
