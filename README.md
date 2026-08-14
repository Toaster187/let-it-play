# Let It Play

Ein Musikplayer für iPadOS/iOS 26, der wie [Convx](https://github.com/cosmictaserdev-creator/Convx)
komplett über ein YouTube-Music-Backend läuft. Alles — Startseite, Suche, Mediathek,
Wiedergabe — kommt aus der inoffiziellen InnerTube-API von YouTube Music; es gibt
keinen eigenen Server und keine lokale Musikbibliothek.

> Wie Convx steht dieses Projekt in keiner Verbindung zu YouTube oder Google.

## Aufbau

```
Packages/InnerTube/     Swift-Port von Convx' innertube-Modul (eigenständiges SPM-Paket)
  Sources/InnerTube/
    InnerTubeAPI.swift  HTTP-Schicht: Header, SAPISIDHASH-Signatur, Retry
    YouTube.swift       App-API: home/search/album/artist/playlist/library/next/player
    Models/             Codable-Modelle der Renderer-Bäume
    Pages/              Parser: Renderer → SongItem/AlbumItem/ArtistItem/PlaylistItem
  Tests/InnerTubeTests/ Unit-Tests für Parser und Stream-Auswahl
App/
  Core/AppSession.swift Angemeldete Sitzung (Cookie in der Keychain)
  Auth/LoginView.swift  Google-Login per WKWebView
  Player/Player.swift   AVPlayer, Warteschlange, Now Playing, Fernbedienung
  UI/                   SwiftUI-Oberfläche (Liquid Glass, iPad-Layouts)
project.yml             XcodeGen-Spezifikation
```

Die Trennung entspricht Convx: das InnerTube-Modul weiß nichts von UI oder
Persistenz und lässt sich isoliert testen.

## Bauen

Es gibt keine eingecheckte `.xcodeproj` — sie wird generiert:

```sh
brew install xcodegen
xcodegen generate
open LetItPlay.xcodeproj
```

Voraussetzungen: macOS mit Xcode 26 (iOS/iPadOS 26 SDK). Die Tests des
InnerTube-Pakets laufen auch ohne App-Target:

```sh
swift test --package-path Packages/InnerTube
```

## Anmeldung

YouTube Music hat keine öffentliche OAuth-Schnittstelle für diese Endpunkte.
Wie Convx wird deshalb in einem WebView die normale Google-Anmeldeseite geöffnet;
das entstehende Session-Cookie *ist* die Zugangsberechtigung. Aus dem WebView
werden drei Werte übernommen:

| Wert | Quelle | Speicherort |
| --- | --- | --- |
| Cookie (u. a. `SAPISID`) | `WKHTTPCookieStore` | Keychain |
| `VISITOR_DATA` | `window.yt.config_` | UserDefaults |
| `DATASYNC_ID` | `window.yt.config_` | UserDefaults |

Authentifizierte Anfragen tragen zusätzlich einen `SAPISIDHASH`-Header
(SHA-1 über `<Zeitstempel> <SAPISID> https://music.youtube.com`).

## Wiedergabe

`player`-Anfragen laufen über eine Client-Kette (`IPADOS` → `IOS` → `ANDROID_VR`
→ eingebetteter TV-Client). Diese Clients liefern unsignierte Stream-URLs, d. h.
das JavaScript-Signaturverfahren von YouTube muss nicht nachgebaut werden.
Ausgewählt wird der Audio-Stream mit der höchsten Bitrate, bevorzugt MP4/AAC,
weil `AVPlayer` den ohne Umweg über einen lokalen Proxy abspielt.

Enthalten: Hintergrundwiedergabe, Sperrbildschirm-/Kontrollzentrum-Steuerung,
Lautstärke-Normalisierung über `loudnessDb`, Vorabauflösung des nächsten Titels
(lückenloser Wechsel), endloses Radio über `next`-Continuations.

## Stand

**Fertig:** Login, Startseite mit Chips und Endlos-Scroll, Entdecken (Neue Alben,
Stimmungen & Genres), Suche mit Vorschlägen und Filtern, Mediathek (Playlists,
Songs, Alben, Künstler, Verlauf), Album-/Playlist-/Künstlerseiten, Warteschlange
mit Umsortieren, Now Playing mit Songtext, Einstellungen, Inhaltsfilter.

**Noch offen (bewusst für spätere Iterationen):** Downloads/Offline-Cache,
synchronisierte Karaoke-Lyrics, Playlists bearbeiten in der UI (die API-Aufrufe
existieren bereits in `YouTube.swift`), Equalizer, "Listen Together",
Discord Rich Presence, Kontowechsel bei mehreren YouTube-Kanälen.

## Lizenz

Convx steht unter GPL-3.0. Dieser Port übernimmt dessen API-Kenntnisse und
Modellstruktur; bei einer Veröffentlichung sollte die Lizenzfrage entsprechend
geklärt werden.
