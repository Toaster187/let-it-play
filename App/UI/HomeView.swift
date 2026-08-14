import InnerTube
import SwiftUI

struct HomeView: View {
    @Environment(Player.self) private var player
    @Environment(AppSession.self) private var session

    @State private var page: HomePage?
    @State private var error: String?
    @State private var selectedChip: HomePage.Chip?
    @State private var isLoadingMore = false
    @State private var isShowingSettings = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                if let page {
                    if !page.chips.isEmpty {
                        chipRow(page.chips)
                    }
                    ForEach(page.sections) { section in
                        ShelfView(section: section) { play($0, in: section) }
                    }
                    if page.continuation != nil {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                            .task { await loadMore() }
                    }
                } else if let error {
                    ErrorState(message: error) { Task { await load() } }
                } else {
                    LoadingState()
                }
            }
            .padding(.vertical, 12)
        }
        .navigationTitle("Start")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isShowingSettings = true
                } label: {
                    AccountAvatar(account: session.account)
                }
            }
        }
        .sheet(isPresented: $isShowingSettings) { SettingsView() }
        .refreshable { await load() }
        .task { if page == nil { await load() } }
    }

    private func chipRow(_ chips: [HomePage.Chip]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chipButton(title: "Alle", chip: nil)
                ForEach(chips) { chip in
                    chipButton(title: chip.title, chip: chip)
                }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func chipButton(title: String, chip: HomePage.Chip?) -> some View {
        let isSelected = selectedChip?.id == chip?.id
        let button = Button {
            selectedChip = chip
            Task { await load() }
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
        }
        if isSelected {
            button.buttonStyle(.glassProminent)
        } else {
            button.buttonStyle(.glass)
        }
    }

    private func play(_ song: SongItem, in section: HomePage.Section) {
        let songs = section.items.compactMap(\.songItem)
        player.play(song, in: songs)
    }

    private func load() async {
        error = nil
        do {
            page = try await YouTube.shared.home(params: selectedChip?.endpoint?.params)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard !isLoadingMore, let continuation = page?.continuation else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        guard let more = try? await YouTube.shared.home(continuation: continuation) else {
            page?.continuation = nil
            return
        }
        page?.sections.append(contentsOf: more.sections)
        page?.continuation = more.continuation
    }
}

struct AccountAvatar: View {
    let account: AccountInfo?

    var body: some View {
        AsyncImage(url: ImageURL.resized(account?.thumbnailURL, size: 96)) { image in
            image.resizable().aspectRatio(contentMode: .fill)
        } placeholder: {
            Image(systemName: "person.crop.circle.fill")
                .resizable()
                .foregroundStyle(.secondary)
        }
        .frame(width: 28, height: 28)
        .clipShape(.circle)
    }
}
