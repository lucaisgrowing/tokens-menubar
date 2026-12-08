// Installs an update in place with live download progress, SHA-256 verification,
// optional macOS administrator elevation for read-only /Applications directories,
// and automatic hot relaunch.

import AppKit
import CryptoKit
import Foundation

private final class DownloadBridge: NSObject, URLSessionDownloadDelegate {
    let onProgress: (Double) -> Void
    let onFinish: (URL?, URLResponse?, Error?) -> Void
    private var lastReported: Double = -1
    private var completed = false

    init(onProgress: @escaping (Double) -> Void,
         onFinish: @escaping (URL?, URLResponse?, Error?) -> Void) {
        self.onProgress = onProgress
        self.onFinish = onFinish
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let fraction = min(1.0, max(0.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
        if fraction - lastReported >= 0.02 || fraction >= 1.0 {
            lastReported = fraction
            DispatchQueue.main.async { self.onProgress(fraction) }
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        // Copy out immediately because URLSession deletes `location` once this delegate returns.
        let fm = FileManager.default
        let staged = fm.temporaryDirectory
            .appendingPathComponent("tokensbar-dl-\(UUID().uuidString).zip")
        do {
            try fm.moveItem(at: location, to: staged)
            completed = true
            onFinish(staged, downloadTask.response, nil)
        } catch {
            completed = true
            onFinish(nil, downloadTask.response, error)
        }
        session.finishTasksAndInvalidate()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard !completed, let error else { return }
        completed = true
        onFinish(nil, task.response, error)
        session.finishTasksAndInvalidate()
    }
}

enum Installer {
    private static let checkSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 30
        return URLSession(configuration: cfg)
    }()

    enum Failure: LocalizedError {
        case readOnly(String)
        case download
        case checksum
        case unpack
        case setup
        case contents
        case version(String)
        case cancelled

        var errorDescription: String? {
            switch self {
            case .readOnly(let path): return t("install.readOnly", path)
            case .download: return t("install.download")
            case .checksum: return t("install.checksum")
            case .unpack: return t("install.unpack")
            case .setup: return t("install.setup")
            case .contents: return t("install.contents")
            case .version(let got): return t("install.version", got)
            case .cancelled: return t("install.cancelled")
            }
        }
    }

    static var target: URL { Bundle.main.bundleURL }

    static var needsElevation: Bool {
        !FileManager.default.isWritableFile(atPath: target.deletingLastPathComponent().path)
    }

    static var canReplace: Bool {
        canHotReplaceBundle(atPath: target.path)
    }

    /// Downloads, verifies and stages the release with live progress, then spawns
    /// a detached swap script waiting on this PID to exit before replacing & relaunching.
    static func install(asset: URL, checksumAsset: URL? = nil, expecting version: String,
                        onProgress: @escaping (Double) -> Void = { _ in },
                        done: @escaping (Failure?) -> Void) {
        let fm = FileManager.default
        func finish(_ f: Failure?) { DispatchQueue.main.async { done(f) } }
        guard canReplace else {
            return finish(.readOnly(target.deletingLastPathComponent().path))
        }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 180
        let bridge = DownloadBridge(onProgress: onProgress) { stagedZip, resp, error in
            guard error == nil, let stagedZip,
                  (resp as? HTTPURLResponse)?.statusCode == 200 else {
                if let stagedZip { try? fm.removeItem(at: stagedZip) }
                return finish(.download)
            }
            let work = fm.temporaryDirectory
                .appendingPathComponent("tokensbar-update-\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)")
            do {
                try fm.createDirectory(at: work, withIntermediateDirectories: true)
            } catch {
                try? fm.removeItem(at: stagedZip)
                return finish(.setup)
            }
            let zip = work.appendingPathComponent("TokensBar.app.zip")
            guard (try? fm.moveItem(at: stagedZip, to: zip)) != nil else {
                try? fm.removeItem(at: stagedZip)
                try? fm.removeItem(at: work)
                return finish(.setup)
            }

            let proceed: (Failure?) -> Void = { checkFailure in
                if let checkFailure {
                    try? fm.removeItem(at: work)
                    return finish(checkFailure)
                }
                guard run("/usr/bin/ditto", ["-x", "-k", zip.path, work.path]) == 0 else {
                    try? fm.removeItem(at: work)
                    return finish(.unpack)
                }

                let new = work.appendingPathComponent("TokensBar.app")
                guard fm.fileExists(atPath: new.appendingPathComponent("Contents/MacOS/TokensBar").path),
                      let plist = NSDictionary(contentsOf: new.appendingPathComponent("Contents/Info.plist")),
                      (plist["CFBundleIdentifier"] as? String) == "ci.tokens.menubar"
                else {
                    try? fm.removeItem(at: work)
                    return finish(.contents)
                }
                let got = plist["CFBundleShortVersionString"] as? String ?? "?"
                guard got == version.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")) else {
                    try? fm.removeItem(at: work)
                    return finish(.version(got))
                }

                let elevated = needsElevation
                guard let script = writeSwapScript(new: new, work: work, elevated: elevated) else {
                    try? fm.removeItem(at: work)
                    return finish(.setup)
                }

                if elevated {
                    let shellCmd = "nohup /bin/sh \(shq(script.path)) >/dev/null 2>&1 &"
                    let status = run("/usr/bin/osascript", [
                        "-e", "on run argv",
                        "-e", "do shell script (item 1 of argv) with administrator privileges",
                        "-e", "end run",
                        shellCmd,
                    ])
                    guard status == 0 else {
                        try? fm.removeItem(at: script)
                        try? fm.removeItem(at: work)
                        return finish(.cancelled)
                    }
                    return finish(nil)
                }

                let helper = Process()
                helper.executableURL = URL(fileURLWithPath: "/bin/sh")
                helper.arguments = [script.path]
                guard (try? helper.run()) != nil else {
                    try? fm.removeItem(at: script)
                    try? fm.removeItem(at: work)
                    return finish(.setup)
                }
                finish(nil)
            }

            guard let checksumAsset else { return proceed(nil) }
            verifyChecksum(zip: zip, checksumURL: checksumAsset, done: proceed)
        }
        let session = URLSession(configuration: cfg, delegate: bridge, delegateQueue: nil)
        var req = URLRequest(url: asset)
        req.timeoutInterval = 120
        req.setValue("TokensBar/\(Updates.currentVersion)", forHTTPHeaderField: "User-Agent")
        session.downloadTask(with: req).resume()
    }

    private static func verifyChecksum(zip: URL, checksumURL: URL,
                                       done: @escaping (Failure?) -> Void) {
        var req = URLRequest(url: checksumURL)
        req.timeoutInterval = 20
        req.setValue("TokensBar/\(Updates.currentVersion)", forHTTPHeaderField: "User-Agent")
        checkSession.dataTask(with: req) { data, resp, _ in
            guard let data, (resp as? HTTPURLResponse)?.statusCode == 200,
                  let text = String(data: data, encoding: .utf8),
                  let expected = SHA256SumsParser.expectedHash(for: "TokensBar.app.zip", in: text),
                  let zipData = try? Data(contentsOf: zip)
            else { return done(.checksum) }
            let actual = SHA256.hash(data: zipData).map { String(format: "%02x", $0) }.joined()
            done(actual == expected ? nil : .checksum)
        }.resume()
    }

    private static func writeSwapScript(new: URL, work: URL, elevated: Bool) -> URL? {
        let pid = ProcessInfo.processInfo.processIdentifier
        let script = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("tokensbar-swap-\(pid).sh")
        let relaunch = elevated
            ? """
            console_user="$(stat -f%Su /dev/console 2>/dev/null || echo "")"
            if [ -n "$console_user" ] && [ "$console_user" != "root" ]; then
              sudo -u "$console_user" open "$target"
            else
              open "$target"
            fi
            """
            : "open \"$target\""
        let body = """
        #!/bin/sh
        set -u
        pid=\(pid)
        target=\(shq(target.path))
        new=\(shq(new.path))
        work=\(shq(work.path))

        i=0
        while kill -0 "$pid" 2>/dev/null && [ $i -lt 300 ]; do
          sleep 0.1
          i=$((i + 1))
        done

        rm -rf "$target.old"
        mv "$target" "$target.old" || exit 1
        if ! /usr/bin/ditto "$new" "$target"; then
          rm -rf "$target"
          mv "$target.old" "$target"
          exit 1
        fi
        rm -rf "$target.old"
        xattr -dr com.apple.quarantine "$target" 2>/dev/null
        \(relaunch)
        rm -rf "$work"
        rm -f "$0"
        """
        guard (try? body.write(to: script, atomically: true, encoding: .utf8)) != nil else {
            return nil
        }
        return script
    }

    private static func shq(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func run(_ tool: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }
}
