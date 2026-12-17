import SwiftUI
import UIKit

let gold = Color(red:1,green:0.81,blue:0.46)
let wine = Color(red:0.34,green:0.035,blue:0.07)
let canvas = LinearGradient(colors:[wine,Color(red:0.14,green:0.01,blue:0.03),.black],startPoint:.topLeading,endPoint:.bottomTrailing)

@main struct GoApp: App {
    @StateObject private var library = Library()
    var body: some Scene {
        WindowGroup {
            Home().environmentObject(library).preferredColorScheme(.dark)
        }
    }
}
struct Home: View {
    @EnvironmentObject var lib: Library
    @Environment(\.scenePhase) var phase
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:38) {
                    HStack(spacing:32) {
                        Image("goword").resizable().scaledToFit().frame(width:300).accessibilityLabel("B.O.S.S. CODE GO")
                        Spacer()
                        if let feed = lib.feed {
                            NavigationLink("Search") { Search(feed:feed) }
                        }
                        Button("Refresh") { Task { await lib.refresh() } }.disabled(lib.loading)
                        NavigationLink("Help & Privacy") { Help() }
                    }
                    if let feed = lib.feed {
                        WelcomePanel(feed:feed)
                        Text(feed.welcome?.rail ?? "Channels").font(.title2).bold().foregroundStyle(gold)
                        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:32),count:4),spacing:32) {
                            ForEach(feed.channels) { group in
                                NavigationLink {
                                    Episodes(title:group.name,items:group.visible)
                                } label: {
                                    Text(group.name).font(.headline).minimumScaleFactor(0.6).lineLimit(2)
                                        .frame(maxWidth:.infinity,minHeight:92)
                                        .overlay(RoundedRectangle(cornerRadius:14).stroke(gold,lineWidth:3))
                                }
                            }
                        }
                        HStack {
                            Image("company").resizable().scaledToFit().frame(width:48,height:48)
                            Text("Powered by B.O.S.S. CODE MEDIA").font(.caption2).foregroundStyle(gold)
                        }
                        if feed.episodes.isEmpty { Text("Our next premieres are coming soon.") }
                    } else if lib.loading { ProgressView("Loading channels") }
                    else { Text("Select Refresh to load the lineup.") }
                }.padding(.horizontal,74).padding(.vertical,45)
            }.background(canvas.ignoresSafeArea())
        }
        .task(id:phase) {
            guard phase == .active else { return }
            await lib.refresh()
        }
        .fullScreenCover(item:$lib.session) { item in Playback(session:item).environmentObject(lib) }
        .alert("B.O.S.S. CODE GO",isPresented:Binding(get:{ lib.message != nil },set:{ if !$0 { lib.message = nil } })) {
            Button("OK") { lib.message = nil }
        } message: { Text(lib.message ?? "") }
    }
}
struct WelcomePanel: View {
    let feed: Catalog
    var body: some View {
        let w = feed.welcome
        HStack(spacing:56) {
            VStack(alignment:.leading,spacing:22) {
                Text((w?.kicker ?? "Welcome to").uppercased()).tracking(5).font(.caption).foregroundStyle(gold)
                if (w?.headline ?? "B.O.S.S. CODE GO") == "B.O.S.S. CODE GO" {
                    Image("GOEmblem").resizable().scaledToFit().frame(height:240).accessibilityLabel("B.O.S.S. CODE GO")
                } else {
                    Text(w?.headline ?? "B.O.S.S. CODE GO").font(.system(size:64,weight:.heavy)).lineLimit(2).minimumScaleFactor(0.65)
                }
                Text(w?.intro ?? "Independent shows, artists and conversations.").font(.system(size:31)).lineSpacing(5)
                    .fixedSize(horizontal:false,vertical:true)
                Text((w?.motto ?? "Greatness is a decision.").uppercased()).font(.caption).bold().foregroundStyle(gold)
            }.frame(maxWidth:.infinity,alignment:.leading)
            if !feed.premieres.isEmpty {
                VStack(alignment:.leading,spacing:24) {
                    Text(w?.heading ?? "Premieres").font(.headline).foregroundStyle(gold)
                    LazyVGrid(columns:[GridItem(.fixed(416)), GridItem(.fixed(416))],spacing:30) {
                        ForEach(feed.premieres) { item in Tile(pick:item) }
                    }
                }.frame(width:888)
            }
        }
    }
}
struct Tile: View {
    @EnvironmentObject var lib: Library
    let pick: Pick
    var body: some View {
        Button { lib.play(pick.episode) } label: {
            ZStack(alignment:.bottomLeading) {
                wine
                if let url = secure(pick.episode.poster) ?? secure(pick.channel.hero) {
                    AsyncImage(url:url) { image in image.resizable().scaledToFill() } placeholder: { wine }
                        .frame(width:400,height:207).clipped()
                } else if let i = Int(pick.channel.id), (0...3).contains(i),
                          let path = Bundle.main.path(forResource:"go"+String(i),ofType:"jpg"),
                          let art = UIImage(contentsOfFile:path) {
                    Image(uiImage:art).resizable().scaledToFill().frame(width:800,height:420)
                        .frame(width:400,height:207,alignment:.trailing).clipped()
                }
                LinearGradient(colors:[.clear,.black.opacity(0.94)],startPoint:.top,endPoint:.bottom)
                VStack(alignment:.leading,spacing:5) {
                    Text((pick.slot.badge ?? pick.slot.label ?? "Featured").uppercased()).foregroundStyle(gold).font(.system(size:20,weight:.bold))
                    Text(pick.slot.display ?? pick.episode.title).font(.system(size:28,weight:.bold)).foregroundStyle(.white).lineLimit(2)
                }.padding(18)
            }.frame(width:400,height:207).clipped()
        }.buttonStyle(.card)
    }
}
struct Episodes: View {
    @EnvironmentObject var lib: Library
    let title: String
    let items: [Episode]
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:32) {
                Text(title).font(.title).bold().foregroundStyle(gold)
                if items.isEmpty { Text("No videos to show.") }
                ForEach(items) { ep in
                    HStack {
                        Button { lib.play(ep) } label: {
                            VStack(alignment:.leading,spacing:6) {
                                Text((lib.history[ep.id] == nil ? "Play  ·  " : "Resume  ·  ")+ep.title).bold()
                                Text(ep.description ?? "").font(.caption).lineLimit(2)
                            }.frame(maxWidth:.infinity,alignment:.leading)
                        }
                        if lib.history[ep.id] != nil { Button("Restart") { lib.play(ep,restart:true) } }
                    }
                }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(80)
        }.background(canvas.ignoresSafeArea())
    }
}
struct Search: View {
    let feed: Catalog
    @State private var query = ""
    var body: some View {
        VStack {
            TextField("Find a channel or episode",text:$query).padding(.horizontal,80)
            Episodes(title:"Search",items:feed.matches(query))
        }.background(canvas.ignoresSafeArea())
    }
}
struct Help: View {
    @EnvironmentObject var lib: Library
    @State private var cleared = false
    var body: some View {
        VStack(alignment:.leading,spacing:32) {
            Text("Help & Privacy").font(.title).bold().foregroundStyle(gold)
            Text("For support, captions or privacy requests, email greatness@bosscodemedia.com. Please leave private links and passwords out of your message.")
            Text("Use your remote to pause or seek. Select subtitles in the player when available. Use Back to return to the lineup.")
            Text("Search runs on this Apple TV. The app saves episode IDs, positions and dates locally for up to 45 days. Clearing history affects this device only.")
            Text("Streaming and hosting providers receive connection information, including your IP address and requested media, and may retain service logs. This app has no advertising SDK.")
            Text("gowatch.bosscodemedia.com/privacy.html    •    gowatch.bosscodemedia.com/terms.html").font(.caption).foregroundStyle(gold)
            Button(cleared ? "Viewing history cleared" : "Clear viewing history") { lib.clear(); cleared = true }
        }.padding(90).frame(maxWidth:.infinity,maxHeight:.infinity).background(canvas.ignoresSafeArea())
    }
}
