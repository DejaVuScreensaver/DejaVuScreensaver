import AppKit
import Photos
import SwiftUI

struct HistoryView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var history: ViewingHistoryStore
    @ObservedObject private var preferences: PreferencesStore
    @State private var selectedAssetID: String?
    @State private var showInPhotosError: String?

    init(model: AppModel) {
        self.model = model
        history = model.viewingHistory
        preferences = model.preferences
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Recently Viewed")
                        .font(.largeTitle.bold())
                    Text("Photos that actually appeared during your slideshows")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Clear History", role: .destructive) {
                    history.clear()
                    selectedAssetID = nil
                }
                .disabled(history.entries.isEmpty)
            }

            if history.entries.isEmpty {
                ContentUnavailableView(
                    "No Recently Viewed Photos",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Start a slideshow. Photos are added here once they appear on screen.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HSplitView {
                    ScrollView {
                        LazyVStack(spacing: 7) {
                            ForEach(history.entries) { entry in
                                historyRow(entry)
                            }
                        }
                        .padding(4)
                    }
                    .frame(minWidth: 280, idealWidth: 320)

                    if let selectedEntry {
                        HistoryPhotoDetail(
                            entry: selectedEntry,
                            library: model.photoLibrary,
                            isHidden: isHidden(selectedEntry),
                            onResume: { resume(from: selectedEntry) },
                            onShowInPhotos: { showInPhotos(selectedEntry) },
                            onToggleHidden: { toggleHidden(selectedEntry) }
                        )
                        .frame(minWidth: 420)
                    } else {
                        ContentUnavailableView(
                            "Select a Photo",
                            systemImage: "photo",
                            description: Text("Choose an item from your recent history.")
                        )
                        .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .padding(22)
        .frame(minWidth: 760, idealWidth: 900, minHeight: 540, idealHeight: 650)
        .onAppear {
            if selectedAssetID == nil {
                selectedAssetID = history.entries.first?.assetIdentifier
            }
        }
        .alert(
            "Couldn’t Show in Photos",
            isPresented: Binding(get: { showInPhotosError != nil }, set: { if !$0 { showInPhotosError = nil } })
        ) {
            if showInPhotosError == Self.automationDenied {
                Button("Open System Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(showInPhotosError ?? "")
        }
        .onChange(of: history.entries) { _, entries in
            if let selectedAssetID,
               !entries.contains(where: { $0.assetIdentifier == selectedAssetID })
            {
                self.selectedAssetID = entries.first?.assetIdentifier
            }
        }
    }

    private var selectedEntry: ViewingHistoryEntry? {
        guard let selectedAssetID else { return nil }
        return history.entries.first { $0.assetIdentifier == selectedAssetID }
    }

    private func resume(from entry: ViewingHistoryEntry) {
        model.startSlideshow(source: "Resumed", startingAt: entry.assetIdentifier, savedSettings: entry.settings)
    }

    private static let automationDenied = "DejaVuScreensaver isn’t allowed to control Photos. Turn it on in System Settings › Privacy & Security › Automation › DejaVuScreensaver › Photos."

    /// Asks Photos (Apple Events) to open this photo. Needs the user's Automation permission, asked once by macOS.
    private func showInPhotos(_ entry: ViewingHistoryEntry) {
        let id = entry.assetIdentifier
        // The identifier goes inside an AppleScript string: refuse anything that could break out of it.
        guard !id.isEmpty, !id.contains("\""), !id.contains("\\") else { return }
        var error: NSDictionary?
        NSAppleScript(source: """
            tell application "Photos"
                activate
                spotlight media item id "\(id)"
            end tell
            """)?.executeAndReturnError(&error)
        guard let error else { return }
        let code = error[NSAppleScript.errorNumber] as? Int ?? 0
        showInPhotosError = code == -1743
            ? Self.automationDenied
            : "Photos couldn’t find this photo. (\(error[NSAppleScript.errorMessage] as? String ?? "error \(code)"))"
    }

    private func isHidden(_ entry: ViewingHistoryEntry) -> Bool {
        preferences.value.hiddenAssetIDs.contains(entry.assetIdentifier)
    }

    private func toggleHidden(_ entry: ViewingHistoryEntry) {
        model.setHidden(!isHidden(entry), assetID: entry.assetIdentifier)
    }

    private func historyRow(_ entry: ViewingHistoryEntry) -> some View {
        Button {
            selectedAssetID = entry.assetIdentifier
        } label: {
            HStack(spacing: 11) {
                HistoryAssetImage(
                    assetIdentifier: entry.assetIdentifier,
                    library: model.photoLibrary,
                    targetSize: CGSize(width: 180, height: 140)
                )
                .frame(width: 90, height: 70)
                .clipShape(RoundedRectangle(cornerRadius: 7))

                VStack(alignment: .leading, spacing: 4) {
                    Text(model.photoLibrary.metadata(forAssetIdentifier: entry.assetIdentifier)?.filename ?? "Unavailable Photo")
                        .lineLimit(1)
                        .foregroundStyle(.primary)
                    Text(entry.viewedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isHidden(entry) {
                    Image(systemName: "eye.slash")
                        .foregroundStyle(.secondary)
                        .help("Hidden from slideshows")
                }
            }
            .padding(7)
            .background(
                selectedAssetID == entry.assetIdentifier
                    ? Color.accentColor.opacity(0.16)
                    : Color.clear,
                in: RoundedRectangle(cornerRadius: 9)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Resume Slideshow from Here", systemImage: "play.fill") { resume(from: entry) }
                .disabled(model.photoLibrary.metadata(forAssetIdentifier: entry.assetIdentifier) == nil)
            Button("Show in Photos", systemImage: "photo") { showInPhotos(entry) }
                .disabled(model.photoLibrary.metadata(forAssetIdentifier: entry.assetIdentifier) == nil)
            Button(
                isHidden(entry) ? "Show Again" : "Don’t Show Again",
                systemImage: isHidden(entry) ? "eye" : "eye.slash"
            ) { toggleHidden(entry) }
        }
    }
}

private struct HistoryPhotoDetail: View {
    let entry: ViewingHistoryEntry
    let library: PhotoLibraryService
    let isHidden: Bool
    let onResume: () -> Void
    let onShowInPhotos: () -> Void
    let onToggleHidden: () -> Void

    /// Only the causes that fit the current Photos access, so the user knows what to check.
    private var unavailableReason: String {
        switch library.authorizationStatus {
        case .authorized:
            "This photo is no longer available: it was deleted or hidden in Photos."
        case .limited:
            "This photo is no longer available: it was deleted or hidden in Photos, or it’s no longer among the photos you allowed DejaVuScreensaver to see (System Settings › Privacy & Security › Photos)."
        default:
            "DejaVuScreensaver no longer has access to Photos. Allow it in System Settings › Privacy & Security › Photos."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HistoryAssetImage(
                assetIdentifier: entry.assetIdentifier,
                library: library,
                targetSize: CGSize(width: 1600, height: 1200)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 12))
            .clipShape(RoundedRectangle(cornerRadius: 12))

            if let metadata = library.metadata(forAssetIdentifier: entry.assetIdentifier) {
                HStack {
                    Text(metadata.filename)
                        .font(.headline)
                    Spacer()
                    Button(
                        isHidden ? "Show Again" : "Don’t Show Again",
                        systemImage: isHidden ? "eye" : "eye.slash",
                        action: onToggleHidden
                    )
                    .help(isHidden
                        ? "Let this photo appear in slideshows again."
                        : "Stop showing this photo in slideshows. Photos is not changed; restore it anytime in Settings › Photos.")
                    Button("Show in Photos", systemImage: "photo", action: onShowInPhotos)
                        .help("Open this photo in the Photos app. The first time, macOS asks to let DejaVuScreensaver control Photos.")
                    Button("Resume Slideshow from Here", systemImage: "play.fill", action: onResume)
                }
                HStack(spacing: 16) {
                    if let date = metadata.captureDate {
                        Label(date.formatted(date: .long, time: .shortened), systemImage: "calendar")
                    }
                    if let location = metadata.location {
                        Label(location, systemImage: "location.fill")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            } else {
                Text(unavailableReason)
                    .foregroundStyle(.secondary)
            }

            Label(
                "Viewed \(entry.viewedAt.formatted(date: .abbreviated, time: .shortened))",
                systemImage: "clock"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.leading, 14)
    }
}

struct HistoryAssetImage: View {
    let assetIdentifier: String
    let library: PhotoLibraryService
    let targetSize: CGSize

    @State private var image: NSImage?
    @State private var requestID: PHImageRequestID?

    var body: some View {
        ZStack {
            Color.black.opacity(0.88)
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "photo")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear(perform: load)
        .onChange(of: assetIdentifier) { _, _ in load() }
        .onDisappear(perform: cancel)
    }

    private func load() {
        cancel()
        image = nil
        let requestedAssetIdentifier = assetIdentifier
        guard let asset = library.asset(withIdentifier: requestedAssetIdentifier) else { return }
        requestID = library.requestImage(for: asset, targetSize: targetSize) { loadedImage, _ in
            Task { @MainActor in
                guard assetIdentifier == requestedAssetIdentifier else { return }
                image = loadedImage
            }
        }
    }

    private func cancel() {
        if let requestID {
            library.cancelImageRequest(requestID)
        }
        requestID = nil
    }
}
