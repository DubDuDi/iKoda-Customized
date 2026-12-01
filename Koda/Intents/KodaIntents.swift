import AppIntents
import CoreSpotlight
import KodaCore

// Siri, Shortcuts, Spotlight and the Action button, on the iPhone and the Mac.
//
// These are the App Intents every Siri understands, through the App Shortcuts at the
// bottom ("Play Starboy in YouTube Music"). On iOS 27, `SiriSchemas.swift` adds the audio schemas
// the new Siri matches without set phrases. Both run inside the app; an audio intent
// starts it in the background when it isn't running.

// MARK: - Entities

/// A song the listener has: liked, played, in a playlist of theirs, or just found by a search.
struct SongEntity: AppEntity, IndexedEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Song", numericFormat: "\(placeholder: .int) songs")
    static let defaultQuery = SongEntityQuery()

    let id: String
    var title: String
    var artist: String
    var artworkURL: URL?

    init(_ song: Song) {
        id = song.id
        title = song.title
        artist = song.artistLine
        artworkURL = song.artwork?.url(pixels: 300)
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(artist)", image: artworkURL.map { .init(url: $0) },
                              synonyms: ["\(title) by \(artist)"])
    }

    var song: Song {
        Song(id: id, title: title, artistLine: artist, artwork: artworkURL.map { Artwork(url: $0) })
    }
}

struct SongEntityQuery: EntityStringQuery {
    @Dependency private var app: AppModel

    @MainActor
    func entities(for identifiers: [String]) async throws -> [SongEntity] {
        let known = IntentSongs.known(app)
        return identifiers.compactMap { id in known[id].map(SongEntity.init) }
    }

    /// The library first; anything else from YouTube Music, remembered so Siri can come back for it.
    @MainActor
    func entities(matching string: String) async throws -> [SongEntity] {
        let mine = IntentSongs.library(app).filter { $0.matches(string) }
        if !mine.isEmpty { return mine.prefix(10).map(SongEntity.init) }
        let found = try await app.music.search(string, filter: .songs).songs
        IntentSongs.remember(found)
        return found.prefix(10).map(SongEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [SongEntity] {
        IntentSongs.library(app).prefix(50).map(SongEntity.init)
    }
}

/// A playlist the listener made in Koda.
struct PlaylistEntity: AppEntity, IndexedEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Playlist", numericFormat: "\(placeholder: .int) playlists")
    static let defaultQuery = PlaylistEntityQuery()

    let id: UUID
    var name: String
    var count: Int

    init(_ playlist: UserPlaylist) {
        id = playlist.id
        name = playlist.name
        count = playlist.songs.count
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(count) songs", image: .init(systemName: "music.note.list"),
                              synonyms: ["\(name) playlist"])
    }
}

struct PlaylistEntityQuery: EntityStringQuery {
    @Dependency private var app: AppModel

    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [PlaylistEntity] {
        identifiers.compactMap { app.library.userPlaylist($0) }.map(PlaylistEntity.init)
    }

    @MainActor
    func entities(matching string: String) async throws -> [PlaylistEntity] {
        app.library.userPlaylists.filter { $0.name.localizedStandardContains(string) }.map(PlaylistEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [PlaylistEntity] {
        app.library.userPlaylists.map(PlaylistEntity.init)
    }
}

/// An album: one saved in the library, or any found on YouTube Music when Siri asks for it by name.
struct AlbumEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Album", numericFormat: "\(placeholder: .int) albums")
    static let defaultQuery = AlbumEntityQuery()

    let id: String
    var title: String
    var artist: String
    var artworkURL: URL?

    init(_ album: AlbumSummary) {
        id = album.id
        title = album.title
        artist = album.artistLine
        artworkURL = album.artwork?.url(pixels: 300)
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(artist)", image: artworkURL.map { .init(url: $0) },
                              synonyms: ["\(title) album", "\(artist) \(title)"])
    }
}

struct AlbumEntityQuery: EntityStringQuery {
    @Dependency private var app: AppModel

    @MainActor
    func entities(for identifiers: [String]) async throws -> [AlbumEntity] {
        let known = IntentCatalogue.albums(app)
        return identifiers.compactMap { id in known[id].map(AlbumEntity.init) }
    }

    /// The library first; anything else from YouTube Music, remembered so Siri can come back for it.
    @MainActor
    func entities(matching string: String) async throws -> [AlbumEntity] {
        let mine = app.library.albums.filter { $0.intentMatches(string) }
        if !mine.isEmpty { return mine.prefix(10).map(AlbumEntity.init) }
        let found = try await app.music.search(string, filter: .albums).albums
        IntentCatalogue.remember(albums: found)
        return found.prefix(10).map(AlbumEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [AlbumEntity] {
        app.library.albums.prefix(50).map(AlbumEntity.init)
    }
}

/// An artist: one in the library, or any found on YouTube Music when Siri asks for it by name.
struct ArtistEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Artist", numericFormat: "\(placeholder: .int) artists")
    static let defaultQuery = ArtistEntityQuery()

    /// The artist's `UC…` channel id.
    let id: String
    var name: String
    var artworkURL: URL?

    init(_ artist: ArtistSummary) {
        id = artist.id
        name = artist.name
        artworkURL = artist.artwork?.url(pixels: 300)
    }

    var displayRepresentation: DisplayRepresentation {
        let image = artworkURL.map { DisplayRepresentation.Image(url: $0) } ?? DisplayRepresentation.Image(systemName: "music.microphone")
        return DisplayRepresentation(title: "\(name)", image: image, synonyms: ["\(name) songs", "\(name) music"])
    }
}

struct ArtistEntityQuery: EntityStringQuery {
    @Dependency private var app: AppModel

    @MainActor
    func entities(for identifiers: [String]) async throws -> [ArtistEntity] {
        let known = IntentCatalogue.artists(app)
        return identifiers.compactMap { id in known[id].map(ArtistEntity.init) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [ArtistEntity] {
        let mine = app.library.artists.filter { $0.intentMatches(string) }
        if !mine.isEmpty { return mine.prefix(10).map(ArtistEntity.init) }
        let found = try await app.music.search(string, filter: .artists).artists
        IntentCatalogue.remember(artists: found)
        return found.prefix(10).map(ArtistEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [ArtistEntity] {
        app.library.artists.prefix(50).map(ArtistEntity.init)
    }
}

/// Albums and artists the library doesn't hold, remembered from a search so Siri can ask for them again.
@MainActor
enum IntentCatalogue {
    private static var foundAlbums: [String: AlbumSummary] = [:]
    private static var foundArtists: [String: ArtistSummary] = [:]

    static func albums(_ app: AppModel) -> [String: AlbumSummary] {
        var all = foundAlbums
        for album in app.library.albums { all[album.id] = album }
        return all
    }

    static func artists(_ app: AppModel) -> [String: ArtistSummary] {
        var all = foundArtists
        for artist in app.library.artists { all[artist.id] = artist }
        return all
    }

    static func remember(albums: [AlbumSummary]) {
        for album in albums.prefix(20) { foundAlbums[album.id] = album }
    }

    static func remember(artists: [ArtistSummary]) {
        for artist in artists.prefix(20) { foundArtists[artist.id] = artist }
    }
}

/// Where intents look songs up: the library, and songs a recent search turned up.
@MainActor
enum IntentSongs {
    private static var found: [String: Song] = [:]

    /// Liked, then recently played, then the listener's playlists; each song once.
    static func library(_ app: AppModel) -> [Song] {
        var seen = Set<String>()
        let all = app.library.liked + app.library.recent + app.library.userPlaylists.flatMap(\.songs)
        return all.filter { seen.insert($0.id).inserted }
    }

    static func known(_ app: AppModel) -> [String: Song] {
        var songs = found
        for song in library(app) { songs[song.id] = song }
        return songs
    }

    static func remember(_ songs: [Song]) {
        for song in songs.prefix(20) { found[song.id] = song }
    }
}

private extension Song {
    func matches(_ text: String) -> Bool {
        title.localizedStandardContains(text) || artistLine.localizedStandardContains(text)
            || "\(title) \(artistLine)".localizedStandardContains(text)
    }
}

private extension AlbumSummary {
    func intentMatches(_ text: String) -> Bool {
        title.localizedStandardContains(text) || "\(artistLine) \(title)".localizedStandardContains(text)
            || "\(title) \(artistLine)".localizedStandardContains(text)
    }
}

private extension ArtistSummary {
    func intentMatches(_ text: String) -> Bool { name.localizedStandardContains(text) }
}

// MARK: - Playing

struct PlaySongIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play Song"
    static let description = IntentDescription("Plays a song, followed by songs like it.", categoryName: "Playback")

    @Parameter(title: "Song", requestValueDialog: "Which song?")
    var song: SongEntity

    static var parameterSummary: some ParameterSummary { Summary("Play \(\.$song)") }

    @Dependency private var app: AppModel

    @MainActor
    func perform() async throws -> some IntentResult {
        let chosen = IntentSongs.known(app)[song.id] ?? song.song
        app.player.startRadio(from: chosen)
        return .result()
    }
}

struct PlayPlaylistIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play Playlist"
    static let description = IntentDescription("Plays one of the playlists you made in YouTube Music.", categoryName: "Playback")

    @Parameter(title: "Playlist", requestValueDialog: "Which playlist?")
    var playlist: PlaylistEntity

    @Parameter(title: "Shuffle", default: false)
    var shuffle: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Play \(\.$playlist)") { \.$shuffle }
    }

    @Dependency private var app: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let saved = app.library.userPlaylist(playlist.id), !saved.songs.isEmpty else {
            return .result(dialog: "That playlist is empty.")
        }
        app.player.play(saved.songs, startAt: shuffle ? Int.random(in: 0..<saved.songs.count) : 0, shuffled: shuffle)
        return .result(dialog: "Playing \(saved.name).")
    }
}

/// "Play something" for any words: the best match on YouTube Music, as Search would show it.
struct SearchAndPlayIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Search and Play"
    static let description = IntentDescription("Finds a song, album, artist or playlist on YouTube Music and plays it.",
                                               categoryName: "Playback", searchKeywords: ["play", "music", "search", "listen"])

    @Parameter(title: "What to Play", requestValueDialog: "What would you like to hear?")
    var query: String

    static var parameterSummary: some ParameterSummary { Summary("Play \(\.$query)") }

    @Dependency private var app: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let results = try await app.music.search(query)
        switch results.top {
        case .song(let song):
            app.player.startRadio(from: song)
            return .result(dialog: "Playing \(song.title) by \(song.artistLine).")
        case .album(let album):
            let songs = try await app.music.album(album.id).songs
            guard !songs.isEmpty else { break }
            app.player.play(songs)
            return .result(dialog: "Playing \(album.title).")
        case .playlist(let playlist):
            let songs = try await app.music.playlist(playlist.id).songs
            guard !songs.isEmpty else { break }
            app.player.play(songs)
            return .result(dialog: "Playing \(playlist.title).")
        case .artist(let artist):
            let page = try await app.music.artist(artist.id)
            guard let first = page.topSongs.first else { break }
            app.player.play(page.topSongs)
            return .result(dialog: "Playing \(page.artist.name.isEmpty ? first.artistLine : page.artist.name).")
        case nil:
            break
        }
        guard let song = results.songs.first ?? results.topSongs.first else {
            return .result(dialog: "YouTube Music couldn't find \(query).")
        }
        app.player.startRadio(from: song)
        return .result(dialog: "Playing \(song.title) by \(song.artistLine).")
    }
}

/// "Play the album …": every song of it, in order or shuffled.
struct PlayAlbumIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play Album"
    static let description = IntentDescription("Plays an album from your library or from YouTube Music.", categoryName: "Playback")

    @Parameter(title: "Album", requestValueDialog: "Which album?")
    var album: AlbumEntity

    @Parameter(title: "Shuffle", default: false)
    var shuffle: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Play \(\.$album)") { \.$shuffle }
    }

    @Dependency private var app: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let songs = try await app.music.album(album.id).songs
        guard !songs.isEmpty else { return .result(dialog: "YouTube Music has no songs for \(album.title).") }
        app.player.play(songs, startAt: shuffle ? Int.random(in: 0..<songs.count) : 0, shuffled: shuffle)
        return .result(dialog: "Playing \(album.title).")
    }
}

/// "Play songs by …": the artist's top songs, with autoplay carrying on after them.
struct PlayArtistIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play Artist"
    static let description = IntentDescription("Plays an artist's top songs.", categoryName: "Playback")

    @Parameter(title: "Artist", requestValueDialog: "Which artist?")
    var artist: ArtistEntity

    @Parameter(title: "Shuffle", default: false)
    var shuffle: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Play \(\.$artist)") { \.$shuffle }
    }

    @Dependency private var app: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let page = try await app.music.artist(artist.id)
        let songs = page.topSongs
        guard !songs.isEmpty else { return .result(dialog: "YouTube Music has no songs for \(artist.name).") }
        app.player.play(songs, startAt: shuffle ? Int.random(in: 0..<songs.count) : 0, shuffled: shuffle)
        return .result(dialog: "Playing \(artist.name).")
    }
}

struct StartRadioIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Start Radio"
    static let description = IntentDescription("Plays songs like the one playing now.", categoryName: "Playback")

    @Dependency private var app: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let song = app.player.current else { return .result(dialog: "Nothing is playing in YouTube Music.") }
        app.player.startRadio(from: song)
        return .result(dialog: "Playing songs like \(song.title).")
    }
}

// MARK: - Library

struct LikeCurrentSongIntent: AppIntent {
    static let title: LocalizedStringResource = "Like Current Song"
    static let description = IntentDescription("Adds the song playing now to your liked songs.", categoryName: "Library")

    @Dependency private var app: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let song = app.player.current else { return .result(dialog: "Nothing is playing in YouTube Music.") }
        if app.library.isLiked(song) { return .result(dialog: "\(song.title) is already in your liked songs.") }
        app.library.toggleLike(song)
        return .result(dialog: "Liked \(song.title).")
    }
}

// MARK: - Queue and playback

struct PlayNextIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play Next"
    static let description = IntentDescription("Plays a song right after the one playing now.", categoryName: "Playback")

    @Parameter(title: "Song", requestValueDialog: "Which song?")
    var song: SongEntity

    static var parameterSummary: some ParameterSummary { Summary("Play \(\.$song) next") }

    @Dependency private var app: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let chosen = IntentSongs.known(app)[song.id] ?? song.song
        app.player.playNext([chosen])
        return .result(dialog: "\(chosen.title) plays next.")
    }
}

struct AddToQueueIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Add to Queue"
    static let description = IntentDescription("Adds a song to the end of the queue.", categoryName: "Playback")

    @Parameter(title: "Song", requestValueDialog: "Which song?")
    var song: SongEntity

    static var parameterSummary: some ParameterSummary { Summary("Add \(\.$song) to the queue") }

    @Dependency private var app: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let chosen = IntentSongs.known(app)[song.id] ?? song.song
        app.player.addToQueue([chosen])
        return .result(dialog: "Added \(chosen.title) to the queue.")
    }
}

struct SetShuffleIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Shuffle"
    static let description = IntentDescription("Turns shuffle on or off for the queue.", categoryName: "Playback")

    @Parameter(title: "Shuffle", default: true)
    var shuffle: Bool

    static var parameterSummary: some ParameterSummary { Summary("Turn shuffle \(\.$shuffle)") }

    @Dependency private var app: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        app.player.setShuffle(shuffle)
        let message: IntentDialog = shuffle ? "Shuffle is on." : "Shuffle is off."
        return .result(dialog: message)
    }
}

struct WhatsPlayingIntent: AppIntent {
    static let title: LocalizedStringResource = "What's Playing"
    static let description = IntentDescription("Says which song is playing now.", categoryName: "Playback")

    @Dependency private var app: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let song = app.player.current else { return .result(dialog: "Nothing is playing in YouTube Music.") }
        return .result(dialog: "\(song.title) by \(song.artistLine).")
    }
}

struct UnlikeCurrentSongIntent: AppIntent {
    static let title: LocalizedStringResource = "Unlike Current Song"
    static let description = IntentDescription("Takes the song playing now out of your liked songs.", categoryName: "Library")

    @Dependency private var app: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let song = app.player.current else { return .result(dialog: "Nothing is playing in YouTube Music.") }
        if !app.library.isLiked(song) { return .result(dialog: "\(song.title) isn't in your liked songs.") }
        app.library.setLiked(song, false)
        return .result(dialog: "Removed \(song.title) from your liked songs.")
    }
}

struct AddCurrentSongToPlaylistIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Current Song to Playlist"
    static let description = IntentDescription("Adds the song playing now to one of your playlists.", categoryName: "Library")

    @Parameter(title: "Playlist", requestValueDialog: "Which playlist?")
    var playlist: PlaylistEntity

    static var parameterSummary: some ParameterSummary { Summary("Add current song to \(\.$playlist)") }

    @Dependency private var app: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let song = app.player.current else { return .result(dialog: "Nothing is playing in YouTube Music.") }
        _ = app.library.add([song], toPlaylist: playlist.id)
        return .result(dialog: "Added \(song.title) to \(playlist.name).")
    }
}

// MARK: - App Shortcuts

/// Phrases Siri knows without setup, and the actions Shortcuts and Spotlight show first. Apple allows
/// ten App Shortcuts per app. The spoken names are the app's display name, "YouTube Music";
/// `de.lproj/AppShortcuts.strings` holds the German phrases ("Spiele … auf YouTube Music") for each
/// English one below, keyed by the English text, so a phrase added or changed here is changed there too.
/// A song, album, artist or playlist not in the library is found on YouTube Music when Siri asks
/// "Which song?" (the entity queries search); the generic "Play something" asks for any words.
struct KodaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: PlaySongIntent(), phrases: [
            "Play \(\.$song) in \(.applicationName)",
            "Play \(\.$song) on \(.applicationName)",
            "Play the song \(\.$song) in \(.applicationName)",
            "Listen to \(\.$song) on \(.applicationName)",
        ], shortTitle: "Play Song", systemImageName: "music.note")
        AppShortcut(intent: PlayAlbumIntent(), phrases: [
            "Play the album \(\.$album) in \(.applicationName)",
            "Play the album \(\.$album) on \(.applicationName)",
            "Play \(\.$album) album in \(.applicationName)",
        ], shortTitle: "Play Album", systemImageName: "square.stack")
        AppShortcut(intent: PlayArtistIntent(), phrases: [
            "Play music by \(\.$artist) in \(.applicationName)",
            "Play songs by \(\.$artist) on \(.applicationName)",
            "Play the artist \(\.$artist) in \(.applicationName)",
            "Play \(\.$artist) music on \(.applicationName)",
        ], shortTitle: "Play Artist", systemImageName: "music.microphone")
        AppShortcut(intent: PlayPlaylistIntent(), phrases: [
            "Play the playlist \(\.$playlist) in \(.applicationName)",
            "Play my \(\.$playlist) playlist in \(.applicationName)",
            "Play the playlist \(\.$playlist) on \(.applicationName)",
        ], shortTitle: "Play Playlist", systemImageName: "music.note.list")
        AppShortcut(intent: PlayLikedSongsIntent(), phrases: [
            "Play my liked songs in \(.applicationName)",
            "Shuffle my liked songs in \(.applicationName)",
            "Play my favorites in \(.applicationName)",
        ], shortTitle: "Liked Songs", systemImageName: "heart.fill")
        AppShortcut(intent: SearchAndPlayIntent(), phrases: [
            "Play music in \(.applicationName)",
            "Play something in \(.applicationName)",
            "Search \(.applicationName)",
        ], shortTitle: "Search and Play", systemImageName: "magnifyingglass")
        AppShortcut(intent: StartRadioIntent(), phrases: [
            "Start a radio in \(.applicationName)",
            "Play more like this in \(.applicationName)",
        ], shortTitle: "Start Radio", systemImageName: "dot.radiowaves.left.and.right")
        AppShortcut(intent: LikeCurrentSongIntent(), phrases: [
            "Like this song in \(.applicationName)",
            "Love this song in \(.applicationName)",
        ], shortTitle: "Like Song", systemImageName: "heart")
        AppShortcut(intent: PlayNextIntent(), phrases: [
            "Play \(\.$song) next in \(.applicationName)",
            "Add \(\.$song) to the queue in \(.applicationName)",
        ], shortTitle: "Play Next", systemImageName: "text.line.first.and.arrowtriangle.forward")
        AppShortcut(intent: WhatsPlayingIntent(), phrases: [
            "What's playing in \(.applicationName)",
            "What song is this in \(.applicationName)",
        ], shortTitle: "What's Playing", systemImageName: "waveform")
    }
}

// MARK: - Spotlight

/// Puts liked songs and the listener's playlists in Spotlight, and tells Siri which song and
/// playlist names it can expect, whenever they change.
@MainActor
enum IntentsIndex {
    static func update(_ app: AppModel) {
        let songs = app.library.liked.prefix(500).map(SongEntity.init)
        let playlists = app.library.userPlaylists.map(PlaylistEntity.init)
        KodaShortcuts.updateAppShortcutParameters()
        Task.detached(priority: .utility) {
            let index = CSSearchableIndex.default()
            try? await index.deleteAppEntities(ofType: SongEntity.self)
            try? await index.indexAppEntities(Array(songs))
            try? await index.indexAppEntities(playlists)
        }
        #if canImport(MediaIntents) && os(iOS)
        if #available(iOS 27, *) { SchemaIndex.update(app) }
        #endif
    }
}
