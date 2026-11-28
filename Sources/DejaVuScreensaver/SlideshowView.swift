import SwiftUI

struct SlideshowView: View {
    @ObservedObject var controller: SlideshowController
    let preferences: AppPreferences
    let onEnd: () -> Void
    var onHide: () -> Void = {}
    var onUndoHide: () -> Void = {}

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if !controller.isSecurityCoverVisible, let image = controller.image {
                    SlideshowPhoto(
                        image: image,
                        size: geometry.size,
                        preferences: preferences
                    )
                        .id(controller.currentAssetID)
                        .zIndex(-Double(controller.photoNumber))
                        .transition(preferences.slideshowStyle.photoTransition)
                } else if !controller.isSecurityCoverVisible, controller.isLoading {
                    ProgressView()
                        .controlSize(.large)
                        .tint(.white)
                }

                if !controller.isSecurityCoverVisible, preferences.showClock {
                    clockOverlay(for: geometry.size)
                }

                if !controller.isSecurityCoverVisible, let metadata = controller.metadata {
                    VStack {
                        Spacer()
                        HStack(alignment: .bottom) {
                            metadataOverlay(metadata)
                                .id(controller.currentAssetID)
                            Spacer()
                            playbackStatus
                        }
                        .padding(28)
                    }
                }


                if !controller.isSecurityCoverVisible, preferences.stayOpenUntilEnded, controller.isExitControlVisible {
                    VStack {
                        HStack {
                            if preferences.clockPosition != .topTrailing {
                                Spacer()
                            }
                            Button("Don’t Show Again", systemImage: "eye.slash", action: onHide)
                                .buttonStyle(.bordered)
                                .controlSize(.large)
                                .help("Stop showing this photo (or press ⌫). Restore it in Settings › Photos.")
                            Button("End Slideshow", action: onEnd)
                                .buttonStyle(.borderedProminent)
                                .controlSize(.large)
                            if preferences.clockPosition == .topTrailing {
                                Spacer()
                            }
                        }
                        Spacer()
                    }
                    .padding(28)
                }

                if !controller.isSecurityCoverVisible, let toast = controller.toast {
                    VStack {
                        Spacer()
                        VStack(spacing: 4) {
                            HStack(spacing: 14) {
                                if let preview = controller.hiddenPreview {
                                    Image(nsImage: preview)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 72, height: 48)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .accessibilityLabel("Hidden photo")
                                }
                                Label(toast, systemImage: "eye.slash")
                                if controller.canUndoHide {
                                    // Clicks lock the Mac in the normal mode, so there Undo is only ⌘Z.
                                    if preferences.stayOpenUntilEnded {
                                        Button("Undo  ⌘Z", action: onUndoHide)
                                            .buttonStyle(.borderedProminent)
                                    } else {
                                        Text("⌘Z to Undo")
                                            .foregroundStyle(.white.opacity(0.75))
                                    }
                                }
                            }
                            if controller.canUndoHide {
                                Text("Restore it anytime in Settings › Photos › Hidden from Slideshow")
                                    .font(.system(size: 12, weight: .regular, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.65))
                            }
                        }
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                        .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .padding(.bottom, 96)
                    .transition(.opacity)
                    .animation(.easeInOut(duration: 0.25), value: controller.toast)
                }

                if controller.isSecurityCoverVisible {
                    SlideshowSecurityCover(controller: controller)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            // Background, not a ZStack sibling: photos use negative zIndex and would sink below it.
            .background(Color.black.ignoresSafeArea())
        }
        .animation(.easeInOut(duration: photoChangeDuration), value: controller.currentAssetID)
        .transaction { transaction in
            if controller.isSecurityCoverVisible {
                transaction.disablesAnimations = true
            }
        }
    }

    private var photoChangeDuration: Double {
        preferences.slideshowStyle.photoChangeDuration(
            interval: preferences.intervalSeconds,
            automatic: controller.isAutomaticAdvance
        )
    }

    private func clockOverlay(for size: CGSize) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(preferences.clockTimeFormat.string(from: context.date))
                .font(preferences.clockStyle.font(
                    size: min(140, max(64, size.width * 0.1)) * preferences.clockSize.multiplier
                ))
                .monospacedDigit()
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.9), radius: 12)
                .padding(.horizontal, preferences.showClockBackground ? 24 : 0)
                .padding(.vertical, preferences.showClockBackground ? 10 : 0)
                .background {
                    if preferences.showClockBackground {
                        Capsule().fill(.black.opacity(0.42))
                    }
                }
                .accessibilityLabel("Current time")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: clockAlignment)
        .padding(.horizontal, 54)
        .padding(.vertical, preferences.clockPosition.isBottom ? 100 : 54)
    }

    private var clockAlignment: Alignment {
        switch preferences.clockPosition {
        case .topLeading: .topLeading
        case .topCenter: .top
        case .topTrailing: .topTrailing
        case .bottomLeading: .bottomLeading
        case .bottomCenter: .bottom
        case .bottomTrailing: .bottomTrailing
        }
    }

    @ViewBuilder
    private func metadataOverlay(_ metadata: PhotoMetadata) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if preferences.showMinimap, let coordinate = metadata.coordinate {
                WorldMinimap(
                    coordinate: coordinate,
                    duration: preferences.intervalSeconds,
                    animateZoom: preferences.animateMinimapZoom,
                    maximumZoom: preferences.minimapZoom
                )
            }
            if preferences.showLocation, let location = metadata.location {
                Label(location, systemImage: "location.fill")
            }
            if preferences.showCaptureDate, let date = metadata.captureDate {
                Label(date.formatted(date: .long, time: .shortened), systemImage: "calendar")
            }
            if preferences.showFilename {
                Label(metadata.filename, systemImage: "photo")
            }
        }
        .font(.system(size: 15, weight: .medium, design: .rounded))
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.black.opacity(0.52), in: RoundedRectangle(cornerRadius: 13))
    }

    private var playbackStatus: some View {
        HStack(spacing: 10) {
            Image(systemName: controller.isPaused ? "pause.fill" : "play.fill")
            if preferences.showPhotoNumber {
                Text("\(controller.currentPosition) / \(controller.assetCount)")
                if controller.currentLap > 1 {
                    Label("\(controller.currentLap)", systemImage: "repeat")
                        .accessibilityLabel("Lap \(controller.currentLap)")
                }
            }
            // Clicks lock the Mac in the normal mode, so there it is only a key hint;
            // Keep Playing has the button next to End Slideshow instead.
            if controller.isPaused, !preferences.stayOpenUntilEnded {
                Label("Don’t Show Again", systemImage: "delete.left")
                    .accessibilityLabel("Press Delete: don’t show this photo again")
            }
        }
        .font(.system(size: 14, weight: .semibold, design: .rounded))
        .foregroundStyle(.white)
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .background(.black.opacity(0.52), in: Capsule())
    }
}

struct SlideshowSecurityCover: View {
    @ObservedObject var controller: SlideshowController

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let message = controller.securityMessage {
                VStack(spacing: 14) {
                    Image(systemName: "lock.trianglebadge.exclamationmark")
                        .font(.system(size: 44))
                    Text("Couldn’t open the macOS Lock Screen")
                        .font(.title2.bold())
                    Text(message)
                        .multilineTextAlignment(.center)
                    Text("Press Control–Command–Q to lock this Mac.")
                        .font(.headline)
                }
                .foregroundStyle(.white)
                .padding(40)
            }
        }
        .transaction { $0.disablesAnimations = true }
    }
}

extension SlideshowClockStyle {
    func font(size: CGFloat) -> Font {
        switch self {
        case .apple:
            return .system(size: size, weight: .semibold)
        case .appleLight:
            return .system(size: size, weight: .light)
        case .rounded:
            return .system(size: size, weight: .semibold, design: .rounded)
        case .classic, .digital:
            return .system(size: size, weight: .semibold)
        }
    }
}

private extension ClockPosition {
    var isBottom: Bool {
        switch self {
        case .topLeading, .topCenter, .topTrailing: false
        case .bottomLeading, .bottomCenter, .bottomTrailing: true
        }
    }
}

private struct SlideshowPhoto: View {
    let image: NSImage
    let size: CGSize
    let preferences: AppPreferences

    @State private var scale = 1.0
    @State private var drift = CGSize.zero

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .aspectRatio(contentMode: preferences.scaleMode == .fill ? .fill : .fit)
            .frame(width: size.width, height: size.height)
            .scaleEffect(scale)
            .offset(drift)
            .frame(width: size.width, height: size.height)
            .clipped()
            .onAppear {
                guard preferences.slideshowStyle == .kenBurns else { return }
                // Keep moving at the same speed past the photo's time: loading the next photo and the fade take extra seconds.
                let photoTime = max(2, preferences.intervalSeconds)
                let progress = (photoTime + 5) / photoTime
                withAnimation(.linear(duration: photoTime + 5)) {
                    scale = 1 + 0.08 * progress
                    drift = CGSize(width: size.width * 0.012 * progress, height: -size.height * 0.012 * progress)
                }
            }
    }
}

extension SlideshowStyle {
    func photoChangeDuration(interval: TimeInterval, automatic: Bool) -> Double {
        self == .fade && automatic ? min(1.5, interval / 2) : 0.45
    }

    /// Fade: the next photo is already in place underneath and the current one fades away
    /// over it (the view keeps older photos on top). Other styles keep the quick dissolve.
    var photoTransition: AnyTransition {
        self == .fade ? .asymmetric(insertion: .identity, removal: .opacity) : .opacity
    }
}

/// Settings preview: the real slideshow photo view and transition, sped up, over example "photos".
struct SlideshowStylePreview: View {
    let preferences: AppPreferences
    var onFinished: () -> Void = {}

    @State private var index = 0
    private let size = CGSize(width: 160, height: 90)
    private let photoTime = 3.0

    // Example photos from Pexels (free licence): a cat, a dog and a horse. Bundled by Scripts/build-app.sh.
    private static let examples: [NSImage] = (1...3).compactMap {
        Bundle.main.url(forResource: "preview-\($0)", withExtension: "jpg").flatMap(NSImage.init(contentsOf:))
    }

    private var changeDuration: Double {
        preferences.slideshowStyle.photoChangeDuration(interval: photoTime, automatic: true)
    }

    private var shownPreferences: AppPreferences {
        var shown = preferences
        shown.intervalSeconds = photoTime
        shown.scaleMode = .fill
        return shown
    }

    var body: some View {
        ZStack {
            if !Self.examples.isEmpty {
                SlideshowPhoto(image: Self.examples[index % Self.examples.count], size: size, preferences: shownPreferences)
                    .id(index)
                    .zIndex(-Double(index))
                    .transition(preferences.slideshowStyle.photoTransition)
            }
        }
        .frame(width: size.width, height: size.height)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .animation(.easeInOut(duration: changeDuration), value: index)
        .task {
            // One round through the examples and back to the first, then hide.
            for _ in Self.examples.indices {
                try? await Task.sleep(for: .seconds(photoTime))
                guard !Task.isCancelled else { return }
                index += 1
            }
            try? await Task.sleep(for: .seconds(photoTime))
            guard !Task.isCancelled else { return }
            onFinished()
        }
        .accessibilityLabel("Slideshow style preview")
    }
}
