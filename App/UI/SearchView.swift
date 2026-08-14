import InnerTube
import SwiftUI

struct SearchView: View {
    @Environment(Player.self) private var player

    @State private var query = ""
    @State private var submittedQuery = ""
    @State private var filter: YouTube.SearchFilter?
    @State private var summaries: [SearchSummary] = []
    @State private var filtered: SearchResult?
    @State private var suggestions: [String] = []
    @State private var isLoading = false
    @State private var error: String?
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                if !submittedQuery.isEmpty {
                    filterRow
                }
                if isLoading {
                    LoadingState()
                } else if let error {
                    ErrorState(message: error) { search() }
                } else if let filtered {
                    resultList(filtered.items)
                } else if !summaries.isEmpty {
                    ForEach(summaries) { summary in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(summary.title)
                                .font(.title3.weight(.semibold))
                                .padding(.horizontal)
                            resultList(summary.items)
                        }
                    }
                } else if submittedQuery.isEmpty {
                    ContentUnavailableView(
                        "Suchen",
                        systemImage: "magnifyingglass",
                        description: Text("Songs, Alben, Künstler und Playlists aus YouTube Music.")
                    )
                    .padding(.top, 60)
                } else {
                    ContentUnavailableView.search(text: submittedQuery)
                        .padding(.top, 60)
                }
            }
            .padding(.vertical, 12)
        }
        .navigationTitle("Suche")
        .searchable(text: $query, prompt: "Songs, Alben, Künstler")
        .searchSuggestions {
            ForEach(suggestions, id: \.self) { suggestion in
                Text(suggestion).searchCompletion(suggestion)
            }
        }
        .onSubmit(of: .search) { search() }
        .onChange(of: query) { _, newValue in
            // Suggestions are debounced; the actual search only runs on submit,
            // as it costs a full InnerTube round trip per keystroke otherwise.
            guard !newValue.isEmpty else {
                suggestions = []
                return
            }
            searchTask?.cancel()
            searchTask = Task {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                suggestions = (try? await YouTube.shared.searchSuggestions(query: newValue).queries) ?? []
            }
        }
    }

    private var filterRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                filterChip(title: "Alle", value: nil)
                ForEach(YouTube.SearchFilter.all, id: \.params) { candidate in
                    filterChip(title: candidate.title, value: candidate)
                }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func filterChip(title: String, value: YouTube.SearchFilter?) -> some View {
        let button = Button {
            filter = value
            search()
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
        }
        if filter == value {
            button.buttonStyle(.glassProminent)
        } else {
            button.buttonStyle(.glass)
        }
    }

    @ViewBuilder
    private func resultList(_ items: [YTItem]) -> some View {
        LazyVStack(spacing: 4) {
            ForEach(items) { item in
                switch item {
                case .song(let song):
                    SongRow(song: song) {
                        player.play(song, in: items.compactMap(\.songItem))
                    }
                    .padding(.horizontal)
                default:
                    if let route = item.route {
                        NavigationLink(value: route) {
                            itemRow(item)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func itemRow(_ item: YTItem) -> some View {
        HStack(spacing: 12) {
            Artwork(url: item.thumbnail, size: 52, circular: item.isCircularArtwork)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).lineLimit(1)
                if let subtitle = item.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal)
        .contentShape(.rect)
    }

    private func search() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        submittedQuery = trimmed
        searchTask?.cancel()
        error = nil
        isLoading = true
        searchTask = Task {
            defer { isLoading = false }
            do {
                if let filter {
                    filtered = try await YouTube.shared.search(query: trimmed, filter: filter)
                    summaries = []
                } else {
                    summaries = try await YouTube.shared.searchSummary(query: trimmed)
                    filtered = nil
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
            }
        }
    }
}
