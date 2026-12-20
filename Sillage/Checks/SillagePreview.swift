import SwiftUI

@main
struct SillagePreview: App {
    @StateObject private var room: ListeningRoom
    init() {
        let model = ListeningRoom(defaults: UserDefaults(suiteName: "SillagePreview")!)
        let flags = CommandLine.arguments
        let sample = model.base
        if !flags.contains("--lancement"), sample.count > 6 {
            model.review(sample[1], stars: 5, note: "Les cordes sur Roads, au casque. À réécouter de nuit.", date: .now)
            model.review(sample[3], stars: 4, note: "Une basse qui accroche dès les premières mesures.", date: .now.addingTimeInterval(-86400))
            model.review(sample[4], stars: nil, note: "", date: .now.addingTimeInterval(-172800))
            model.pin("Massive Attack")
            model.mute("Artiste démo")
            if let album = model.guides.first?.albums.first {
                let demo = Suggestion(album: album, reason: "Après minuit · comme Portishead", rank: 100, reasons: ["Après minuit · comme Portishead", "Pitchfork · 9,3/10"])
                model.picks = [demo] + model.picks.filter { $0.album.id != album.id }
            }
            let studio = model.studio
            if studio.lists.isEmpty {
                let after = studio.draft(name:"Nuits de Bristol",rule:MixRule(artists:["Massive Attack","Tricky"],moods:["Nocturne"],count:20,cap:3),color:2)
                studio.save(after)
                let pop = studio.draft(name:"Synthés & lumières",rule:MixRule(moods:["Dansant","Solaire"],count:30,cap:2),color:4)
                studio.save(pop)
                let quiet = studio.draft(name:"Dimanche en douceur",rule:MixRule(moods:["Calme"],count:15,cap:1),color:3)
                studio.save(quiet.copyAsManual())
            }
            precondition(!studio.find("Radiohead").isEmpty)
            let reloaded = PlaylistStudio(folder: URL.applicationSupportDirectory.appendingPathComponent("PreviewStudio"))
            precondition(reloaded.lists.count >= 3 && reloaded.lists.contains { $0.smart && $0.name == "Nuits de Bristol" })
            if flags.contains("--explorer") || flags.contains("--melange") || flags.contains("--titres") { model.tab = 1 }
            if flags.contains("--playlists") || flags.contains("--intelligente") || flags.contains("--ecoute") { model.tab = 2 }
            if flags.contains("--intelligente") { studio.editing = studio.lists.first { $0.name == "Nuits de Bristol" } }
            if flags.contains("--ecoute") { studio.showing = studio.lists.first { $0.name == "Nuits de Bristol" } }
            if flags.contains("--univers") { model.tab = 3 }
            if flags.contains("--journal") { model.tab = 4 }
            if flags.contains("--avis") { model.pendingOpinion = sample[1] }
            if flags.contains("--detail") { model.detail = model.picks.first?.album }
            if flags.contains("--filtres") { model.filters = true }
            if flags.contains("--mixtape") { model.buildTape(3) }
        }
        _room = StateObject(wrappedValue: model)
    }
    var body: some Scene {
        WindowGroup {
            Group {
                if CommandLine.arguments.contains("--masques") {
                    NavigationStack { ManageArtists() }.preferredColorScheme(.dark).tint(.honey)
                } else { MusicRoot() }
            }.environmentObject(room).task {
                if CommandLine.arguments.contains("--lancement") { room.start() }
            }
        }
    }
}
