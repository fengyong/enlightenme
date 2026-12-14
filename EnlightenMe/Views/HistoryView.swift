import SwiftUI

struct HistoryView: View {
    @ObservedObject var viewModel: CandleViewModel
    @State private var pendingDelete: CandleSession?
    @State private var displayedMonth = CheckInCalendarView.currentMonthStart()

    var body: some View {
        List {
            Section {
                CheckInCalendarView(sessions: viewModel.sessions, displayedMonth: $displayedMonth)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            if viewModel.sessions.isEmpty {
                ContentUnavailableView("暂无记录", systemImage: "flame.slash",
                                       description: Text("点燃一次蜡烛后即可在此回放。"))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(viewModel.sessions) { session in
                    NavigationLink {
                        PlaybackView(session: session)
                    } label: {
                        sessionRow(session)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            pendingDelete = session
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.black.ignoresSafeArea())
        .navigationTitle("回放记录")
        .navigationBarTitleDisplayMode(.inline)
        // 离开烛火画面查看历史时暂停燃烧：避免燃烧录音与历史回放争用音频会话。
        .onAppear { viewModel.pauseIfBurning() }
        .confirmationDialog(
            "删除这条记录？",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { session in
            Button("删除", role: .destructive) {
                viewModel.deleteSession(id: session.id)
                pendingDelete = nil
            }
            Button("取消", role: .cancel) {
                pendingDelete = nil
            }
        } message: { session in
            Text("将删除 \(session.formattedDate) 的燃烧记录、录音及打卡媒体，且无法恢复。")
        }
    }

    private func sessionRow(_ session: CandleSession) -> some View {
        HStack(spacing: 12) {
            Image(systemName: session.checkin != nil ? "camera.fill" : "flame.fill")
                .font(.title3)
                .foregroundStyle(session.checkin != nil ? .blue : .orange)
            VStack(alignment: .leading, spacing: 4) {
                Text(session.formattedDate)
                Text("时长 \(session.formattedDuration)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if session.hasAudio {
                Image(systemName: "waveform")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
