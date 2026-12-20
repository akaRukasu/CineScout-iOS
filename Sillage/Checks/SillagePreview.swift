import SwiftUI

@main
struct SillagePreview: App {
    @StateObject private var room: ListeningRoom
    init() {
        let model = ListeningRoom(defaults: UserDefaults(suiteName: "SillagePreview")!)
        let sample = model.base
        if !CommandLine.arguments.contains("--lancement"), let album = sample.first {
            model.picks = sample.map { Suggestion(album: $0, reason: "Pitchfork  ·  " + ($0.review?.label ?? ""), rank: 1) }
            let flags = CommandLine.arguments
            if flags.contains("--artistes") {
                model.tab = 1
                model.find("Massive Attack", similar: true)
            }
            if flags.contains("--presse") { model.tab = 2 }
            if flags.contains("--detail") { model.detail = album }
            if flags.contains("--compte") { model.account = true }
        }
        _room = StateObject(wrappedValue: model)
    }
    var body: some Scene {
        WindowGroup {
            MusicRoot().environmentObject(room).task {
                if CommandLine.arguments.contains("--lancement") { room.start() }
            }
        }
    }
}
