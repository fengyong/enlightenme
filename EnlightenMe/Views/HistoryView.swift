import SwiftUI

struct HistoryView: View {
    @ObservedObject var viewModel: CandleViewModel

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            List {
                if viewModel.sessions.isEmpty {
                    ContentUnavailableView("暂无记录", systemImage: "flame.slash",
                                           description: Text("点燃一次蜡烛后即可在此回放。"))
                        .listRowBackground(Color.black)
                        .listRowSeparator(.hidden)
                } else {
                    ForEach(viewModel.sessions) { session in
                        NavigationLink {
                            PlaybackView(session: session)
                        } label: {
                            HStack {
                                Image(systemName: session.checkin != nil ? "camera.fill" : "flame.fill")
                                    .foregroundStyle(session.checkin != nil ? .blue : .orange)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(session.formattedDate)
                                        .font(.body)
                                        .foregroundStyle(.white.opacity(0.9))
                                    Text("时长 \(session.formattedDuration)")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.45))
                                }
                                Spacer()
                                if session.hasAudio {
                                    Image(systemName: "waveform")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.35))
                                }
                            }
                        }
                        .listRowBackground(Color.white.opacity(0.06))
                        .listRowSeparatorTint(Color.white.opacity(0.12))
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            viewModel.deleteSession(id: viewModel.sessions[index].id)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("回放记录")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}
