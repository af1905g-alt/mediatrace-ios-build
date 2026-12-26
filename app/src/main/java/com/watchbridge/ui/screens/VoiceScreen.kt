package com.watchbridge.ui.screens

import android.Manifest
import android.app.Activity
import android.app.RemoteInput
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.speech.RecognizerIntent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import com.watchbridge.R
import com.watchbridge.phone.PhoneLink
import com.watchbridge.phone.VoiceMemo
import com.watchbridge.ui.components.CapsuleButton
import com.watchbridge.ui.components.Footnote
import com.watchbridge.ui.components.SectionHeader
import com.watchbridge.ui.components.WatchList
import com.watchbridge.ui.theme.SystemColors
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private const val WEAR_REMOTE_INPUT = "android.support.wearable.input.action.REMOTE_INPUT"
private const val WEAR_REMOTE_INPUTS = "android.support.wearable.input.extra.REMOTE_INPUTS"
private const val KEY_TEXT = "text"

/**
 * Speak to the iPhone: "提醒我明天 5 点给 Omar 打电话" lands in its Reminders, and
 * voice memos go to its Files. The microphone is on only while someone is talking to it.
 */
@Composable
fun VoiceScreen() {
    val context = LocalContext.current
    val connected by PhoneLink.connected.collectAsState()
    val answer by PhoneLink.reminderAnswer.collectAsState()
    val scope = rememberCoroutineScope()
    var status by remember { mutableStateOf<String?>(null) }
    val memo = remember { VoiceMemo(context) }
    var recording by remember { mutableStateOf(false) }
    var seconds by remember { mutableLongStateOf(0L) }

    DisposableEffect(Unit) { onDispose { memo.cancel() } }
    LaunchedEffect(Unit) { PhoneLink.clearReminderAnswer() }
    LaunchedEffect(recording) {
        while (recording) {
            seconds = (System.currentTimeMillis() - memo.startedAtMillis) / 1000
            delay(500)
        }
    }

    fun remind(text: String?) {
        val words = text?.trim().orEmpty()
        status = when {
            words.isEmpty() -> null
            PhoneLink.addReminder(words) -> "正在添加“$words”…"
            else -> "iPhone 应用未连接。"
        }
    }

    val keyboard = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        if (result.resultCode == Activity.RESULT_OK) {
            remind(result.data?.let { RemoteInput.getResultsFromIntent(it)?.getCharSequence(KEY_TEXT)?.toString() })
        }
    }
    val speech = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        if (result.resultCode == Activity.RESULT_OK) {
            remind(result.data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull())
        }
    }
    fun listen() {
        PhoneLink.clearReminderAnswer()
        // The watch's own input, with voice and keyboard, as for replies; plain dictation if it has none
        try {
            val input = RemoteInput.Builder(KEY_TEXT).setLabel("提醒我…").build()
            keyboard.launch(Intent(WEAR_REMOTE_INPUT).putExtra(WEAR_REMOTE_INPUTS, arrayOf(input)))
        } catch (_: ActivityNotFoundException) {
            speech.launch(
                Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    .putExtra(RecognizerIntent.EXTRA_PROMPT, "提醒我…")
            )
        }
    }

    fun record() {
        if (recording) {
            recording = false
            val done = memo.stop() ?: run {
                status = "未录制任何内容。"
                return
            }
            if (!connected) {
                status = "保存在手表的「音乐」中。靠近 iPhone 时可通过「共享」发送。"
                return
            }
            status = "正在发送到 iPhone…"
            scope.launch {
                status = if (PhoneLink.sendFile(done.name, VoiceMemo.TYPE, done.bytes)) {
                    "已发送，已存入 iPhone「文件」及手表「音乐」。"
                } else {
                    "保存在手表的「音乐」中。靠近 iPhone 时可通过「共享」发送。"
                }
            }
        } else {
            recording = memo.start()
            seconds = 0
            status = if (recording) null else "麦克风不可用。"
        }
    }
    val microphone = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) record() else status = "Galaxios 无法使用麦克风。"
    }

    WatchList("语音", SystemColors.Orange) {
        if (!connected) item { Footnote("在 iPhone 上打开 Galaxios 以建立连接。", SystemColors.Orange) }
        item { SectionHeader("提醒事项") }
        item { CapsuleButton("提醒我", icon = R.drawable.ic_mic, enabled = connected) { listen() } }
        val shown = answer ?: status?.takeUnless { recording }
        shown?.let { item { Footnote(it) } }
        item { Footnote("说出内容和时间，例如「提醒我明天 5 点给 Omar 打电话」。会发送到 iPhone「提醒事项」。") }

        item { SectionHeader("语音备忘录") }
        item {
            CapsuleButton(
                if (recording) "停止  %d:%02d".format(seconds / 60, seconds % 60) else "录制",
                color = SystemColors.Red, icon = if (recording) R.drawable.ic_pause else R.drawable.ic_mic
            ) {
                if (recording || ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
                    PackageManager.PERMISSION_GRANTED
                ) record() else microphone.launch(Manifest.permission.RECORD_AUDIO)
            }
        }
        item { Footnote("语音备忘录会存到 iPhone「文件」中的 Galaxios，并保留在手表「音乐」里。") }
    }
}
