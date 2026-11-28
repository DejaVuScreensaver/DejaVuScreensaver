import AppKit
import Photos

@MainActor
final class SlideshowController: ObservableObject {
    @Published private(set) var image: NSImage?
    @Published private(set) var metadata: PhotoMetadata?
    @Published private(set) var currentAssetID = ""
    /// Counts photo changes so Fade can keep the outgoing photo above the incoming one.
    @Published private(set) var photoNumber = 0
    /// True when the current photo came from the timer, not from the arrow keys.
    @Published private(set) var isAutomaticAdvance = false
    @Published private(set) var isPaused = false
    @Published private(set) var assetCount = 0
    @Published private(set) var currentPosition = 0
    @Published private(set) var currentLap = 0
    @Published private(set) var isLoading = false
    @Published private(set) var securityMessage: String?
    @Published private(set) var isSecurityCoverVisible = false
    @Published private(set) var isExitControlVisible = false
    @Published private(set) var toast: String?
    /// The photo just hidden, while its toast still offers Undo.
    @Published private(set) var undoableHideIndex: Int?
    var canUndoHide: Bool { undoableHideIndex != nil }
    /// Thumbnail of the photo just hidden, shown in the toast so it is clear which one went.
    @Published private(set) var hiddenPreview: NSImage?

    var onPhotoDisplayed: ((PHAsset) -> Void)?

    private let library: PhotoLibraryService
    private var assets: [PHAsset] = []
    private var sequence = PlaybackSequence()
    private var interval: TimeInterval = 10
    private var timerTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    /// The photo on screen, when it arrived, and the one it replaced (still fading out for a moment).
    private var shownIndex: Int?
    private var shownAt = Date.distantPast
    private var previousShown: (index: Int, image: NSImage?)?
    private var imageRequestID: PHImageRequestID?
    private var targetSize = CGSize(width: 3840, height: 2160)
    private var displayGeneration = 0
    private var recordedGeneration: Int?
    private var isDisplayAsleep = false

    init(library: PhotoLibraryService) {
        self.library = library
        // Like the macOS screen saver: no photo changes while the displays are off.
        let center = NSWorkspace.shared.notificationCenter
        _ = center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.isDisplayAsleep = true
                self?.timerTask?.cancel()
            }
        }
        _ = center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.isDisplayAsleep = false
                self?.scheduleAdvance()
            }
        }
    }

    func begin(
        assets: [PHAsset],
        interval: TimeInterval,
        targetSize: CGSize,
        order: PhotoOrder,
        startingAt startAssetID: String? = nil
    ) {
        stop()
        self.assets = assets
        self.interval = max(1, interval)
        self.targetSize = targetSize
        assetCount = assets.count
        isPaused = false
        securityMessage = nil
        isSecurityCoverVisible = false
        isExitControlVisible = false
        sequence.reset(
            itemCount: assets.count,
            order: order,
            startingAt: assets.firstIndex { $0.localIdentifier == startAssetID }
        )
        if let first = sequence.next() {
            show(index: first, deliveryMode: .highQualityFormat)
        }
    }

    func stop() {
        displayGeneration += 1
        timerTask?.cancel()
        timerTask = nil
        if let imageRequestID {
            library.cancelImageRequest(imageRequestID)
        }
        imageRequestID = nil
        assets = []
        sequence.reset(itemCount: 0)
        image = nil
        metadata = nil
        currentAssetID = ""
        assetCount = 0
        currentPosition = 0
        currentLap = 0
        isLoading = false
        isPaused = false
        securityMessage = nil
        isSecurityCoverVisible = false
        isExitControlVisible = false
        toastTask?.cancel()
        toast = nil
        undoableHideIndex = nil
        hiddenPreview = nil
        shownIndex = nil
        previousShown = nil
    }

    func next() {
        guard !isSecurityCoverVisible else { return }
        guard let index = sequence.next() else { return }
        show(index: index, deliveryMode: .opportunistic)
    }

    func previous() {
        guard !isSecurityCoverVisible else { return }
        guard let index = sequence.previous() else { return }
        show(index: index, deliveryMode: .opportunistic)
    }

    /// Takes the current photo out of this run and moves on. Returns its asset, or nil if it
    /// cannot go (the last photo stays, so the slideshow never runs out of photos).
    /// `transition`: how long a photo change takes on screen; ⌫ during it hides the photo leaving.
    @discardableResult
    func removeCurrent(transition: TimeInterval = 0) -> PHAsset? {
        // A second ⌫ before the next photo has appeared would hide the same photo twice: ignore it.
        guard !isSecurityCoverVisible, let shown = shownIndex, assets.indices.contains(shown),
              !sequence.isRemoved(shown) else { return nil }
        guard assetCount > 1 else {
            showToast("This is the only photo left in the slideshow.")
            return nil
        }
        let index = Self.photoToHide(
            shown: shown,
            leaving: previousShown.map(\.index).flatMap { sequence.isRemoved($0) ? nil : $0 },
            sinceChange: Date().timeIntervalSince(shownAt),
            transition: transition
        )
        let preview = index == shown ? image : previousShown?.image
        previousShown = nil
        sequence.remove(index)
        assetCount -= 1
        // Only move on if the hidden photo is the one playing; a leaving photo is already going.
        if index == sequence.current, let next = sequence.next() {
            show(index: next, deliveryMode: .opportunistic)
        } else {
            currentPosition = sequence.positionInLap
        }
        showToast("Won’t show again", undoIndex: index, preview: preview)
        return assets[index]
    }

    /// The photo the user meant: during a photo change, the one that is leaving.
    static func photoToHide(shown: Int, leaving: Int?, sinceChange: TimeInterval, transition: TimeInterval) -> Int {
        guard let leaving, sinceChange < transition else { return shown }
        return leaving
    }

    /// Undo of removeCurrent while its toast is up: the photo comes back on screen. Returns its asset.
    func undoHide() -> PHAsset? {
        guard !isSecurityCoverVisible, let index = undoableHideIndex else { return nil }
        sequence.restore(index)
        assetCount += 1
        show(index: index, deliveryMode: .opportunistic)
        toastTask?.cancel()
        toast = nil
        undoableHideIndex = nil
        hiddenPreview = nil
        return assets[index]
    }

    private func showToast(_ message: String, undoIndex: Int? = nil, preview: NSImage? = nil) {
        toast = message
        undoableHideIndex = undoIndex
        hiddenPreview = preview
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            // A little longer when it offers Undo, so there is time to read it and react.
            try? await Task.sleep(for: .seconds(undoIndex == nil ? 3 : 5))
            guard !Task.isCancelled else { return }
            self?.toast = nil
            self?.undoableHideIndex = nil
            self?.hiddenPreview = nil
        }
    }

    func togglePause() {
        guard !isSecurityCoverVisible else { return }
        isPaused.toggle()
        scheduleAdvance()
    }

    func updateInterval(_ seconds: TimeInterval) {
        interval = max(1, seconds)
        scheduleAdvance()
    }

    func prepareForLock() {
        guard !isSecurityCoverVisible else { return }
        isSecurityCoverVisible = true
        displayGeneration += 1
        isPaused = true
        timerTask?.cancel()
        timerTask = nil
        if let imageRequestID {
            library.cancelImageRequest(imageRequestID)
        }
        imageRequestID = nil
        image = nil
        metadata = nil
        currentAssetID = ""
        isLoading = false
        isExitControlVisible = false
    }

    func showSecurityFailure(_ message: String) {
        prepareForLock()
        securityMessage = message
    }

    func showExitControl() {
        guard !isSecurityCoverVisible else { return }
        isExitControlVisible = true
    }

    func hideExitControl() {
        isExitControlVisible = false
    }

    private func advanceAutomatically() {
        guard let index = sequence.next() else { return }
        show(index: index, deliveryMode: .highQualityFormat, automatic: true)
    }

    private func show(index: Int, deliveryMode: PHImageRequestOptionsDeliveryMode, automatic: Bool = false) {
        guard !isSecurityCoverVisible, assets.indices.contains(index) else { return }
        displayGeneration += 1
        let generation = displayGeneration
        timerTask?.cancel()
        if let imageRequestID {
            library.cancelImageRequest(imageRequestID)
        }

        let asset = assets[index]
        isLoading = true

        imageRequestID = library.requestImage(
            for: asset,
            targetSize: targetSize,
            deliveryMode: deliveryMode
        ) { [weak self] image, isFinal in
            Task { @MainActor in
                guard let self, self.displayGeneration == generation else { return }

                if let image {
                    if self.shownIndex != index {
                        if let old = self.shownIndex { self.previousShown = (old, self.image) }
                        self.shownIndex = index
                        self.shownAt = Date()
                    }
                    self.image = image
                    self.isAutomaticAdvance = automatic
                    if self.currentAssetID != asset.localIdentifier { self.photoNumber += 1 }
                    self.currentAssetID = asset.localIdentifier
                    self.currentPosition = self.sequence.positionInLap
                    self.currentLap = self.sequence.lap
                    self.metadata = self.library.metadata(for: asset)
                    if self.recordedGeneration != generation {
                        self.recordedGeneration = generation
                        self.onPhotoDisplayed?(asset)
                    }
                }

                // Manual navigation may show a preview, but its timer starts
                // only after Photos has supplied the final image.
                guard isFinal else { return }
                self.imageRequestID = nil
                self.isLoading = false

                guard image != nil else {
                    self.scheduleAdvance()
                    return
                }
                self.scheduleAdvance()
            }
        }
    }

    private func scheduleAdvance() {
        timerTask?.cancel()
        timerTask = nil
        guard !isSecurityCoverVisible, !isPaused, !isDisplayAsleep, !assets.isEmpty else { return }

        let nanoseconds = UInt64(interval * 1_000_000_000)
        timerTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled else { return }
            self?.advanceAutomatically()
        }
    }
}
