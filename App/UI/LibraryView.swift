import InnerTube
import SwiftUI

struct LibraryView: View {
    @Environment(Player.self) private var player

    @State private var tab: YouTube.LibraryTab = .playlists
    @State private var page: LibraryPage?
    @State private var error: String?
    @State private var isLoading = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Picker("Bereich", selection: $tab) {
                    ForEach(YouTube.LibraryTab.allCases, id: \.self) { candidate in
                        Text(candidate.title).tag(candidate)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                if isLoading {
                    LoadingState()
                } else if let error {
                    ErrorState(message: error) { Task { await load() } }
                } else if let page {
                    if page.items.isEmpty {
                        ContentUnavailableView(
                            "Nichts gespeichert",
                            systemImage: "music.note.list",
                            description: Text("In \(tab.title) ist noch nichts in deiner Mediathek.")
                        )
                        .padding(.top, 60)
                    } else if tab == .songs || tab == .history {
                        songList(page.items.compactMap(\.songItem))
                    } else {
                        ItemGrid(items: page.items) { player.play($0) }
                    }
                }
            }
            .padding(.vertical, 12)
        }
        .navigationTitle("Mediathek")
        .refreshable { await load() }
        .task(id: tab) {
            // Drop the previous tab's items so the spinner shows instead of a
            // stale list while the new one loads.
            page = nil
            await load()
        }
    }

    private func songList(_ songs: [SongItem]) -> some View {
        LazyVStack(spacing: 4) {
            ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                SongRow(song: song) {
                    player.setQueue(songs, startingAt: index)
                }
                .padding(.horizontal)
            }
            if page?.continuation != nil {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                    .task { await loadMore() }
            }
        }
    }

    private func load() async {
        isLoading = page == nil
        error = nil
        defer { isLoading = false }
        do {
            page = try await YouTube.shared.library(tab)
        } catch {
            page = nil
            self.error = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard let continuation = page?.continuation else { return }
        guard let more = try? await YouTube.shared.libraryContinuation(continuation) else {
            page?.continuation = nil
            return
        }
        page?.items.append(contentsOf: more.items)
        page?.continuation = more.continuation
    }
}
