import Photos
import SwiftUI

/// "All my photos": what there is, what should go, and starting it.
@MainActor
final class MovePlan: ObservableObject {
    static let shared = MovePlan()

    enum Access { case asking, denied, some, all }
    enum Notice: Identifiable {
        case nothingNew, needsUpdate
        var id: Self { self }
    }

    @Published private(set) var access = Access.asking
    @Published private(set) var photos = 0
    @Published private(set) var videos = 0
    @Published private(set) var isReady = false
    @Published var wantsPhotos = true
    @Published var wantsVideos = true
    /// Leave out what that phone has already got from this one.
    @Published var onlyNew = true
    @Published var notice: Notice?
    /// The person is moving everything rather than sending a few things.
    @Published var isChosen = false
    /// Also download photos that are only in iCloud.
    var fromCloud = false

    private var assets: [PHAsset] = []
    private var photoUnits: Int64 = 0
    private var videoUnits: Int64 = 0
    private(set) var target: TransferCenter.MoveTarget?
    private var starting = false

    private init() {}

    var count: Int { (wantsPhotos ? photos : 0) + (wantsVideos ? videos : 0) }
    var units: Int64 { (wantsPhotos ? photoUnits : 0) + (wantsVideos ? videoUnits : 0) }
    var hasMovedBefore: Bool { MoveLedger.hasAny }

    /// "≈ 64 GB · ≈ 18 min"
    func summary(android: Bool) -> String {
        Format.bytes(units) + " · ≈ " + Format.minutes(Double(units) / (android ? 38e6 : 65e6))
    }

    func reset() {
        isChosen = false
        fromCloud = false
        target = nil
    }

    func load() async {
        #if DEBUG
        if Demo.isOn { return }
        #endif
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        switch status {
        case .authorized: access = .all
        case .limited: access = .some
        default:
            access = .denied
            return
        }
        let found = await Task.detached(priority: .userInitiated) { () -> (assets: [PHAsset], photos: Int, photoUnits: Int64, videoUnits: Int64) in
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            var all: [PHAsset] = []
            var (photos, photoUnits, videoUnits) = (0, Int64(0), Int64(0))
            let result = PHAsset.fetchAssets(with: options)
            all.reserveCapacity(result.count)
            result.enumerateObjects { asset, _, _ in
                switch asset.mediaType {
                case .image: photos += 1; photoUnits += LibrarySource.estimate(asset)
                case .video: videoUnits += LibrarySource.estimate(asset)
                default: return
                }
                all.append(asset)
            }
            return (all, photos, photoUnits, videoUnits)
        }.value
        assets = found.assets
        photos = found.photos
        videos = found.assets.count - found.photos
        photoUnits = found.photoUnits
        videoUnits = found.videoUnits
        isReady = true
    }

    func start(to target: TransferCenter.MoveTarget) {
        guard !starting else { return }
        let phone: String
        switch target {
        case .iphone(let peer):
            guard peer.canMove else { return notice = .needsUpdate }
            phone = peer.id
        case .android:
            guard AndroidLink.shared.canMove, let id = AndroidLink.shared.peerID else { return notice = .needsUpdate }
            phone = id
        }
        starting = true
        self.target = target
        defer { self.onlyNew = true }
        let (assets, wantsPhotos, wantsVideos, onlyNew, fromCloud) = (assets, wantsPhotos, wantsVideos, onlyNew, fromCloud)
        Task {
            let (source, ledger) = await Task.detached(priority: .userInitiated) { () -> (LibrarySource, MoveLedger) in
                let ledger = MoveLedger(phone: phone)
                let wanted = assets.filter {
                    ($0.mediaType == .video ? wantsVideos : wantsPhotos) && !(onlyNew && ledger.has($0.localIdentifier))
                }
                // From here on they count as not moved, so that an interruption can go on where it stopped.
                if !onlyNew { ledger.forget(wanted.map(\.localIdentifier)) }
                return (LibrarySource(wanted, forAndroid: target == .android, fromCloud: fromCloud), ledger)
            }.value
            starting = false
            if source.items == 0 {
                notice = .nothingNew
            } else {
                TransferCenter.shared.move(source, to: target, ledger: ledger, again: !onlyNew)
            }
        }
    }

    /// The same again. What has arrived already stays out, so it goes on where it stopped.
    func startAgain() {
        guard let target else { return }
        start(to: target)
    }

    func startOver() {
        onlyNew = false
        startAgain()
    }

    #if DEBUG
    func showDemo(access: Access = .all) {
        self.access = access
        (photos, videos, photoUnits, videoUnits, isReady) = (access == .some ? 23 : 8214, access == .some ? 2 : 312, 24_600_000_000, 39_100_000_000, true)
        isChosen = true
    }
    #endif
}
