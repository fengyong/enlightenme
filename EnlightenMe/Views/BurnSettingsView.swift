import SwiftUI

/// 燃烧设置。修改后写入本地默认值，下次点燃生效。
struct BurnSettingsView: View {
    @Binding var minutes: Int
    @Binding var palette: CandlePalette
    let isBurning: Bool

    @Environment(\.dismiss) private var dismiss

    private let options = [5, 10, 15, 20, 30, 45, 60, 90]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                Form {
                    Section {
                        Picker("时长", selection: $minutes) {
                            ForEach(options, id: \.self) { value in
                                Text("\(value) 分钟").tag(value)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                        .listRowBackground(Color.white.opacity(0.06))
                    } header: {
                        Text("燃烧时长")
                            .foregroundStyle(.white.opacity(0.45))
                    }

                    Section {
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(CandlePalette.all) { option in
                                swatch(option)
                            }
                        }
                        .padding(.vertical, 6)
                        .listRowBackground(Color.white.opacity(0.06))
                    } header: {
                        Text("蜡烛颜色")
                            .foregroundStyle(.white.opacity(0.45))
                    } footer: {
                        Text("只改变蜡体颜色，火焰与光晕保持真实的烛火暖色。")
                            .foregroundStyle(.white.opacity(0.45))
                    }

                    Section {
                        Text(isBurning
                             ? "正在燃烧中，时长修改将在下次点燃时生效；颜色随时可换。"
                             : "修改后会自动记住，下次打开 App 依然有效。")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.45))
                            .listRowBackground(Color.white.opacity(0.06))
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    /// 单个色卡：圆角方块填蜡体主色，选中时加白色描边与勾选标记。
    private func swatch(_ option: CandlePalette) -> some View {
        let selected = option.id == palette.id
        return Button {
            palette = option
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(colors: [option.bodyShade, option.bodyMid, option.bodyLight],
                                           startPoint: .leading, endPoint: .trailing)
                        )
                        .frame(height: 46)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(selected ? Color.white : Color.white.opacity(0.12),
                                              lineWidth: selected ? 2 : 1)
                        )
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.black.opacity(0.65))
                    }
                }
                Text(option.name)
                    .font(.caption2)
                    .foregroundStyle(selected ? Color.white : Color.white.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.name)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
