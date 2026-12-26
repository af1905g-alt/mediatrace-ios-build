import SwiftUI

/// The note for someone who hasn't set up a watch yet. It shows once.
struct WelcomeView: View {
    let done: () -> Void

    static let seenKey = "welcomeSeen"
    private static let guide = URL(string: "https://github.com/sherifrahim/galaxios/blob/main/SETUP.md")!

    /// Never for someone whose watch is already here, also when they update from a version without this note.
    nonisolated static func isDue(seen: Bool, hasWatch: Bool) -> Bool { !seen && !hasWatch }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(spacing: 10) {
                    Image(systemName: "applewatch.radiowaves.left.and.right")
                        .font(.system(size: 54))
                        .foregroundStyle(.tint)
                    Text("欢迎使用 Galaxios")
                        .font(.largeTitle.bold())
                    Text("让手表与 iPhone 协同工作。")
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 44)

                step(
                    "没有安卓手机？", symbol: "sparkles", color: .orange,
                    "在手表欢迎界面试试：连点 Wear 图标约 5 次，然后长按 3～4 秒，即可跳到主界面。"
                )
                step(
                    "在手表上安装 Galaxios", symbol: "laptopcomputer", color: .blue,
                    "此步骤只需电脑操作一次，安装指南会带你完成。"
                )
                step(
                    "配对设备", symbol: "link", color: .green,
                    "在手表上的 Galaxios 中点按「连接」，然后在此 iPhone 的「设置 > 蓝牙」中点按 Galaxios。"
                )
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 14) {
                Button(action: done) {
                    Text("开始使用").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                Link("打开安装指南", destination: Self.guide)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 14)
            .background(.bar)
        }
    }

    private func step(_ title: String, symbol: String, color: Color, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(color)
                .frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
