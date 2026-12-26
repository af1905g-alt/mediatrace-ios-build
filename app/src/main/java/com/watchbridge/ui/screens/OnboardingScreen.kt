package com.watchbridge.ui.screens

import androidx.annotation.DrawableRes
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.wear.compose.material.Icon
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.Text
import com.watchbridge.R
import com.watchbridge.ui.components.CapsuleButton
import com.watchbridge.ui.components.Footnote
import com.watchbridge.ui.components.IconBadge
import com.watchbridge.ui.components.WatchList
import com.watchbridge.ui.theme.SystemColors

@Composable
fun OnboardingScreen(onComplete: () -> Unit) {
    WatchList(null, SystemColors.Blue) {
        item {
            Box(Modifier.padding(top = 4.dp)) { IconBadge(R.drawable.ic_galaxios, SystemColors.Blue, 52.dp) }
        }
        item { Text("欢迎使用\nGalaxios", style = MaterialTheme.typography.title2, textAlign = TextAlign.Center) }
        item { Footnote("让 iPhone 与 Galaxy Watch 协同工作。") }
        item { Feature(R.drawable.ic_notif_social, SystemColors.Green, "通知", "来电也在腕上") }
        item { Feature(R.drawable.ic_health, SystemColors.Pink, "健康", "同步到 Apple 健康") }
        item { Feature(R.drawable.ic_run, SystemColors.Orange, "运动记录", "含地图与分段") }
        item {
            Footnote("出现提示时允许蓝牙，然后配对：在 iPhone 蓝牙设置中此手表显示为 Galaxios。")
        }
        item {
            Footnote("没有安卓手机？重置后可尝试：在欢迎界面连点 Wear 图标约 5 次，然后长按 3～4 秒跳过手机配对。")
        }
        item { CapsuleButton("开始使用", onClick = onComplete) }
    }
}

@Composable
private fun Feature(@DrawableRes icon: Int, color: Color, title: String, detail: String) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(painterResource(icon), null, Modifier.size(26.dp), tint = color)
        Column(Modifier.padding(start = 12.dp)) {
            Text(title, style = MaterialTheme.typography.title3)
            Text(detail, style = MaterialTheme.typography.caption1, color = MaterialTheme.colors.onSurfaceVariant)
        }
    }
}
