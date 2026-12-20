import Foundation

@main
enum Checks {
    static func main() throws {
        let records = Record.read(URL(fileURLWithPath: "Sillage/Anthologie.json"))
        precondition(records.count == 12 && Set(records.map(\.id)).count == 12)
        precondition(records.allSatisfy { $0.review?.score != nil && $0.art?.scheme == "https" && $0.url?.host == "music.apple.com" })
        let first = records[0]
        precondition(records.allSatisfy { $0.review?.readerLabel != nil })
        var feedback = first.review!
        let baseline = feedback.weight
        feedback.readerScore = 10
        precondition(feedback.weight > baseline)
        let many = feedback.weight
        feedback.readers = 1
        precondition(feedback.weight < many)
        let related = Discovery.editorial(from: "Massive Attack", records: records)
        precondition(related.contains { $0.artist == "Portishead" && $0.relatedTo == "Massive Attack" })
        precondition(!Discovery.editorial(from: first.artist, records: records).contains { $0.artist == first.artist })
        precondition(Discovery.editorial(from: "Inconnu", records: records).isEmpty)
        precondition("Björk".key == "bjork" && "R&B/Soul".genreKey == "soul")
        var taste = Taste()
        taste.listen(artist: first.artist, title: first.title + " (Deluxe Edition)", genre: first.genre, weight: 5)
        precondition(taste.contains(first))
        precondition("Bloom (Live)".albumKey != "Bloom".albumKey)
        taste.listen(artist: "Exemple", title: "Test", genre: "Électronique", weight: 50, id: records[1].id)
        precondition(taste.favorites.first == "Exemple" && taste.contains(records[1]))
        var extra = records.last!
        extra.relatedTo = "Exemple"
        extra.review = nil
        let enriched = Discovery.merge([extra] + records)
        precondition(enriched.count == records.count && enriched[0].review != nil && enriched[0].relatedTo != nil)
        let guides = SceneGuide.read(URL(fileURLWithPath: "Sillage/Scenes.json"))
        precondition(guides.count == 22 && guides.allSatisfy { $0.albums.count >= 3 })
        let map = ListeningMap(guides)
        precondition(guides.flatMap(\.links).allSatisfy { map.scenes[$0] != nil })
        let candidates = Discovery.merge(records + guides.flatMap(\.albums))
        precondition(candidates.count > 150 && candidates.allSatisfy { $0.url?.host == "music.apple.com" && $0.art?.scheme == "https" })
        var p = PersonalTaste(taste: taste, excluded: [records[2].key], recent: [records[3].key], seed: 1)
        let result = MixtapeEngine.rank(enriched, profile: p, map: map)
        precondition(result.count == 9 && result.last?.id == records[3].id)
        precondition(!result.contains { taste.contains($0.album) || $0.album.key == records[2].key })
        p.filter.genres = ["electro", "rap"]
        let filtered = MixtapeEngine.rank(candidates, profile: p, map: map)
        precondition(filtered.count >= 2 && filtered.allSatisfy { ["electro","rap"].contains($0.album.genre.genreKey) })
        let muted = ArtistBan(["Björk", "Tyler, The Creator","Massive Attack"])
        precondition(muted.matches("BJORK") && muted.matches("Tricky feat. Massive Attack") && !muted.matches("Björk Quartet"))
        precondition(muted.matches("Tyler, The Creator & Frank Ocean") && !muted.matches("Tyler"))
        var profile = PersonalTaste(ban: muted, pins: ["Portishead"], seed: 4)
        let safe = MixtapeEngine.rank(candidates, profile: profile, map: map, limit: 500)
        precondition(safe.allSatisfy { !muted.matches($0.album.artist) })
        precondition(Set(safe.map { $0.album.artist.key }).count == safe.count)
        profile = PersonalTaste(seed: 11)
        let before = MixtapeEngine.rank(candidates, profile: profile, map: map, limit: 500)
        let favorite = records[1]
        profile.journal = [ListeningEntry(album: favorite, date: .now, stars: 5, note: "Écoute test")]
        let after = MixtapeEngine.rank(candidates, profile: profile, map: map, limit: 500)
        func score(_ picks: [Suggestion]) -> Double { picks.first { $0.album.artist == "Massive Attack" }!.rank }
        precondition(score(after) > score(before) && !after.contains { $0.album.key == favorite.key })
        profile.journal[0].stars = 1
        let dislike = MixtapeEngine.rank(candidates, profile: profile, map: map, limit: 500)
        precondition(score(dislike) < score(before))
        let encoded = try JSONEncoder().encode(profile.journal)
        let restored = try JSONDecoder().decode([ListeningEntry].self, from: encoded)
        precondition(restored.first?.stars == 1 && restored.first?.note == "Écoute test")
        profile.filter = ListeningFilter(distance: .wide, moods: ["Nocturne"], newArtists: true, from: 1990, to: 2015)
        let narrow = MixtapeEngine.rank(candidates, profile: profile, map: map)
        precondition(!narrow.isEmpty && narrow.allSatisfy { (1990...2015).contains($0.album.year ?? 0) && map.tags[$0.album.artist.key]!.contains("Nocturne") })
        let sample = #"{"results":[{"wrapperType":"collection"},{"trackId":222,"trackName":"Titre","artistName":"Groupe","collectionId":12,"trackTimeMillis":152000},{"trackId":223,"trackName":"Sortie","artistName":"Groupe","collectionId":13}]}"#
        let cuts = try JSONDecoder().decode(TrackReply.self, from: Data(sample.utf8)).tracks("12")
        precondition(cuts.count == 1 && cuts.first?.duration == "2:32")
        print("PASS • \(candidates.count) albums, \(guides.count) scenes, bans, artist credits, star feedback, journal, track list, filters")
        let bank = MixLibrary(url: URL(fileURLWithPath: "Sillage/Titres.json"), records: candidates)
        precondition(bank.tracks.count == 2419 && bank.albumTracks.count == 182)
        var studio = StudioIndex(map: map, songs: bank.tracks)
        studio.update(profile: PersonalTaste(ban: ArtistBan(["Portishead"])), picks: before, hidden: [], known: [], more: [], local: [], neighbors: [])
        let localSearch = studio.find("Radiohead")
        precondition(localSearch.count >= 10 && localSearch.contains { $0.album == "In Rainbows" })
        precondition(studio.find("Radiohead Nude").contains { $0.title == "Nude" })
        precondition(studio.find("bjork", maximum: 3).count == 3 && studio.find("nonsense918master").isEmpty)
        precondition(studio.find("Radiohead") == localSearch)
        print("PASS • local Radiohead and Nude search, accents, pagination, repeatability")
        var rule = MixRule(artists: ["Massive Attack"], count: 25, cap: 2)
        let date = Date(timeIntervalSince1970: 1766000000)
        let mix = studio.mix(rule, at: date)
        precondition(mix.count >= 8 && mix.first?.albumArtist == "Massive Attack")
        precondition(!mix.contains { $0.albumArtist == "Portishead" })
        precondition(mix == studio.mix(rule, at: date) && mix != studio.mix(rule, at: date.addingTimeInterval(86400)))
        precondition(Dictionary(grouping: mix, by: \.albumArtist).values.allSatisfy { $0.count <= 2 })
        rule.includeNeighbors = false
        precondition(studio.mix(rule).allSatisfy { $0.albumArtist == "Massive Attack" })
        rule.artists = ["Portishead"]
        precondition(studio.mix(rule).isEmpty)
        rule = MixRule(genres: ["Électronique","Alternative"], moods: ["Nocturne"], start: 1990, end: 2020, clean: true, minutes: 25)
        let custom = studio.mix(rule)
        precondition(!custom.isEmpty && custom.allSatisfy { $0.explicit == false && (1990...2020).contains($0.year ?? 0) })
        precondition(custom.reduce(0) { $0 + $1.seconds } <= 1500)
        precondition(custom.allSatisfy { ["alternative","electro"].contains($0.genre.genreKey) })
        var manual = StudioList(name: "Écoute")
        manual.add(mix[0]); manual.add(mix[0])
        precondition(manual.tracks.count == 1)
        manual.linkedID = "known"
        let snapshot = manual.copyAsManual()
        precondition(snapshot.linkedID == nil && snapshot.id != manual.id)
        let stored = StudioList(name: "Ma radio", rule: rule, tracks: custom)
        let archive = try JSONEncoder().encode([manual, stored])
        let decoded = try JSONDecoder().decode([StudioList].self, from: archive)
        precondition(decoded == [manual, stored])
        let later = MixRule(source: .heart)
        precondition(studio.mix(later).isEmpty)
        studio.update(profile: PersonalTaste(journal: [ListeningEntry(album: first, date: date, stars: 5, note: "")]), picks: [], hidden: [], known: [], more: [], local: [], neighbors: [])
        let heart = studio.mix(later)
        precondition(!heart.isEmpty && heart.allSatisfy { $0.releaseKey == first.key })
        print("PASS • 2419 songs, artist and genre rules, exclusion, duration, explicit filter, deduplication, rotation, persistence, favorites")
        let feed = "<rss><channel><item><title><![CDATA[In Rainbows]]></title><link>https://pitchfork.com/reviews/albums/radiohead-in-rainbows/</link></item><item><title>Bloom</title><link>https://example.com/reviews/albums/beach-house-bloom/</link></item></channel></rss>"
        let articles = PressParser(.best).parse(Data(feed.utf8))
        precondition(articles.count == 1 && articles[0].matches(records[2]) && !articles[0].matches(records[0]))
        precondition(articles[0].review.score == nil && articles[0].review.weight > 0)
        precondition(Review(link: articles[0].review.link, kind: .review).weight == 0)
        print("PASS • artist discovery, taste, genres, exclusions, editions, review integrity, feed parsing")
    }
}
