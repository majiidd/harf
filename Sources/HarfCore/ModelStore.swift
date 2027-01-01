import CryptoKit
import Foundation

/// Finds model files on disk (inside the app, or downloaded) and downloads missing ones.
public final class ModelStore: NSObject {
    public let catalog: Catalog
    private let bundled: URL
    private let downloaded: URL
    private lazy var session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: .main)
    private var jobs: [Int: Job] = [:]

    private struct Job {
        let file: ModelFile
        let progress: (Double) -> Void
        let completion: (Result<Void, HarfError>) -> Void
    }

    public init(catalog: Catalog, bundled: URL, downloaded: URL) {
        self.catalog = catalog
        self.bundled = bundled
        self.downloaded = downloaded
    }

    /// The store for the running app: `Contents/Resources`, plus Application Support for downloads.
    public static func standard(resources: URL) throws -> ModelStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return ModelStore(
            catalog: try Catalog(contentsOf: resources.appendingPathComponent("catalog.json")),
            bundled: resources.appendingPathComponent("Models"),
            downloaded: support.appendingPathComponent("Harf/Models")
        )
    }

    public func isBundled(_ file: ModelFile) -> Bool {
        FileManager.default.fileExists(atPath: bundled.appendingPathComponent(file.file).path)
    }

    /// Downloads live in a folder named after their checksum, so a catalog update never loads an old file.
    private func downloadURL(_ file: ModelFile) -> URL {
        downloaded.appendingPathComponent(String(file.sha256.prefix(12))).appendingPathComponent(file.file)
    }

    public func path(of file: ModelFile) -> String? {
        [bundled.appendingPathComponent(file.file), downloadURL(file)]
            .map(\.path)
            .first { FileManager.default.fileExists(atPath: $0) }
    }

    public func path(named name: String) throws -> String {
        guard let file = catalog.file(named: name), let path = path(of: file) else {
            throw HarfError.modelMissing(name)
        }
        return path
    }

    public func removeDownload(_ file: ModelFile) {
        try? FileManager.default.removeItem(at: downloadURL(file).deletingLastPathComponent())
    }

    /// Callbacks arrive on the main queue.
    public func download(
        _ file: ModelFile,
        progress: @escaping (Double) -> Void,
        completion: @escaping (Result<Void, HarfError>) -> Void
    ) {
        let task = session.downloadTask(with: file.url)
        jobs[task.taskIdentifier] = Job(file: file, progress: progress, completion: completion)
        task.resume()
    }

    /// Checks the checksum, unpacks next to the destination, then renames, so a half-written model is never visible.
    func install(gzip: URL, as file: ModelFile) throws {
        guard try ModelStore.sha256(of: gzip) == file.sha256 else { throw HarfError.downloadFailed }
        let destination = downloadURL(file)
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let partial = destination.appendingPathExtension("partial")
        fm.createFile(atPath: partial.path, contents: nil)
        defer { try? fm.removeItem(at: partial) }

        let output = try FileHandle(forWritingTo: partial)
        defer { try? output.close() }
        let gunzip = Process()
        gunzip.executableURL = URL(fileURLWithPath: "/usr/bin/gunzip")
        gunzip.arguments = ["-c"]
        gunzip.standardInput = try FileHandle(forReadingFrom: gzip)
        gunzip.standardOutput = output
        try gunzip.run()
        gunzip.waitUntilExit()
        guard gunzip.terminationStatus == 0 else { throw HarfError.downloadFailed }

        try? fm.removeItem(at: destination)
        try fm.moveItem(at: partial, to: destination)
    }

    static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let data = try handle.read(upToCount: 1 << 20), !data.isEmpty { hasher.update(data: data) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

extension ModelStore: URLSessionDownloadDelegate {
    public func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData _: Int64,
        totalBytesWritten written: Int64, totalBytesExpectedToWrite _: Int64
    ) {
        guard let job = jobs[downloadTask.taskIdentifier] else { return }
        job.progress(min(1, Double(written) / Double(job.file.size)))
    }

    public func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL
    ) {
        guard let job = jobs.removeValue(forKey: downloadTask.taskIdentifier) else { return }
        // The system deletes `location` when this returns, so move it before unpacking in the background.
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".gz")
        do { try FileManager.default.moveItem(at: location, to: temp) } catch {
            return job.completion(.failure(.downloadFailed))
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try self.install(gzip: temp, as: job.file) }.mapError { _ in HarfError.downloadFailed }
            try? FileManager.default.removeItem(at: temp)
            DispatchQueue.main.async { job.completion(result) }
        }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard error != nil, let job = jobs.removeValue(forKey: task.taskIdentifier) else { return }
        job.completion(.failure(.downloadFailed))
    }
}
