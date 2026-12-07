import SwiftUI

struct HistoryView: View {
    @ObservedObject var viewModel: CandleViewModel

    var body: some View {
        List {
            Section {
                CheckInCalendarView(sessions: viewModel.sessions)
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
                .onDelete { offsets in
                    for index in offsets {
                        viewModel.deleteSession(id: viewModel.sessions[index].id)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.black.ignoresSafeArea())
        .navigationTitle("回放记录")
        .navigationBarTitleDisplayMode(.inline)
    }
}
