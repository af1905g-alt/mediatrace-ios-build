package com.watchbridge.ui.screens

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.wear.compose.foundation.lazy.items
import androidx.wear.compose.material.Text
import com.watchbridge.R
import com.watchbridge.ancs.AncsConstants
import com.watchbridge.call.WatchCalls
import com.watchbridge.notification.AppNameResolver
import com.watchbridge.notification.NotificationIcons
import com.watchbridge.phone.PhoneLink
import com.watchbridge.phone.WatchCalendar
import com.watchbridge.phone.WatchContacts
import com.watchbridge.phone.WatchSettings
import kotlin.concurrent.thread
import com.watchbridge.settings.SettingsManager
import com.watchbridge.ui.components.Footnote
import com.watchbridge.ui.components.NavigationRow
import com.watchbridge.ui.components.SectionHeader
import com.watchbridge.ui.components.SwitchRow
import com.watchbridge.ui.components.WatchList
import com.watchbridge.ui.theme.SystemColors
import com.watchbridge.update.AppUpdater
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

/** The pages of Settings: short lists instead of one long one. */
private enum class Page(val title: String) { MAIN("设置"), NOTIFICATIONS("通知"), APPS("应用"), ALERTS("提醒") }

@Composable
fun SettingsScreen(settings: SettingsManager) {
    var page by rememberSaveable { mutableStateOf(Page.MAIN) }
    BackHandler(page != Page.MAIN) { page = if (page == Page.APPS) Page.NOTIFICATIONS else Page.MAIN }
    // Every page starts at its top
    key(page) {
        when (page) {
            Page.MAIN -> MainSettings(settings) { page = it }
            Page.NOTIFICATIONS -> NotificationSettings(settings) { page = Page.APPS }
            Page.APPS -> AppSettings(settings)
            Page.ALERTS -> AlertSettings(settings)
        }
    }
}

@Composable
private fun MainSettings(settings: SettingsManager, onOpen: (Page) -> Unit) {
    val callsOnWatch by settings.callsOnWatch.collectAsState()
    val showPhoneInfo by settings.showPhoneInfo.collectAsState()
    val context = LocalContext.current
    // Turning "手表来电" on needs the phone permissions first
    val callPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { results -> settings.setCallsOnWatch(results.values.all { it }) }
    // The iPhone's contacts and calendar in the watch's own apps
    var contactsOn by remember { mutableStateOf(WatchContacts.isOn(context)) }
    var calendarOn by remember { mutableStateOf(WatchCalendar.isOn(context)) }
    var hidesIcon by remember { mutableStateOf(WatchSettings.hidesDisconnectedIcon(context)) }
    val contactsLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { results ->
        contactsOn = results.values.all { it }
        if (contactsOn) thread { WatchContacts.setOn(context, true) }
    }
    val calendarLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { results ->
        calendarOn = results.values.all { it }
        if (calendarOn) {
            WatchCalendar.setOn(context, true)
            PhoneLink.refreshAgenda()
        }
    }
    val updateState by AppUpdater.state.collectAsState()
    var canInstall by remember { mutableStateOf(AppUpdater.canInstallUpdates(context)) }
    var showAdbHint by remember { mutableStateOf(false) }
    val openInstallSettings = {
        if (!AppUpdater.openInstallPermissionSettings(context)) showAdbHint = true
    }

    // Check once when Settings opens, so an available update shows up right away
    LaunchedEffect(Unit) {
        if (AppUpdater.state.value == AppUpdater.State.Idle) AppUpdater.checkForUpdate(context)
    }
    // Back from the system "安装未知应用" screen: refresh, and continue a waiting update
    LifecycleResumeEffect(Unit) {
        canInstall = AppUpdater.canInstallUpdates(context)
        val waiting = AppUpdater.state.value as? AppUpdater.State.NeedsInstallPermission
        if (waiting != null && canInstall) AppUpdater.downloadAndInstall(context, waiting.release)
        onPauseOrDispose { }
    }

    WatchList(Page.MAIN.title) {
        item {
            NavigationRow("通知", R.drawable.ic_notif_other, SystemColors.Red) { onOpen(Page.NOTIFICATIONS) }
        }
        item { NavigationRow("提醒", R.drawable.ic_flash, SystemColors.Orange) { onOpen(Page.ALERTS) } }
        item {
            SwitchRow(
                "手表来电", callsOnWatch && WatchCalls.hasPermissions(context),
                "当手表作为 iPhone 蓝牙音频设备时，可在手表上通话"
            ) { enable ->
                if (enable && !WatchCalls.hasPermissions(context)) callPermissionLauncher.launch(WatchCalls.PERMISSIONS)
                else settings.setCallsOnWatch(enable)
            }
        }
        if (callsOnWatch) item {
            Footnote("通话音频只需连接一次：在 iPhone「设置 → 蓝牙」中点按此手表")
        }
        item {
            SwitchRow("磁贴上的 iPhone", showPhoneInfo, "在连接磁贴上显示名称和电量") {
                settings.setShowPhoneInfo(it)
            }
        }
        if (WatchSettings.canWriteSecure(context)) item {
            SwitchRow("隐藏「无手机」图标", hidesIcon, "无需安卓手机，三星手表自身会显示") { on ->
                hidesIcon = on
                WatchSettings.setHidesDisconnectedIcon(context, on)
            }
        }
        item {
            SwitchRow("手表联系人", contactsOn, "将 iPhone 联系人同步到手表的「联系人」与「电话」") { on ->
                if (on && !WatchContacts.isAllowed(context)) contactsLauncher.launch(WatchContacts.permissions)
                else {
                    contactsOn = on
                    thread { WatchContacts.setOn(context, on) }
                }
            }
        }
        item {
            SwitchRow("手表日历", calendarOn, "将 iPhone 未来两周的日程同步到手表「日历」") { on ->
                if (on && !WatchCalendar.isAllowed(context)) calendarLauncher.launch(WatchCalendar.permissions)
                else {
                    calendarOn = on
                    thread { WatchCalendar.setOn(context, on) }
                    if (on) PhoneLink.refreshAgenda()
                }
            }
        }

        if (AppUpdater.ENABLED) {
            item { SectionHeader("软件更新") }
            item {
                UpdateRow(
                    updateState, remember { AppUpdater.installedVersion(context) },
                    onCheck = { AppUpdater.checkForUpdate(context) },
                    onInstall = { AppUpdater.downloadAndInstall(context, it) },
                    onAllowInstalls = openInstallSettings
                )
            }
            (updateState as? AppUpdater.State.Failed)?.let { failed -> item { Footnote(failed.message) } }
            if (!canInstall) item {
                NavigationRow(
                    "允许更新", R.drawable.ic_install_apps, SystemColors.Blue, "允许 Galaxios 安装应用",
                    onClick = openInstallSettings
                )
            }
            if (showAdbHint && !canInstall) item {
                Footnote(
                    "此手表没有对应界面，请先在电脑上允许一次：\n" +
                        AppUpdater.installPermissionAdbCommand(context)
                )
            }
        }
    }
}

@Composable
private fun AlertSettings(settings: SettingsManager) {
    val phoneBatteryAlert by settings.phoneBatteryAlert.collectAsState()
    val leftBehindAlert by settings.leftBehindAlert.collectAsState()
    WatchList(Page.ALERTS.title) {
        item {
            SwitchRow("iPhone 电量", phoneBatteryAlert, "电量低于 20% 时腕上轻震提醒") {
                settings.setPhoneBatteryAlert(it)
            }
        }
        item {
            SwitchRow("iPhone 遗落提醒", leftBehindAlert, "当 iPhone 超出连接范围时") {
                settings.setLeftBehindAlert(it)
            }
        }
        item {
            val context = androidx.compose.ui.platform.LocalContext.current
            var morning by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(com.watchbridge.phone.Morning.isOn(context)) }
            SwitchRow("晨间摘要", morning, "醒来时显示天气、首个日程、睡眠与每日经文") {
                com.watchbridge.phone.Morning.setOn(context, it)
                morning = it
            }
        }
    }
}

private val CATEGORIES = listOf(
    AncsConstants.CATEGORY_INCOMING_CALL to "来电",
    AncsConstants.CATEGORY_MISSED_CALL to "未接来电",
    AncsConstants.CATEGORY_VOICEMAIL to "语音信箱",
    AncsConstants.CATEGORY_SOCIAL to "社交",
    AncsConstants.CATEGORY_SCHEDULE to "日程",
    AncsConstants.CATEGORY_EMAIL to "邮件",
    AncsConstants.CATEGORY_NEWS to "新闻",
    AncsConstants.CATEGORY_HEALTH_AND_FITNESS to "健康与健身",
    AncsConstants.CATEGORY_BUSINESS_AND_FINANCE to "商务与财务",
    AncsConstants.CATEGORY_LOCATION to "位置",
    AncsConstants.CATEGORY_ENTERTAINMENT to "娱乐",
    AncsConstants.CATEGORY_OTHER to "其他"
)

@Composable
private fun NotificationSettings(settings: SettingsManager, onApps: () -> Unit) {
    val vibration by settings.vibrationEnabled.collectAsState()
    val respectDnd by settings.respectDnd.collectAsState()
    val showPreExisting by settings.showPreExisting.collectAsState()
    val showSilent by settings.showSilent.collectAsState()
    val muted by settings.mutedApps.collectAsState()
    val categories = settings.getAllCategoryFilters()
    WatchList(Page.NOTIFICATIONS.title) {
        item {
            NavigationRow(
                "应用", R.drawable.ic_install_apps, SystemColors.Blue,
                if (muted.isEmpty()) "全部开启" else "${muted.size} 个已静音", onApps
            )
        }
        item {
            SwitchRow("振动", vibration, "来电始终振动") { settings.setVibrationEnabled(it) }
        }
        item {
            SwitchRow("遵循勿扰模式", respectDnd, "仅来电响铃，其余通知静默等待") { settings.setRespectDnd(it) }
        }
        item {
            SwitchRow("显示静音通知", showSilent, "iPhone 上已静音；不振动") { settings.setShowSilent(it) }
        }
        item {
            SwitchRow("显示更早的通知", showPreExisting, "全部在 iPhone 上，不只是离开期间收到的") {
                settings.setShowPreExisting(it)
            }
        }
        item { SectionHeader("类别") }
        items(CATEGORIES) { (category, name) ->
            SwitchRow(name, categories[category] ?: true, icon = NotificationIcons.iconForCategory(category)) {
                settings.setCategoryEnabled(category, it)
            }
        }
    }
}

/** One switch per iPhone app that has sent something, as in the Watch app's "同步 iPhone 通知来源". */
@Composable
private fun AppSettings(settings: SettingsManager) {
    val context = LocalContext.current
    val muted by settings.mutedApps.collectAsState()
    val apps = remember { AppNameResolver.knownApps(context) }
    WatchList(Page.APPS.title) {
        if (apps.isEmpty()) item { Footnote("应用收到第一条通知后会出现在这里。") }
        items(apps) { (id, name) ->
            SwitchRow(name, id !in muted) { settings.setAppMuted(id, !it) }
        }
    }
}

@Composable
private fun UpdateRow(
    state: AppUpdater.State,
    installedVersion: String,
    onCheck: () -> Unit,
    onInstall: (AppUpdater.Release) -> Unit,
    onAllowInstalls: () -> Unit
) {
    // label, detail, and what tapping does (null = busy, not tappable)
    val (label, detail, onClick) = when (state) {
        AppUpdater.State.Idle -> Triple("检查更新", "版本 $installedVersion", onCheck)
        AppUpdater.State.Checking -> Triple("正在检查…", "版本 $installedVersion", null)
        is AppUpdater.State.UpToDate -> Triple("已是最新", "版本 $installedVersion", onCheck)
        is AppUpdater.State.Available -> Triple(
            "更新至 ${state.release.version}",
            "${formatMegabytes(state.release.apkSizeBytes)} · 点按安装",
            { onInstall(state.release) }
        )
        is AppUpdater.State.Downloading -> Triple(
            "正在下载 ${(state.progress * 100).roundToInt()}%", "版本 ${state.release.version}", null
        )
        AppUpdater.State.Installing -> Triple("安装中…", "在下个界面确认", null)
        is AppUpdater.State.NeedsInstallPermission ->
            Triple("允许更新", "随后更新将继续", onAllowInstalls)
        is AppUpdater.State.Failed -> Triple(
            "更新失败", "点按重试",
            state.release?.let { release -> { onInstall(release) } } ?: onCheck
        )
    }
    NavigationRow(
        label, R.drawable.ic_system_update,
        if (state is AppUpdater.State.Available) SystemColors.Green else SystemColors.Gray, detail
    ) { onClick?.invoke() }
}

private fun formatMegabytes(bytes: Long): String =
    if (bytes > 0) "%.1f MB".format(bytes / 1_048_576f) else "大小未知"
