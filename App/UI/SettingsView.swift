import InnerTube
import SwiftUI

struct SettingsView: View {
    @Environment(AppSession.self) private var session
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss

    @AppStorage(PreferenceKeys.hideExplicit) private var hideExplicit = false
    @AppStorage(PreferenceKeys.hideVideoSongs) private var hideVideoSongs = false

    @State private var isConfirmingSignOut = false

    var body: some View {
        NavigationStack {
            List {
                if let account = session.account {
                    Section {
                        HStack(spacing: 14) {
                            AsyncImage(url: ImageURL.resized(account.thumbnailURL, size: 160)) { image in
                                image.resizable().aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Image(systemName: "person.crop.circle.fill")
                                    .resizable()
                                    .foregroundStyle(.secondary)
                            }
                            .frame(width: 52, height: 52)
                            .clipShape(.circle)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(account.name).font(.headline)
                                if let handle = account.channelHandle ?? account.email {
                                    Text(handle)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Inhalte") {
                    Toggle("Explizite Titel ausblenden", isOn: $hideExplicit)
                    Toggle("Musikvideos ausblenden", isOn: $hideVideoSongs)
                }

                Section("Wiedergabe") {
                    LabeledContent("Titel in der Warteschlange", value: "\(player.queue.count)")
                    Button("Warteschlange leeren", role: .destructive) {
                        player.stop()
                    }
                    .disabled(player.queue.isEmpty)
                }

                Section {
                    Button("Abmelden", role: .destructive) {
                        isConfirmingSignOut = true
                    }
                } footer: {
                    Text("Let It Play steht in keiner Verbindung zu YouTube oder Google. "
                         + "Deine Anmeldedaten bleiben ausschließlich auf diesem Gerät.")
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .confirmationDialog(
                "Wirklich abmelden?",
                isPresented: $isConfirmingSignOut,
                titleVisibility: .visible
            ) {
                Button("Abmelden", role: .destructive) {
                    Task {
                        player.stop()
                        await session.signOut()
                        dismiss()
                    }
                }
            }
        }
    }
}

enum PreferenceKeys {
    static let hideExplicit = "hideExplicit"
    static let hideVideoSongs = "hideVideoSongs"
}
