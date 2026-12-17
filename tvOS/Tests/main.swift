import Foundation
let d = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let feed = try JSONDecoder().decode(Catalog.self, from:d)
precondition(feed.channels.count == 4 && feed.premieres.count == 4)
precondition(feed.matches("boss bite").count > 0)
precondition(feed.matches("not-a-real-episode").isEmpty)
precondition(secure("http://example.org") == nil && secure("https://name@site.com") == nil)
var json = try JSONSerialization.jsonObject(with:d) as! [String:Any]
var w = json["welcome"] as! [String:Any]
var slots = w["slots"] as! [[String:Any]]
slots[0]["display"] = "New trailer"
w["slots"] = Array(slots.prefix(2))
json["welcome"] = w
func read() throws -> Catalog { try JSONDecoder().decode(Catalog.self,from:JSONSerialization.data(withJSONObject: json)) }
let pair = try read()
precondition(pair.premieres.count == 2 && pair.premieres.first?.slot.display == "New trailer")
w["slots"] = [slots[0], slots[0], ["id":"missing"]]
json["welcome"] = w
let filtered = try read()
precondition(filtered.premieres.count == 1)
let b = Bookmark(seconds:60,date:1)
precondition(b.usable(31*86400) && !b.usable(46*86400))
print("PASS catalog, search, two and four premieres, override, duplicate and missing picks, HTTPS, and bookmark age")
