package com.watchbridge.ui.screens

import android.annotation.SuppressLint
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.Context
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.wear.compose.foundation.lazy.items
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.Text
import com.watchbridge.R
import com.watchbridge.ble.BleAdvertiser
import com.watchbridge.ble.ConnectionStateMachine.State
import com.watchbridge.call.WatchCalls
import com.watchbridge.service.WatchBridgeService
import com.watchbridge.ui.components.CapsuleButton
import com.watchbridge.ui.components.Footnote
import com.watchbridge.ui.components.NavigationRow
import com.watchbridge.ui.components.Platter
import com.watchbridge.ui.components.SectionHeader
import com.watchbridge.ui.components.Spinner
import com.watchbridge.ui.components.WatchList
import com.watchbridge.ui.theme.SystemColors
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow

@SuppressLint("MissingPermission")
@Composable
fun PairingScreen(
    onStartAdvertising: () -> Unit,
    onDeviceSelected: (BluetoothDevice) -> Unit,
    onConnected: () -> Unit
) {
    val context = LocalContext.current
    val adapter = (context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter

    val notStarted = remember { MutableStateFlow(State.IDLE) }
    val state by (WatchBridgeService.stateMachine?.state ?: notStarted).collectAsState()
    val notAdvertising = remember { MutableStateFlow(BleAdvertiser.State.IDLE) }
    val advertiser by (WatchBridgeService.advertiser?.state ?: notAdvertising).collectAsState()
    val paired = adapter?.bondedDevices?.toList().orEmpty()

    // With "手表来电" on, pairing ends with one more step: making the watch the
    // phone's call audio. Often that link comes up with the pairing; this covers when it doesn't.
    var showCallStep by remember { mutableStateOf(false) }

    LaunchedEffect(state) {
        if (state == State.READY) {
            delay(500)
            if (WatchCalls.isEnabled(context)) showCallStep = true else onConnected()
        }
    }

    if (showCallStep) return WatchList("已配对", SystemColors.Green) {
        item {
            Platter {
                Text("通话还需一步设置", style = MaterialTheme.typography.title3)
                Text(
                    // The phone lists the watch once, under the name it was paired with
                    // ("Galaxios"); that one entry also carries the call audio
                    "在 iPhone 上打开「设置 → 蓝牙」。刚配对的手表（“Galaxios”或 " +
                        "“${adapter?.name ?: "此手表"}”）应显示「已连接」。若未显示，请点按它。",
                    style = MaterialTheme.typography.caption1, color = MaterialTheme.colors.onSurfaceVariant
                )
            }
        }
        item { CapsuleButton("完成", onClick = onConnected) }
    }

    WatchList("配对 iPhone", SystemColors.Blue) {
        when (state) {
            State.ADVERTISING -> {
                item { Spinner(Modifier.padding(vertical = 6.dp)) }
                item {
                    Platter {
                        Text("在 iPhone 上", style = MaterialTheme.typography.title3)
                        Text(
                            "1. 打开「设置」\n2. 点按「蓝牙」\n3. 点按 Galaxios",
                            style = MaterialTheme.typography.body2, color = MaterialTheme.colors.onSurfaceVariant
                        )
                    }
                }
                item {
                    CapsuleButton("取消", null) {
                        val machine = WatchBridgeService.stateMachine
                        WatchBridgeService.advertiser?.let { machine?.stopAdvertising(it) }
                    }
                }
            }
            State.CONNECTING, State.CONNECTED -> {
                item { Spinner(Modifier.padding(vertical = 10.dp)) }
                item { Text("连接中…", style = MaterialTheme.typography.title3) }
                item { Footnote("如 iPhone 提示，请点按「配对」") }
            }
            else -> {
                item { CapsuleButton("开始配对", onClick = onStartAdvertising) }
                item {
                    Footnote(
                        when {
                            state == State.BLUETOOTH_OFF -> "蓝牙已关闭，请先开启。"
                            advertiser == BleAdvertiser.State.FAILED ->
                                "无法进入可发现状态。请开关一次蓝牙后重试。"
                            else -> "让 iPhone 能发现此手表"
                        }
                    )
                }
            }
        }
        if (paired.isNotEmpty()) {
            item { SectionHeader("我的设备") }
            items(paired) { device ->
                NavigationRow(device.name ?: "iPhone", R.drawable.ic_phone, SystemColors.Gray) {
                    onDeviceSelected(adapter.getRemoteDevice(device.address))
                }
            }
        }
    }
}
