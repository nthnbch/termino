import AppKit

struct ReleaseInfo {
    let version: String
    let appURL: URL
    let saverURL: URL?
    let notes: String
    let page: URL
}

struct UpdateError: LocalizedError {
    let errorDescription: String?
    init(_ m: String) { errorDescription = m }
}

/// Minimal self-updater: asks the GitHub Releases API for the latest version, downloads the zip,
/// swaps the app bundle once Termino has quit, and relaunches it. Only github.com is contacted.
final class Updater {
    static let repo = "nthnbch/termino"

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }
        let y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    /// Calls back with nil when already up to date.
    static func fetchLatest(_ done: @escaping (Result<ReleaseInfo?, Error>) -> Void) {
        var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(repo)/releases/latest")!)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Termino-Updater", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 15
        URLSession.shared.dataTask(with: req) { data, resp, err in
            if let err = err { return done(.failure(err)) }
            guard let data = data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String else {
                return done(.failure(UpdateError("Could not read the latest release from GitHub.")))
            }
            let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            guard isNewer(version, than: currentVersion) else { return done(.success(nil)) }
            let assets = json["assets"] as? [[String: Any]] ?? []
            func url(_ name: String) -> URL? {
                assets.first { $0["name"] as? String == name }.flatMap { ($0["browser_download_url"] as? String).flatMap(URL.init) }
            }
            guard let app = url("Termino-app.zip") else {
                return done(.failure(UpdateError("Release \(version) has no Termino-app.zip attached.")))
            }
            let page = (json["html_url"] as? String).flatMap(URL.init) ?? URL(string: "https://github.com/\(repo)/releases")!
            done(.success(ReleaseInfo(version: version, appURL: app, saverURL: url("Termino-saver.zip"),
                                      notes: json["body"] as? String ?? "", page: page)))
        }.resume()
    }

    private static func download(_ url: URL, unzipInto dir: URL, expecting name: String, _ done: @escaping (Result<URL, Error>) -> Void) {
        URLSession.shared.downloadTask(with: url) { tmp, _, err in
            guard let tmp = tmp else { return done(.failure(err ?? UpdateError("Download failed."))) }
            let zip = dir.appendingPathComponent(name + ".zip")
            do {
                try FileManager.default.moveItem(at: tmp, to: zip)
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                p.arguments = ["-x", "-k", zip.path, dir.path]
                try p.run(); p.waitUntilExit()
                let out = dir.appendingPathComponent(name)
                guard p.terminationStatus == 0, FileManager.default.fileExists(atPath: out.path) else {
                    return done(.failure(UpdateError("The downloaded archive is invalid.")))
                }
                done(.success(out))
            } catch { done(.failure(error)) }
        }.resume()
    }

    /// Downloads the release, then hands over to a small shell script that replaces the app after we quit.
    static func install(_ r: ReleaseInfo, done: @escaping (Error?) -> Void) {
        let dest = Bundle.main.bundlePath
        let parent = (dest as NSString).deletingLastPathComponent
        guard FileManager.default.isWritableFile(atPath: parent) else {
            return done(UpdateError("Termino can't write to \(parent). Update manually from the release page."))
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("termino-update-\(UUID().uuidString)")
        do { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) } catch { return done(error) }

        download(r.appURL, unzipInto: dir, expecting: "Termino.app") { res in
            switch res {
            case .failure(let e): done(e)
            case .success(let newApp):
                func finish(_ newSaver: URL?) {
                    let saverDest = NSHomeDirectory() + "/Library/Screen Savers/Termino.saver"
                    var script = """
                    #!/bin/sh
                    while kill -0 \(getpid()) 2>/dev/null; do sleep 0.2; done
                    mv "\(dest)" "\(dest).old" && cp -R "\(newApp.path)" "\(dest)" && rm -rf "\(dest).old" || { rm -rf "\(dest)"; mv "\(dest).old" "\(dest)"; }

                    """
                    if let s = newSaver, FileManager.default.fileExists(atPath: saverDest) {
                        script += "rm -rf \"\(saverDest)\" && cp -R \"\(s.path)\" \"\(saverDest)\"\n"
                    }
                    script += "xattr -dr com.apple.quarantine \"\(dest)\" 2>/dev/null\nopen \"\(dest)\"\nrm -rf \"\(dir.path)\"\n"
                    let path = dir.appendingPathComponent("update.sh")
                    do {
                        try script.write(to: path, atomically: true, encoding: .utf8)
                        let p = Process()
                        p.executableURL = URL(fileURLWithPath: "/bin/sh")
                        p.arguments = [path.path]
                        try p.run()
                        done(nil)
                    } catch { done(error) }
                }
                if let sURL = r.saverURL {
                    download(sURL, unzipInto: dir, expecting: "Termino.saver") { sres in
                        if case .success(let s) = sres { finish(s) } else { finish(nil) }
                    }
                } else { finish(nil) }
            }
        }
    }
}
