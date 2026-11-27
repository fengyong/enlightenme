import SwiftUI

/// 燃烧时长设置。修改后写入本地默认值，下次点燃生效。
struct BurnSettingsView: View {
    @Binding var minutes: Int
    let isBurning: Bool

    @Environment(\.dismiss) private var dismiss

    private let options = [5, 10, 15, 20, 30, 45, 60, 90]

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
                        Text(isBurning
                             ? "正在燃烧中，修改将在下次点燃时生效。"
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
}
