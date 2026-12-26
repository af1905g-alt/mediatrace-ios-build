package com.watchbridge.tile

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import androidx.wear.protolayout.DeviceParametersBuilders.DeviceParameters
import androidx.wear.protolayout.LayoutElementBuilders.LayoutElement
import androidx.wear.tiles.EventBuilders
import com.watchbridge.MainActivity
import com.watchbridge.R
import com.watchbridge.ble.BondManager
import com.watchbridge.ble.ConnectionStateMachine.State
import com.watchbridge.phone.PhoneBattery
import com.watchbridge.phone.PhoneLink
import com.watchbridge.service.PhoneSwitch
import com.watchbridge.service.UseAndroidActivity
import com.watchbridge.service.WatchBridgeService
import com.watchbridge.settings.SettingsManager

/** The iPhone with its battery around it, and a button to reconnect or to use an Android phone. */
class ConnectionTileService : GlanceTile() {
    companion object {
        fun requestUpdate(context: Context) = updateTile<ConnectionTileService>(context)
    }

    private class Status(
        val label: String, val detail: String, val color: Int, val button: String, val target: Class<out Activity>
    )

    override val icons = listOf(R.drawable.ic_phone, R.drawable.ic_flash)

    override fun content(device: DeviceParameters, tapped: String): LayoutElement {
        val status = currentStatus()
        // Turned off in Settings: only the connection
        val battery = if (SettingsManager(this).isPhoneInfoShown) {
            WatchBridgeService.connectionManager?.phoneBattery?.value
        } else null
        val color = when {
            battery == null -> status.color
            battery.isLow -> RED
            else -> GREEN
        }
        return ring(
            (battery?.level ?: 0) / 100f, color,
            column(
                icon(R.drawable.ic_phone, 28f),
                space(3f),
                if (battery != null) level(battery) else text(status.label, 19f, bold = true),
                text(if (battery != null) phoneName() else status.detail, 13f, GRAY, lines = 2),
                space(8f),
                capsule(status.button, if (battery != null) PLATTER else BLUE, open(status.target))
            ),
            open(MainActivity::class.java, "app")
        )
    }

    private fun level(battery: PhoneBattery): LayoutElement {
        val percent = text("${battery.level}%", 30f, bold = true)
        val status = battery.status ?: return percent
        return column(percent, row(icon(R.drawable.ic_flash, 13f, GREEN), space(2f), text(status, 13f, GREEN)))
    }

    /** It may have been plugged in since the iPhone last said something. */
    override fun onTileEnterEvent(requestParams: EventBuilders.TileEnterEvent) = PhoneLink.askBattery()

    /** As on the watch's Bluetooth, or what the phone calls itself. */
    @SuppressLint("MissingPermission")
    private fun phoneName(): String {
        // Paired devices can't be listed without the Bluetooth permission
        val bluetoothName = runCatching {
            BondManager(this).getBondedDevice()?.let { it.alias ?: it.name }
        }.getOrNull()?.trim()?.ifEmpty { null }
        return bluetoothName ?: WatchBridgeService.connectionManager?.phoneDeviceName?.value ?: "iPhone"
    }

    private fun currentStatus(): Status {
        if (PhoneSwitch.isAndroid(this)) return Status(
            "正在使用安卓", "iPhone 处于静音", GRAY, "使用 iPhone", ReconnectActivity::class.java
        )
        val state = WatchBridgeService.stateMachine?.state?.value
            ?: return Status("未运行", "启动它即可连接", RED, "开始", ReconnectActivity::class.java)
        return when (state) {
            State.READY -> Status("已连接", "iPhone", GREEN, "使用安卓", UseAndroidActivity::class.java)
            State.NOT_SHARING ->
                Status("无通知", "在 iPhone 上开启共享", ORANGE, "打开", MainActivity::class.java)
            State.CONNECTING, State.CONNECTED, State.RECONNECTING ->
                Status("连接中…", "发送到 iPhone", BLUE, "打开", MainActivity::class.java)
            State.WAITING_TO_RECONNECT ->
                Status("已断开", "即将重试", ORANGE, "重新连接", ReconnectActivity::class.java)
            State.BLUETOOTH_OFF -> Status("蓝牙已关闭", "开启它", RED, "打开", MainActivity::class.java)
            State.WAITING_FOR_PHONE ->
                Status("超出范围", "靠近时自动连接", ORANGE, "重新连接", ReconnectActivity::class.java)
            State.ADVERTISING -> Status("配对中…", "在 iPhone 上点按 Galaxios", BLUE, "打开", MainActivity::class.java)
            State.IDLE, State.DISCONNECTED ->
                Status("已断开", "无通知", RED, "重新连接", ReconnectActivity::class.java)
            State.FAILED -> Status("未配对", "配对你的 iPhone", RED, "打开", MainActivity::class.java)
        }
    }
}
