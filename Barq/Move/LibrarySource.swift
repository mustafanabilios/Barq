import AVFoundation
import Photos
import UniformTypeIdentifiers

/// Reads the photo library a batch at a time, newest first, in full quality.
final class LibrarySource: MoveSource {
    let items: Int
    let units: Int64
    /// Only in iCloud, and not fetched from there.
    private(set) var inCloud = 0
    private(set) var unreadable = 0
    var left: Int { inCloud + unreadable }

    private let assets: [PHAsset]
    private let sizes: [Int64]
    private let forAndroid: Bool
    private let fromCloud: Bool
    private var index = 0
    private var served = 0

    /// `fromCloud` also downloads photos that are not on this iPhone in full quality.
    init(_ assets: [PHAsset], forAndroid: Bool, fromCloud: Bool) {
        self.assets = assets
        self.forAndroid = forAndroid
        self.fromCloud = fromCloud
        sizes = assets.map(Self.estimate)
        items = assets.count
        units = sizes.reduce(0, +)
    }

    /// Close enough for a progress bar. The real size is only known once the photo has been read.
    static func estimate(_ asset: PHAsset) -> Int64 {
        let pixels = Double(asset.pixelWidth * asset.pixelHeight)
        if asset.mediaType == .video {
            return Int64(max(1, asset.duration) * max(300_000, pixels * 0.45))
        }
        return Int64(max(50_000, pixels * 0.2)) + (asset.mediaSubtypes.contains(.photoLive) ? 2_500_000 : 0)
    }

    func next() async -> MoveBatch? {
        guard index < assets.count else { return nil }
        // The first batch is small, so that something happens at once.
        let room = max(100_000_000, FileStore.availableSpace() / 6)
        let limit = min(room, served == 0 ? 80_000_000 : served == 1 ? 400_000_000 : 1_000_000_000)
        #if DEBUG
        let most = AutoTest.batchSize ?? 250
        #else
        let most = 250
        #endif
        served += 1
        let first = index
        var size: Int64 = 0
        while index < assets.count, index - first < most, index == first || size + sizes[index] <= limit {
            size += sizes[index]
            index += 1
        }
        let folder = FileStore.newFolder(in: FileStore.outgoingRoot)
        var found: [Int: Export] = [:]
        await withTaskGroup(of: (Int, Export).self) { group in
            var following = first
            func add() {
                guard following < index else { return }
                let n = following
                following += 1
                group.addTask { (n, await self.export(self.assets[n], number: n, into: folder)) }
            }
            for _ in 0..<6 { add() }
            for await (n, export) in group {
                found[n] = export
                add()
            }
        }
        var batch = MoveBatch(files: [], ids: [], items: index - first, units: size, folder: folder)
        for n in first..<index {
            switch found[n] {
            case .files(let files):
                batch.files += files
                batch.ids.append(assets[n].localIdentifier)
            case .inCloud: inCloud += 1
            case .unreadable, nil: unreadable += 1
            }
        }
        return batch
    }

    private enum Export {
        case files([OutgoingFile])
        case inCloud
        case unreadable
    }

    /// What the person sees in Photos: the edited version if there is one, and both halves of a Live Photo.
    private static func parts(of asset: PHAsset, forAndroid: Bool) -> [(resource: PHAssetResource, role: String)] {
        let all = PHAssetResource.assetResources(for: asset)
        func find(_ type: PHAssetResourceType) -> PHAssetResource? { all.first { $0.type == type } }
        if asset.mediaType == .video {
            return (find(.fullSizeVideo) ?? find(.video)).map { [($0, "video")] } ?? []
        }
        let edited = find(.fullSizePhoto)
        guard let photo = edited ?? find(.photo) else { return [] }
        var parts = [(photo, "photo")]
        // Android has no Live Photos: thousands of three-second clips would only fill the gallery.
        if !forAndroid, asset.mediaSubtypes.contains(.photoLive), let moving = find(edited == nil ? .pairedVideo : .fullSizePairedVideo) {
            parts.append((moving, "paired"))
        }
        if edited == nil, let raw = find(.alternatePhoto) { parts.append((raw, "raw")) }
        return parts
    }

    private func export(_ asset: PHAsset, number: Int, into folder: URL) async -> Export {
        let parts = Self.parts(of: asset, forAndroid: forAndroid)
        guard !parts.isEmpty else { return .unreadable }
        let original = PHAssetResource.assetResources(for: asset).first { $0.type == .photo || $0.type == .video }?.originalFilename
        let base = ((original ?? parts[0].resource.originalFilename) as NSString).deletingPathExtension
        var files: [OutgoingFile] = []
        for (resource, role) in parts {
            let info = PhotoInfo(date: asset.creationDate?.timeIntervalSince1970, lat: asset.location?.coordinate.latitude,
                                 lon: asset.location?.coordinate.longitude, fav: asset.isFavorite ? true : nil,
                                 group: parts.count > 1 ? number : nil, role: role, id: asset.localIdentifier)
            var ext = (resource.originalFilename as NSString).pathExtension
            if ext.isEmpty { ext = UTType(resource.uniformTypeIdentifier)?.preferredFilenameExtension ?? "jpg" }
            let name = FileStore.sanitize(base + "." + ext)
            // Long videos are read where they are: no second copy, no waiting.
            if role == "video", resource.type == .video, Self.estimate(asset) > 150_000_000, let url = await Self.place(of: asset) {
                files.append(OutgoingFile(url: url, name: name, info: info))
                continue
            }
            let url = folder.appendingPathComponent("\(number)-\(files.count).\(ext)")
            switch await copy(resource, to: url) {
            case .files: files.append(OutgoingFile(url: url, name: name, info: info))
            case .inCloud: return .inCloud
            case .unreadable: return .unreadable
            }
        }
        return .files(files)
    }

    private func copy(_ resource: PHAssetResource, to url: URL) async -> Export {
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = fromCloud
        for attempt in 0..<2 {
            do {
                try? FileManager.default.removeItem(at: url)
                try await PHAssetResourceManager.default().writeData(for: resource, toFile: url, options: options)
                return .files([])
            } catch {
                let code = (error as NSError).code
                let photos = (error as NSError).domain == PHPhotosErrorDomain
                if photos, code == PHPhotosError.networkAccessRequired.rawValue || code == PHPhotosError.networkError.rawValue { return .inCloud }
                if attempt == 0 { try? await Task.sleep(nanoseconds: 300_000_000) }
            }
        }
        return .unreadable
    }

    /// The video's own file, when Photos lets Barq read it.
    private static func place(of asset: PHAsset) async -> URL? {
        let options = PHVideoRequestOptions()
        options.version = .original
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = false
        let once = OnceFlag()
        let url: URL? = await withCheckedContinuation { cont in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { item, _, _ in
                if once.fire() { cont.resume(returning: (item as? AVURLAsset)?.url) }
            }
        }
        guard let url, let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let start = try? handle.read(upToCount: 16), start.count == 16 else { return nil }
        return url
    }
}
