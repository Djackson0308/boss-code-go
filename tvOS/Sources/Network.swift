import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
struct Service {
    let root: URL?
    init() {
        let text = Bundle.main.url(forResource:"Viewer",withExtension:"txt").flatMap { try? String(contentsOf:$0, encoding:.utf8) }
        root = secure(text?.trimmingCharacters(in:.whitespacesAndNewlines))
    }
    func request<T:Decodable>(_ path:String) async throws -> T {
        guard let root else { throw URLError(.badURL) }
        let request = URLRequest(url:root.appendingPathComponent(path),cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:12)
        let (data,response) = try await URLSession.shared.data(for:request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              response.url?.host == root.host, response.url?.scheme == "https" else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self,from:data)
    }
}
