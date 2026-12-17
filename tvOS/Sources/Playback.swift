import SwiftUI
import AVKit

struct Session: Identifiable {
    let id = UUID()
    let url: URL
    let episode: String?
    let start: Double
}
@MainActor final class Library: ObservableObject {
    @Published var feed: Catalog?
    @Published var session: Session?
    @Published var message: String?
    @Published var loading = false
    @Published var history: [String:Bookmark] = [:]
    private let service = Service()
    private let key = "go.resume.v1"
    init() {
        if let data = UserDefaults.standard.data(forKey:key),
           let stored = try? JSONDecoder().decode([String:Bookmark].self,from:data) {
            history = stored.filter { $0.value.usable(Date().timeIntervalSince1970) }
            save()
        }
    }
    func save() { UserDefaults.standard.set(try? JSONEncoder().encode(history),forKey:key) }
    func clear() { history.removeAll(); UserDefaults.standard.removeObject(forKey:key) }
    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do { feed = try await service.request("catalog.json") }
        catch { if !Task.isCancelled { message = "The lineup is unavailable. Check the connection or refresh the catalog." } }
    }
    func play(_ e:Episode, restart:Bool = false) {
        guard let url = secure(e.sources?.hls) else { return }
        if restart { history[e.id] = nil; save() }
        session = Session(url:url,episode:e.id,start:max(0,(history[e.id]?.seconds ?? 0)-5))
    }
    func record(_ id:String?, _ player:AVPlayer, finished:Bool = false) {
        guard let id else { return }
        let t = player.currentTime().seconds
        let length = player.currentItem?.duration.seconds ?? .nan
        if finished || (length.isFinite && length > 0 && t >= length-5) { history[id] = nil }
        else if t.isFinite && t >= 5 { history[id] = Bookmark(seconds:t,date:Date().timeIntervalSince1970) }
        else { return }
        save()
    }
}
struct Screen: UIViewControllerRepresentable {
    let player: AVPlayer
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let view = AVPlayerViewController()
        view.player = player
        return view
    }
    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}
}
struct Playback: View {
    @EnvironmentObject var library: Library
    let session: Session
    @State private var player: AVPlayer
    @State private var completed = false
    init(session:Session) {
        self.session = session
        _player = State(initialValue:AVPlayer(url:session.url))
    }
    var body: some View {
        Screen(player:player).ignoresSafeArea()
            .onAppear {
                if session.start > 0 { player.seek(to:CMTime(seconds:session.start,preferredTimescale:600)) }
                player.play()
            }
            .onReceive(NotificationCenter.default.publisher(for:.AVPlayerItemDidPlayToEndTime,object:player.currentItem)) { _ in
                completed = true
                library.session = nil
            }
            .task {
                while !Task.isCancelled {
                    if player.currentItem?.status == .failed || player.status == .failed {
                        library.session = nil
                        library.message = "Video unavailable. Try refreshing the lineup."
                        return
                    }
                    library.record(session.episode,player)
                    try? await Task.sleep(nanoseconds:5_000_000_000)
                }
            }
            .onDisappear {
                player.pause()
                library.record(session.episode,player,finished:completed)
            }
    }
}
