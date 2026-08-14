import InnerTube
import SwiftUI

// MARK: - Navigation

/// Everything the app can push. Detail screens are addressed by id and fetched
/// on appear, so a route stays valid across restarts and state restoration.
enum Route: Hashable {
    case album(String)
    case playlist(String)
    case artist(String)
    case browse(browseId: String, params: String?)
    case shelf(title: String, items: [YTItem])
}

extension YTItem {
    /// The route a tap opens, or `nil` for songs — those start playback
    /// instead of navigating.
    var route: Route? {
        switch self {
        case .song: nil
        case .album(let album): .album(album.browseId)
        case .artist(let artist): .artist(artist.id)
        case .playlist(let playlist): .playlist(playlist.id)
        }
    }
}

// MARK: - Artwork

struct Artwork: View {
    let url: String?
    var size: CGFloat = 56
    var circular = false

    var body: some View {
        AsyncImage(url: ImageURL.resized(url, size: Int(size * 3))) { phase in
            switch phase {
            case .success(let image):
                image.resizable().aspectRatio(contentMode: .fill)
            case .failure, .empty:
                placeholder
            @unknown default:
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.stroke(.white.opacity(0.08), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.18), radius: size / 12, y: size / 24)
    }

    private var placeholder: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            Image(systemName: circular ? "person.fill" : "music.note")
                .font(.system(size: size / 3))
                .foregroundStyle(.secondary)
        }
    }

    private var shape: AnyShape {
        circular
            ? AnyShape(Circle())
            : AnyShape(RoundedRectangle(cornerRadius: max(6, size / 12), style: .continuous))
    }
}

// MARK: - Rows and cards

struct SongRow: View {
    let song: SongItem
    var showArtwork = true
    var trackNumber: Int?
    let onPlay: () -> Void

    @Environment(Player.self) private var player

    private var isCurrent: Bool { player.current?.id == song.id }

    var body: some View {
        Button(action: onPlay) {
            HStack(spacing: 12) {
                if let trackNumber, !showArtwork {
                    Text("\(trackNumber)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 26, alignment: .trailing)
                }
                if showArtwork {
                    Artwork(url: song.thumbnail, size: 52)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        if song.explicit {
                            Image(systemName: "e.square.fill")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Text(song.title)
                            .lineLimit(1)
                            .foregroundStyle(isCurrent ? Color.accentColor : .primary)
                    }
                    if !song.artistsText.isEmpty {
                        Text(song.artistsText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if isCurrent, player.isPlaying {
                    Image(systemName: "waveform")
                        .symbolEffect(.variableColor.iterative, isActive: true)
                        .foregroundStyle(Color.accentColor)
                } else if let duration = song.duration {
                    Text(duration.formattedDuration)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct ItemCard: View {
    let item: YTItem
    var width: CGFloat = 160
    let onPlay: (SongItem) -> Void

    var body: some View {
        Group {
            if let route = item.route {
                NavigationLink(value: route) { content }
            } else if let song = item.songItem {
                Button { onPlay(song) } label: { content }
            } else {
                content
            }
        }
        .buttonStyle(.plain)
    }

    private var content: some View {
        VStack(alignment: item.isCircularArtwork ? .center : .leading, spacing: 8) {
            Artwork(url: item.thumbnail, size: width, circular: item.isCircularArtwork)
            VStack(alignment: item.isCircularArtwork ? .center : .leading, spacing: 2) {
                Text(item.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                    .multilineTextAlignment(item.isCircularArtwork ? .center : .leading)
                if let subtitle = item.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(width: width, alignment: item.isCircularArtwork ? .center : .leading)
        }
        .contentShape(.rect)
    }
}

/// One home-feed carousel. On iPad the cards get larger and the row scrolls
/// with snapping, which is what makes the wide layout feel deliberate rather
/// than stretched.
struct ShelfView: View {
    let section: HomePage.Section
    let onPlay: (SongItem) -> Void

    @Environment(\.horizontalSizeClass) private var sizeClass
    @AppStorage(PreferenceKeys.hideExplicit) private var hideExplicit = false
    @AppStorage(PreferenceKeys.hideVideoSongs) private var hideVideoSongs = false

    private var cardWidth: CGFloat { sizeClass == .regular ? 190 : 152 }

    private var items: [YTItem] {
        section.items.filterExplicit(hideExplicit).filterVideoSongs(hideVideoSongs)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    if let label = section.label {
                        Text(label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                    }
                    Text(section.title)
                        .font(.title3.weight(.semibold))
                }
                Spacer()
                if let endpoint = section.endpoint, let browseId = endpoint.browseId {
                    NavigationLink(value: Route.browse(browseId: browseId, params: endpoint.params)) {
                        Label("Alle", systemImage: "chevron.right")
                            .labelStyle(.titleOnly)
                            .font(.subheadline)
                    }
                }
            }
            .padding(.horizontal)

            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(items) { item in
                        ItemCard(item: item, width: cardWidth, onPlay: onPlay)
                    }
                }
                .padding(.horizontal)
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
        }
    }
}

// MARK: - Loading / error states

struct LoadingState: View {
    var body: some View {
        ProgressView()
            .controlSize(.large)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, 80)
    }
}

struct ErrorState: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Etwas ist schiefgelaufen", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Erneut versuchen", action: retry)
                .buttonStyle(.glassProminent)
        }
    }
}

// MARK: - Formatting

extension Int {
    var formattedDuration: String {
        let hours = self / 3600
        let minutes = (self % 3600) / 60
        let seconds = self % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%d:%02d", minutes, seconds)
    }
}

extension Double {
    var formattedDuration: String {
        guard isFinite, self >= 0 else { return "0:00" }
        return Int(self).formattedDuration
    }
}
