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
        let result = Discovery.rank(enriched, taste: taste, excluded: [records[2].key], recent: [records[3].key], freshArtists: true, genres: [], seed: 1)
        precondition(result.count == 9 && result.first?.id == extra.id && result.last?.id == records[3].id)
        precondition(!result.contains { taste.contains($0.album) || $0.album.key == records[2].key })
        let filtered = Discovery.rank(enriched, taste: taste, excluded: [], recent: [], freshArtists: false, genres: ["electro","rap"], seed: 1)
        precondition(filtered.count >= 2 && filtered.allSatisfy { ["electro","rap"].contains($0.album.genre.genreKey) })
        let feed = "<rss><channel><item><title><![CDATA[In Rainbows]]></title><link>https://pitchfork.com/reviews/albums/radiohead-in-rainbows/</link></item><item><title>Bloom</title><link>https://example.com/reviews/albums/beach-house-bloom/</link></item></channel></rss>"
        let articles = PressParser(.best).parse(Data(feed.utf8))
        precondition(articles.count == 1 && articles[0].matches(records[2]) && !articles[0].matches(records[0]))
        precondition(articles[0].review.score == nil && articles[0].review.weight > 0)
        precondition(Review(link: articles[0].review.link, kind: .review).weight == 0)
        print("PASS • artist discovery, taste, genres, exclusions, editions, review integrity, feed parsing")
    }
}
