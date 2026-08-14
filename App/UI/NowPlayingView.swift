import InnerTube
import SwiftUI

/// The bar that lives in the tab view's bottom accessory slot. When the tab bar
/// minimises, the system collapses this into the bar itself — so the layout has
/// to work at two sizes, which `tabViewBottomAccessoryPlacement` reports.
struct MiniPlayer: View {
    @Environment(Player.self) private var player
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    let onExpand: () -> Void

    var body: some View {
        if let song = player.current {
            Group {
                if placement == .inline {
                    inlineBar(song)
                } else {
                    expandedBar(song)
                }
            }
            .contentShape(.rect)
            .onTapGesture(perform: onExpand)
        }
    }

    private func inlineBar(_ song: SongItem) -> some View {
        HStack(spacing: 8) {
            Text(song.title)
                .font(.subheadline)
                .lineLimit(1)
            Spacer(minLength: 4)
            playPauseButton
        }
        .padding(.horizontal, 12)
    }

    private func expandedBar(_ song: SongItem) -> some View {
        HStack(spacing: 12) {
            Artwork(url: song.thumbnail, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(song.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(song.artistsText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            playPauseButton
            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
            }
            .buttonStyle(.plain)
            .disabled(!player.hasNext)
        }
        .padding(.horizontal, 12)
    }

    private var playPauseButton: some View {
        Button {
            player.togglePlayPause()
        } label: {
            if player.isLoading {
                ProgressView()
            } else {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .buttonStyle(.plain)
        .frame(width: 28)
    }
}

struct NowPlayingView: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var isShowingQueue = false
    @State private var isShowingLyrics = false
    @State private var scrubValue: Double?

    var body: some View {
        ZStack {
            background
            if sizeClass == .regular {
                // iPad: artwork beside the controls instead of a tall stack,
                // so nothing is stranded in the middle of a 11" screen.
                HStack(spacing: 48) {
                    artwork
                    VStack(spacing: 28) {
                        Spacer()
                        trackInfo
                        progressSection
                        transportControls
                        secondaryControls
                        Spacer()
                    }
                    .frame(maxWidth: 460)
                }
                .padding(48)
            } else {
                VStack(spacing: 24) {
                    Spacer(minLength: 8)
                    artwork
                    trackInfo
                    progressSection
                    transportControls
                    secondaryControls
                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 24)
            }
        }
        .overlay(alignment: .top) { grabber }
        .sheet(isPresented: $isShowingQueue) { QueueView() }
        .sheet(isPresented: $isShowingLyrics) {
            if let song = player.current {
                LyricsView(song: song)
            }
        }
    }

    private var background: some View {
        ZStack {
            Rectangle().fill(.background)
            if let accent = player.artworkAccent {
                LinearGradient(
                    colors: [accent.opacity(0.85), accent.opacity(0.25), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .animation(.easeInOut(duration: 0.6), value: player.current?.id)
            }
        }
        .ignoresSafeArea()
    }

    private var grabber: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.headline)
                    .padding(10)
            }
            .buttonStyle(.glass)
            Spacer()
            Menu {
                if let song = player.current, let url = URL(string: song.shareLink) {
                    ShareLink(item: url) {
                        Label("Teilen", systemImage: "square.and.arrow.up")
                    }
                }
                Button {
                    isShowingLyrics = true
                } label: {
                    Label("Songtext", systemImage: "quote.bubble")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.headline)
                    .padding(10)
            }
            .buttonStyle(.glass)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }

    private var artwork: some View {
        Artwork(url: player.current?.thumbnail, size: sizeClass == .regular ? 420 : 320)
            .shadow(color: .black.opacity(0.35), radius: 30, y: 16)
            .scaleEffect(player.isPlaying ? 1 : 0.94)
            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: player.isPlaying)
    }

    private var trackInfo: some View {
        VStack(spacing: 6) {
            Text(player.current?.title ?? "")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .lineLimit(2)
            Text(player.current?.artistsText ?? "")
                .font(.headline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private var progressSection: some View {
        VStack(spacing: 4) {
            Slider(
                value: Binding(
                    get: { scrubValue ?? player.currentTime },
                    set: { scrubValue = $0 }
                ),
                in: 0...max(player.duration, 1),
                onEditingChanged: { editing in
                    // Committing on release avoids a seek storm while dragging.
                    if !editing, let value = scrubValue {
                        player.seek(to: value)
                        scrubValue = nil
                    }
                }
            )
            HStack {
                Text((scrubValue ?? player.currentTime).formattedDuration)
                Spacer()
                Text(player.duration.formattedDuration)
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    private var transportControls: some View {
        GlassEffectContainer(spacing: 20) {
            HStack(spacing: 28) {
                Button { player.previous() } label: {
                    Image(systemName: "backward.fill").font(.title2)
                }
                Button { player.togglePlayPause() } label: {
                    ZStack {
                        if player.isLoading {
                            ProgressView().controlSize(.large)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 34))
                                .contentTransition(.symbolEffect(.replace))
                        }
                    }
                    .frame(width: 72, height: 72)
                }
                .buttonStyle(.glassProminent)
                .clipShape(.circle)
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.title2)
                }
                .disabled(!player.hasNext)
            }
            .buttonStyle(.glass)
        }
    }

    private var secondaryControls: some View {
        HStack(spacing: 36) {
            Button { player.toggleShuffle() } label: {
                Image(systemName: "shuffle")
                    .symbolVariant(player.isShuffled ? .circle.fill : .none)
            }
            .tint(player.isShuffled ? .accentColor : .secondary)

            Button { isShowingLyrics = true } label: {
                Image(systemName: "quote.bubble")
            }
            .tint(.secondary)

            Button { isShowingQueue = true } label: {
                Image(systemName: "list.bullet")
            }
            .tint(.secondary)

            Button { player.cycleRepeatMode() } label: {
                Image(systemName: player.repeatMode.symbol)
                    .symbolVariant(player.repeatMode == .off ? .none : .circle.fill)
            }
            .tint(player.repeatMode == .off ? .secondary : .accentColor)
        }
        .font(.title3)
        .buttonStyle(.plain)
    }
}

struct QueueView: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(player.queue.enumerated()), id: \.element.id) { index, song in
                    SongRow(song: song, showArtwork: true) {
                        player.play(at: index)
                    }
                }
                .onDelete { player.remove(at: $0) }
                .onMove { player.move(from: $0, to: $1) }
            }
            .listStyle(.plain)
            .navigationTitle("Warteschlange")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
    }
}

struct LyricsView: View {
    let song: SongItem

    @Environment(\.dismiss) private var dismiss
    @State private var lyrics: String?
    @State private var isLoading = true
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    LoadingState()
                } else if let lyrics {
                    ScrollView {
                        Text(lyrics)
                            .font(.title3)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 640)
                            .padding(24)
                    }
                } else {
                    ContentUnavailableView(
                        "Kein Songtext",
                        systemImage: "quote.bubble",
                        description: Text(error ?? "Für diesen Titel ist kein Text hinterlegt.")
                    )
                }
            }
            .navigationTitle(song.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
        .task(id: song.id) {
            isLoading = true
            do {
                lyrics = try await YouTube.shared.lyrics(videoId: song.id)
            } catch {
                self.error = error.localizedDescription
            }
            isLoading = false
        }
    }
}
