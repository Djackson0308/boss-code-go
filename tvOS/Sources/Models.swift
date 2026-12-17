import Foundation

func secure(_ raw: String?) -> URL? {
    guard let raw, let u = URL(string: raw), u.scheme == "https",
          u.host != nil, u.user == nil, u.password == nil else { return nil }
    return u
}
struct Catalog: Decodable {
    let welcome: Welcome?
    let channels: [Channel]
    var episodes: [Episode] { channels.flatMap(\.visible) }
    var premieres: [Pick] {
        var seen = Set<String>()
        return (welcome?.slots ?? []).prefix(4).compactMap { slot in
            guard seen.insert(slot.id).inserted else { return nil }
            for ch in channels {
                if let ep = ch.visible.first(where: { $0.id == slot.id }) {
                    return Pick(channel: ch, episode: ep, slot: slot)
                }
            }
            return nil
        }
    }
    func matches(_ search: String) -> [Episode] {
        let terms = search.lowercased().split(whereSeparator: { $0.isWhitespace })
        return channels.flatMap { ch in
            ch.visible.filter { ep in
                let haystack = [ch.name, ep.title, ep.description ?? ""].joined(separator: " ").lowercased()
                return terms.allSatisfy { haystack.contains($0) }
            }
        }
    }
}
struct Welcome: Decodable {
    let intro, headline, kicker, motto, heading, rail: String?
    let slots: [Slot]?
}
struct Slot: Decodable {
    let id: String
    let display, badge, label: String?
}
struct Channel: Identifiable, Decodable {
    let id, name: String
    let hero, tagline: String?
    let episodes: [Episode]
    var visible: [Episode] { episodes.filter { $0.hidden != true && secure($0.sources?.hls) != nil } }
}
struct Episode: Identifiable, Decodable {
    struct Sources: Decodable { let hls: String? }
    let id, title: String
    let description, poster: String?
    let hidden: Bool?
    let sources: Sources?
}
struct Pick: Identifiable {
    let channel: Channel
    let episode: Episode
    let slot: Slot
    var id: String { episode.id }
}
struct Bookmark: Codable {
    let seconds, date: Double
    func usable(_ now: Double) -> Bool { seconds >= 5 && date <= now && now-date < 45*86400 }
}
