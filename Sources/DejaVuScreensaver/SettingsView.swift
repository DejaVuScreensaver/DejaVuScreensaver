import AppKit
import Photos
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var softwareUpdate: SoftwareUpdateController
    @ObservedObject private var preferences: PreferencesStore
    @ObservedObject private var photoLibrary: PhotoLibraryService
    @ObservedObject private var viewingHistory: ViewingHistoryStore
    @State private var isShowingAlbumPicker = false
    @State private var isShowingHiddenPhotos = false
    @State private var isShowingFeedback = false
    @State private var isDatePickerPresented = false
    @State private var isShowingLocationPicker = false
    @State private var triedMinimapZoomBelowAnimationMinimum = false
    @State private var isShowingStylePreview = false
    @State private var selectedPane: SettingsPane? = .photos
    @State private var selectedPhotoCount: Int?
    let onShowHistory: () -> Void

    init(model: AppModel, softwareUpdate: SoftwareUpdateController, onShowHistory: @escaping () -> Void) {
        self.model = model
        self.softwareUpdate = softwareUpdate
        preferences = model.preferences
        photoLibrary = model.photoLibrary
        viewingHistory = model.viewingHistory
        self.onShowHistory = onShowHistory
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selectedPane) {
                header
                    .padding(.leading, 4)
                    .padding(.top, 6)
                    .padding(.bottom, 20)
                if showsUpdateAvailable {
                    HStack(spacing: 12) {
                        Text("Software Update\nAvailable")
                            .font(.body.weight(.medium))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        // Like System Settings: a red bubble, and just a white "1" on the blue when selected.
                        Text("1")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(selectedPane == .softwareUpdate ? Color.clear : Color.red, in: Circle())
                            .accessibilityHidden(true)
                    }
                    .padding(.leading, 4)
                    .padding(.vertical, 10)
                    .tag(SettingsPane.softwareUpdate)
                    .accessibilityLabel("Software update available")
                }
                // Metrics measured from System Settings: 20pt icon, 7pt gap, 32pt row pitch, icon 9pt inside the highlight.
                ForEach(SettingsPane.allCases.filter { $0 != .softwareUpdate || !showsUpdateAvailable }) { pane in
                    HStack(spacing: 7) {
                        Image(systemName: pane.systemImage)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(pane.color.gradient, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        Text(pane.title)
                            .lineLimit(1)
                    }
                    .padding(.leading, 4)
                    .frame(height: 24)
                    .tag(pane)
                }
            }
            .frame(minWidth: 250, maxWidth: 250)
            .navigationSplitViewColumnWidth(min: 250, ideal: 250, max: 250)
            .toolbar(removing: .sidebarToggle)
            .safeAreaInset(edge: .bottom) { sidebarFooter }
            .background(FixedSettingsSidebar())
        } detail: {
            // Real toolbar title over a scrolling Form: macOS draws the scroll edge effect, like System Settings.
            Form {
                detail
                // Inside the scroll content so the scroll bar runs full height; a footer-only Section has no panel.
                Section {} footer: {
                    aboutFooter
                        .padding(.top, 16)
                }
            }
            .formStyle(.grouped)
            .toggleStyle(.switch)
            // macOS places the toolbar title ~12pt from the column; the grouped panels start at 20pt. Pull them in to line up.
            .padding(.leading, -8)
            .navigationTitle((selectedPane ?? .photos).title)
        }
        .frame(minWidth: 870, idealWidth: 890, minHeight: 600, idealHeight: 700)
        .sheet(isPresented: $isShowingFeedback) {
            FeedbackView()
        }
        .sheet(isPresented: $isShowingAlbumPicker) {
            AlbumPickerView(model: model)
        }
        .sheet(isPresented: $isShowingHiddenPhotos) {
            HiddenPhotosView(model: model)
        }
        .sheet(isPresented: $isShowingLocationPicker) {
            LocationCenterPickerView(
                initialCoordinate: preferences.value.smartFilter.radiusCenter,
                initialRadiusKilometers: preferences.value.smartFilter.radiusKilometers,
                initialDistanceUnit: preferences.value.smartFilter.distanceUnit
            ) { coordinate, radiusKilometers, distanceUnit in
                preferences.value.smartFilter.radiusCenter = coordinate
                preferences.value.smartFilter.radiusKilometers = radiusKilometers
                preferences.value.smartFilter.distanceUnit = distanceUnit
            }
        }
    }

    private var showsUpdateAvailable: Bool { softwareUpdate.availableVersion != nil }

    @ViewBuilder
    private var detail: some View {
        switch selectedPane ?? .photos {
        case .photos:
            photosSection
            smartFiltersSection
        case .playback: playbackSection
        case .automaticStart: behaviorSection
        case .security: securitySection
        case .softwareUpdate: softwareUpdateSection
        }
    }

    private var softwareUpdateSection: some View {
        Group {
            Section {
                HStack(alignment: .top, spacing: 16) {
                    Image(systemName: "gearshape.2.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.secondary)
                        .frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(softwareUpdate.availableVersion.map { "DejaVuScreensaver \($0)" } ?? "DejaVuScreensaver")
                            .font(.headline)
                        Text(softwareUpdate.availableVersion == nil
                             ? "Check for the latest version of DejaVuScreensaver."
                             : "A new version is available for your Mac.")
                            .foregroundStyle(.secondary)
                        Text("Installed version: \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Button(softwareUpdate.availableVersion == nil ? "Check for Updates…" : "Update Now…") {
                        softwareUpdate.checkForUpdates()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!softwareUpdate.canCheckForUpdates || model.isPresenting || model.lockService.isSessionLocked)
                }
                if softwareUpdate.isUpToDate {
                    Label("You’re up to date!", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .textSelection(.enabled)
                } else if let error = softwareUpdate.lastError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .textSelection(.enabled)
                }
            } footer: {
                if let date = softwareUpdate.lastUpdateCheckDate {
                    Text("Last checked: \(date.formatted(date: .abbreviated, time: .shortened))")
                }
            }
            Section {
                Toggle("Automatically check for updates", isOn: Binding(
                    get: { softwareUpdate.automaticallyChecksForUpdates },
                    set: { softwareUpdate.setAutomaticallyChecksForUpdates($0) }
                ))
            } footer: {
                Text("New updates appear in the sidebar. Downloads and installation start only when you choose to update; the app will need to restart.")
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .scaledToFit()
                .frame(width: 48, height: 48)
                .padding(-5) // app icon artwork has a transparent margin; keep its edge aligned with the pane icons
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("DejaVuScreensaver")
                    .font(.headline)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text("Find it in the menu bar as")
                        .lineLimit(1)
                    Image(systemName: "photo.on.rectangle")
                        .accessibilityLabel("the DejaVuScreensaver menu bar icon")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    private var photosSection: some View {
        Section("Source") {
            HStack {
                Label(authorizationText, systemImage: photoLibrary.canReadLibrary ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(photoLibrary.canReadLibrary ? .green : .orange)
                Spacer()
                if !photoLibrary.canReadLibrary {
                    Button("Grant Access") { model.requestPhotosAccess() }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("Refresh Albums") { photoLibrary.refreshAlbums() }
                }
            }
            Text("Your photos stay on this Mac. DejaVuScreensaver only reads them to show your slideshow — it never uploads, shares or sends them anywhere. The only time it goes online is to check for app updates.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if photoLibrary.canReadLibrary {
                HStack(spacing: 14) {
                    Image(systemName: preferences.value.selectedAlbumIDs.isEmpty ? "photo.stack.fill" : "rectangle.stack.fill")
                        .font(.title2)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(photoSourceTitle)
                            .font(.headline)
                        Text(photoSourceSubtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button("Choose Albums…") {
                        isShowingAlbumPicker = true
                    }
                }

                HStack(spacing: 14) {
                    Image(systemName: "eye.slash")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                        .frame(width: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Hidden from Slideshow (\(preferences.value.hiddenAssetIDs.count))")
                            .font(.headline)
                        Text("Photos you chose “Don’t Show Again” for: press ⌫ during a slideshow, or use Recently Viewed. They stay in Photos.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button("Manage…") {
                        isShowingHiddenPhotos = true
                    }
                    .disabled(preferences.value.hiddenAssetIDs.isEmpty)
                }
            }
        }
    }

    private var smartFiltersSection: some View {
        Section {
            Toggle("Favorites only", isOn: smartFilterFavoriteBinding)
            Toggle("Only photos with location", isOn: smartFilterLocationBinding)

            Picker("Country", selection: smartFilterCountryBinding) {
                Text("Any country").tag("")
                ForEach(OfflinePlaceResolver.shared.countryNames, id: \.self) { country in
                    Text(country).tag(country)
                }
            }

            Toggle("Within a radius", isOn: smartFilterRadiusEnabledBinding)
            if preferences.value.smartFilter.radiusEnabled {
                HStack {
                    Text("Radius")
                    Spacer(minLength: 24)
                    TextField(
                        "Radius",
                        value: smartFilterRadiusBinding,
                        format: .number.precision(.fractionLength(0...2))
                    )
                    .frame(width: 72)
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    Picker("Distance unit", selection: smartFilterDistanceUnitBinding) {
                        ForEach(DistanceUnit.allCases) { unit in
                            Text(unit.symbol).tag(unit)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 96)
                    Text("from")
                        .foregroundStyle(.secondary)
                    Button {
                        isShowingLocationPicker = true
                    } label: {
                        Label(radiusCenterTitle, systemImage: "mappin")
                    }
                    .fixedSize()
                }
            }

            Toggle("Filter by date captured", isOn: smartFilterDateEnabledBinding)
            if preferences.value.smartFilter.captureDateEnabled {
                HStack {
                    Picker("Date Captured", selection: smartFilterDateComparisonBinding) {
                        ForEach(CaptureDateComparison.allCases) { comparison in
                            Text(comparison.title).tag(comparison)
                        }
                    }
                    CalendarDateButton(
                        label: preferences.value.smartFilter.captureDateComparison == .between ? "From" : "Date",
                        selection: smartFilterDateBinding,
                        onPresentationChange: { isDatePickerPresented = $0 }
                    )
                    if preferences.value.smartFilter.captureDateComparison == .between {
                        CalendarDateButton(
                            label: "To",
                            selection: smartFilterEndDateBinding,
                            minimumDate: preferences.value.smartFilter.captureDate,
                            onPresentationChange: { isDatePickerPresented = $0 }
                        )
                    }
                }
            }
        } header: {
            HStack {
                Text("Filters")
                Spacer()
                Button("Reset") { preferences.value.smartFilter = SmartPhotoFilter() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!preferences.value.smartFilter.isAnyEnabled)
                    .help("Turn off every filter and show all photos from the source")
            }
        } footer: {
            if let selectedPhotoCount {
                Text("\(selectedPhotoCount) photo\(selectedPhotoCount == 1 ? "" : "s") selected")
            }
        }
        .task(id: photoCountTaskID) {
            selectedPhotoCount = model.selectedPhotoCount
        }
    }

    private var playbackSection: some View {
        Section {
            LabeledContent("Photo duration") {
                HStack {
                    Stepper(
                        value: intervalBinding,
                        in: 1...30,
                        step: 1
                    ) {
                        Text("\(Int(preferences.value.intervalSeconds)) sec")
                        .monospacedDigit()
                        .frame(width: 70, alignment: .trailing)
                    }
                }
            }
            Picker("Slideshow style", selection: slideshowStyleBinding) {
                ForEach(SlideshowStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.segmented)
            // Shown only right after the style changes, then it plays once and hides.
            if isShowingStylePreview {
                LabeledContent("Preview") {
                    SlideshowStylePreview(preferences: preferences.value) {
                        withAnimation { isShowingStylePreview = false }
                    }
                    .id(preferences.value.slideshowStyle) // restart the demo when the style changes
                }
            }

            Picker("Photo order", selection: preferenceBinding(\.photoOrder)) {
                ForEach(PhotoOrder.allCases) { order in
                    Text(order.title).tag(order)
                }
            }
            .pickerStyle(.segmented)

            Picker("Image sizing", selection: scaleModeBinding) {
                ForEach(PhotoScaleMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Toggle("Show current time", isOn: preferenceBinding(\.showClock))
            if preferences.value.showClock {
                LabeledContent("Position") {
                    Picker("Current time position", selection: clockPositionBinding) {
                        ForEach(ClockPosition.allCases) { position in
                            Text(position.title).tag(position)
                        }
                    }
                    .labelsHidden()
                }
                LabeledContent("Font") {
                    Picker("Current time font", selection: clockStyleBinding) {
                        ForEach(SlideshowClockStyle.allCases) { style in
                            Text(style.title).tag(style)
                        }
                    }
                    .labelsHidden()
                }
                LabeledContent("Current time size") {
                    Picker("Current time size", selection: preferenceBinding(\.clockSize)) {
                        ForEach(SlideshowClockSize.allCases) { size in
                            Text(size.title).tag(size)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
                LabeledContent("Time format") {
                    Picker("Current time format", selection: preferenceBinding(\.clockTimeFormat)) {
                        ForEach(ClockTimeFormat.allCases) { format in
                            Text(format.title).tag(format)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
                Toggle(
                    "Add background behind time",
                    isOn: preferenceBinding(\.showClockBackground)
                )
                LabeledContent("Preview") {
                    clockPreview
                }
            }
            Toggle("Show minimap", isOn: preferenceBinding(\.showMinimap))
            Text("The preview uses an example location. The minimap appears only on photos with location data; use “Only photos with location” in Photos to show only those photos.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if preferences.value.showMinimap {
                // Below 3× there is too little zoom to animate.
                let canAnimateZoom = preferences.value.minimapZoom.rounded() >= 3
                Toggle("Animate minimap zoom", isOn: preferenceBinding(\.animateMinimapZoom))
                    .disabled(!canAnimateZoom && !preferences.value.animateMinimapZoom)
                    .help(canAnimateZoom ? "" : "Set Map zoom to 3× or more to animate it.")
                if (!canAnimateZoom && !preferences.value.animateMinimapZoom)
                    || (triedMinimapZoomBelowAnimationMinimum && preferences.value.animateMinimapZoom) {
                    Text("Set Map zoom to 3× or more to animate it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                LabeledContent("Map zoom") {
                    HStack {
                        // Same 1–30× track either way; while animating the knob stops at 3×.
                        Slider(
                            value: Binding(
                                get: { preferences.value.minimapZoom },
                                set: {
                                    let blocked = preferences.value.animateMinimapZoom && $0 < 3
                                    triedMinimapZoomBelowAnimationMinimum = blocked
                                    preferences.value.minimapZoom = blocked ? 3 : $0
                                }
                            ),
                            in: 1...30
                        ) // no step: macOS 27 draws a tick per step
                            .frame(width: 230)
                        Text("\(Int(preferences.value.minimapZoom.rounded()))×")
                            .monospacedDigit()
                            .frame(width: 55, alignment: .trailing)
                    }
                }
                LabeledContent("Example preview") {
                    WorldMinimap(
                        coordinate: PhotoCoordinate(latitude: 41.9028, longitude: 12.4964),
                        duration: preferences.value.intervalSeconds,
                        size: CGSize(width: 160, height: 80),
                        animateZoom: preferences.value.animateMinimapZoom,
                        maximumZoom: preferences.value.minimapZoom
                    )
                    .id(preferences.value.animateMinimapZoom)
                }
            }
            Toggle("Show location", isOn: preferenceBinding(\.showLocation))
            Toggle("Show capture date", isOn: preferenceBinding(\.showCaptureDate))
            Toggle("Show filename", isOn: preferenceBinding(\.showFilename))
            Toggle("Show photo number and total", isOn: preferenceBinding(\.showPhotoNumber))
            Text(photoOrderHelp)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var photoOrderHelp: String {
        switch preferences.value.photoOrder {
        case .random:
            "Photos are shuffled without immediate repeats. ← goes back through actual history; → advances; Space pauses or resumes."
        case .chronological:
            "Photos play from oldest to newest, then repeat. ← goes back; → advances; Space pauses or resumes."
        case .reverseChronological:
            "Photos play from newest to oldest, then repeat. ← goes back; → advances; Space pauses or resumes."
        }
    }

    private var behaviorSection: some View {
        Section {
            Toggle("Start after this Mac is idle", isOn: preferenceBinding(\.idleEnabled))
            LabeledContent("Idle time") {
                HStack {
                    Slider(value: idleBinding, in: 1...120) // no step: macOS 27 draws a tick per step
                        .frame(width: 230)
                    Text("\(Int(preferences.value.idleMinutes)) min")
                        .monospacedDigit()
                        .frame(width: 55, alignment: .trailing)
                }
            }
            Toggle("Launch DejaVuScreensaver at login", isOn: Binding(
                get: { model.launchAtLoginStatus == .enabled },
                set: { model.setLaunchAtLogin($0) }
            ))
            Text("DejaVuScreensaver uses its own idle timer. The macOS screen saver will appear over DejaVuScreensaver. To avoid switching to another screen saver, disable the macOS screen saver or set it to start later.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var securitySection: some View {
        Section {
            Picker("When someone touches the Mac", selection: exitBehaviorBinding) {
                exitOption("Lock the Mac", "Opens the macOS Lock Screen.").tag(ExitBehavior.lock)
                exitOption("Close the slideshow", "Back to the desktop, no password.").tag(ExitBehavior.close)
                exitOption("Keep playing", "Press Esc to stop.").tag(ExitBehavior.keepPlaying)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
        } header: {
            Text("When someone touches the Mac")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                // Apple only speaks up when something doesn't work.
                if !model.lockService.isAvailable {
                    Label("Locking isn’t available on this Mac.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                Text("← → and Space always browse photos. Your password is handled only by macOS.")
            }
        }
    }

    private func exitOption(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
    }

    /// The three behaviors map onto the two stored preferences.
    private var exitBehaviorBinding: Binding<ExitBehavior> {
        Binding(
            get: {
                if preferences.value.stayOpenUntilEnded { return .keepPlaying }
                return preferences.value.lockOnDisallowedKey ? .lock : .close
            },
            set: {
                preferences.value.stayOpenUntilEnded = $0 == .keepPlaying
                if $0 != .keepPlaying {
                    preferences.value.lockOnDisallowedKey = $0 == .lock
                }
            }
        )
    }

    private var sidebarFooter: some View {
        VStack(spacing: 8) {
            if let reason = settingsStartDisabledReason {
                Label(reason, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
            }

            Button {
                model.startSlideshow()
            } label: {
                Label("Start", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!canStartFromSettings)

            Button {
                onShowHistory()
            } label: {
                Label(
                    "Recently Viewed (\(viewingHistory.entries.count))",
                    systemImage: "clock.arrow.circlepath"
                )
                .frame(maxWidth: .infinity)
            }
        }
        .padding(12)
    }

    private var settingsStartDisabledReason: String? {
        if let reason = model.startDisabledReason {
            return reason
        }
        return selectedPhotoCount == 0
            ? "0 photos selected. Choose a source or adjust the filters."
            : nil
    }

    private var canStartFromSettings: Bool {
        model.canStart && (selectedPhotoCount ?? 0) > 0
    }

    private var photoCountTaskID: PhotoCountTaskID {
        PhotoCountTaskID(
            preferences: preferences.value,
            authorizationStatus: photoLibrary.authorizationStatus
        )
    }

    private var aboutFooter: some View {
        VStack(spacing: 8) {
            Text("v\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"))")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button {
                isShowingFeedback = true
            } label: {
                Label("Feedback — report a bug or request a feature", systemImage: "bubble.left")
            }
            .buttonStyle(FooterLinkButtonStyle())
            .accessibilityHint("Opens the feedback form")

            if let repositoryURL = URL(string: "https://github.com/DejaVuScreensaver/DejaVuScreensaver") {
                Link(destination: repositoryURL) {
                    Label(
                        "Open source — view or contribute on GitHub",
                        systemImage: "chevron.left.forwardslash.chevron.right"
                    )
                }
                .buttonStyle(FooterLinkButtonStyle())
            }

            if let supportURL = URL(string: "https://ko-fi.com/feedpietropizza") {
                Link(destination: supportURL) {
                    Text("Enjoying the app? Please feed me 🍕")
                }
                .buttonStyle(FooterLinkButtonStyle())
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity)
        .disabled(isDatePickerPresented)
    }

    private var authorizationText: String {
        switch photoLibrary.authorizationStatus {
        case .authorized: "Full Photos access granted"
        case .limited: "Limited Photos access granted"
        case .denied: "Photos access denied"
        case .restricted: "Photos access restricted"
        case .notDetermined: "Photos access required"
        @unknown default: "Unknown Photos access state"
        }
    }

    private var clockPreview: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(preferences.value.clockTimeFormat.string(from: context.date))
                .font(preferences.value.clockStyle.font(
                    size: 34 * preferences.value.clockSize.multiplier
                ))
                .monospacedDigit()
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.9), radius: 6)
                .padding(.horizontal, preferences.value.showClockBackground ? 15 : 0)
                .padding(.vertical, preferences.value.showClockBackground ? 7 : 0)
                .background {
                    if preferences.value.showClockBackground {
                        Capsule().fill(.black.opacity(0.42))
                    }
                }
        }
        .frame(width: 190, height: 76)
        .background(
            Color(white: 0.16),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .accessibilityLabel("Current time preview")
    }

    private var photoSourceTitle: String {
        let count = preferences.value.selectedAlbumIDs.count
        return count == 0 ? "All Photos" : "\(count) album\(count == 1 ? "" : "s") selected"
    }

    private var photoSourceSubtitle: String {
        guard !preferences.value.selectedAlbumIDs.isEmpty else {
            return "Entire Photos library"
        }
        let names = photoLibrary.albums
            .filter { preferences.value.selectedAlbumIDs.contains($0.id) }
            .map(\.title)
        return names.isEmpty ? "Duplicates are removed automatically" : names.joined(separator: ", ")
    }

    private var intervalBinding: Binding<Double> {
        Binding(
            get: { preferences.value.intervalSeconds },
            set: {
                let clamped = min(30, max(1, $0.rounded()))
                preferences.value.intervalSeconds = clamped
                model.slideshow.updateInterval(clamped)
            }
        )
    }

    private var idleBinding: Binding<Double> {
        Binding(
            get: { preferences.value.idleMinutes },
            set: { preferences.value.idleMinutes = $0.rounded() }
        )
    }

    private var scaleModeBinding: Binding<PhotoScaleMode> {
        Binding(
            get: { preferences.value.scaleMode },
            set: { preferences.value.scaleMode = $0 }
        )
    }

    private var slideshowStyleBinding: Binding<SlideshowStyle> {
        Binding(
            get: { preferences.value.slideshowStyle },
            set: {
                preferences.value.slideshowStyle = $0
                withAnimation { isShowingStylePreview = true }
            }
        )
    }

    private var clockPositionBinding: Binding<ClockPosition> {
        Binding(
            get: { preferences.value.clockPosition },
            set: { preferences.value.clockPosition = $0 }
        )
    }

    private var clockStyleBinding: Binding<SlideshowClockStyle> {
        Binding(
            get: { preferences.value.clockStyle },
            set: { preferences.value.clockStyle = $0 }
        )
    }

    private var smartFilterFavoriteBinding: Binding<Bool> {
        Binding(
            get: { preferences.value.smartFilter.favoriteEnabled },
            set: { preferences.value.smartFilter.favoriteEnabled = $0 }
        )
    }

    private var smartFilterLocationBinding: Binding<Bool> {
        Binding(
            get: { preferences.value.smartFilter.locationEnabled },
            set: { preferences.value.smartFilter.locationEnabled = $0 }
        )
    }

    private var smartFilterCountryBinding: Binding<String> {
        Binding(
            get: { preferences.value.smartFilter.countryName ?? "" },
            set: { preferences.value.smartFilter.countryName = $0.isEmpty ? nil : $0 }
        )
    }

    private var smartFilterRadiusEnabledBinding: Binding<Bool> {
        Binding(
            get: { preferences.value.smartFilter.radiusEnabled },
            set: { preferences.value.smartFilter.radiusEnabled = $0 }
        )
    }

    private var smartFilterRadiusBinding: Binding<Double> {
        Binding(
            get: {
                preferences.value.smartFilter.distanceUnit.displayedDistance(
                    forKilometers: preferences.value.smartFilter.radiusKilometers
                )
            },
            set: {
                let kilometers = preferences.value.smartFilter.distanceUnit
                    .kilometers(forDisplayedDistance: $0)
                preferences.value.smartFilter.radiusKilometers = min(20_000, max(1, kilometers))
            }
        )
    }

    private var smartFilterDistanceUnitBinding: Binding<DistanceUnit> {
        Binding(
            get: { preferences.value.smartFilter.distanceUnit },
            set: { preferences.value.smartFilter.distanceUnit = $0 }
        )
    }

    private var radiusCenterTitle: String {
        let coordinate = preferences.value.smartFilter.radiusCenter
        return OfflinePlaceResolver.shared.name(for: coordinate)
            ?? String(format: "%.4f, %.4f", coordinate.latitude, coordinate.longitude)
    }

    private var smartFilterDateEnabledBinding: Binding<Bool> {
        Binding(
            get: { preferences.value.smartFilter.captureDateEnabled },
            set: { preferences.value.smartFilter.captureDateEnabled = $0 }
        )
    }

    private var smartFilterDateComparisonBinding: Binding<CaptureDateComparison> {
        Binding(
            get: { preferences.value.smartFilter.captureDateComparison },
            set: { preferences.value.smartFilter.captureDateComparison = $0 }
        )
    }

    private var smartFilterDateBinding: Binding<Date> {
        Binding(
            get: { preferences.value.smartFilter.captureDate },
            set: { preferences.value.smartFilter.captureDate = Calendar.current.startOfDay(for: $0) }
        )
    }

    private var smartFilterEndDateBinding: Binding<Date> {
        Binding(
            get: { preferences.value.smartFilter.periodEndDate },
            set: { preferences.value.smartFilter.captureEndDate = Calendar.current.startOfDay(for: $0) }
        )
    }

    private func preferenceBinding<Value>(
        _ keyPath: WritableKeyPath<AppPreferences, Value>
    ) -> Binding<Value> {
        Binding(
            get: { preferences.value[keyPath: keyPath] },
            set: { preferences.value[keyPath: keyPath] = $0 }
        )
    }
}

private struct PhotoCountTaskID: Equatable {
    let preferences: AppPreferences
    let authorizationStatus: PHAuthorizationStatus
}

private struct FooterLinkButtonStyle: ButtonStyle {
    @State private var isHovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isHovering ? Color.accentColor : Color.secondary)
            .underline(isHovering)
            .opacity(configuration.isPressed ? 0.65 : 1)
            .onHover { isHovering in
                self.isHovering = isHovering
                (isHovering ? NSCursor.pointingHand : NSCursor.arrow).set()
            }
    }
}

private enum ExitBehavior: Hashable {
    case lock, close, keepPlaying
}

private enum SettingsPane: CaseIterable, Identifiable {
    case photos, playback, automaticStart, security, softwareUpdate

    var id: Self { self }

    var title: String {
        switch self {
        case .photos: "Photos"
        case .playback: "Playback"
        case .automaticStart: "Automatic Start"
        case .security: "Lock & Exit"
        case .softwareUpdate: "Software Update"
        }
    }

    var systemImage: String {
        switch self {
        case .photos: "photo.fill"
        case .playback: "play.fill"
        case .automaticStart: "clock.fill"
        case .security: "lock.fill"
        case .softwareUpdate: "gearshape.fill"
        }
    }

    var color: Color {
        switch self {
        case .photos: .orange
        case .playback: .green
        case .automaticStart: .indigo
        case .security: .blue
        case .softwareUpdate: .gray
        }
    }
}

private struct HiddenPhotosView: View {
    @ObservedObject private var preferences: PreferencesStore
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<String> = []
    @State private var anchor: String?
    let model: AppModel

    init(model: AppModel) {
        self.model = model
        preferences = model.preferences
    }

    private var ids: [String] { preferences.value.hiddenAssetIDs }

    private func click(_ id: String) {
        let flags = NSEvent.modifierFlags
        (selection, anchor) = FinderSelection.click(
            id, in: ids, selection: selection, anchor: anchor,
            shift: flags.contains(.shift), command: flags.contains(.command)
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Hidden from Slideshow")
                    .font(.title2.bold())
                Text("Select photos, then choose Show Again. Your Photos library is never changed.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("Click to select · ⇧-click to select a range · ⌘-click to add or remove · ⌘A to select all")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)

            Divider()

            if ids.isEmpty {
                ContentUnavailableView(
                    "No Hidden Photos",
                    systemImage: "eye",
                    description: Text("Press ⌫ during a slideshow to stop showing the photo on screen.")
                )
                .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 10)], spacing: 10) {
                        ForEach(ids, id: \.self) { id in
                            let isSelected = selection.contains(id)
                            Button {
                                click(id)
                            } label: {
                                HistoryAssetImage(
                                    assetIdentifier: id,
                                    library: model.photoLibrary,
                                    targetSize: CGSize(width: 240, height: 200)
                                )
                                .frame(height: 100)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 8)
                                        .strokeBorder(Color.accentColor, lineWidth: isSelected ? 3 : 0)
                                }
                                .overlay(alignment: .topTrailing) {
                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.title3)
                                            .foregroundStyle(.white, Color.accentColor)
                                            .padding(6)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(model.photoLibrary.metadata(forAssetIdentifier: id)?.filename ?? "Unavailable photo")
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                    .padding(20)
                }
            }

            Divider()

            HStack {
                // Like Finder: Select All ⌘A, Deselect All ⌥⌘A.
                let allSelected = !ids.isEmpty && selection.count == ids.count
                Button(allSelected ? "Deselect All" : "Select All") {
                    selection = allSelected ? [] : Set(ids)
                    anchor = nil
                }
                .keyboardShortcut("a", modifiers: allSelected ? [.command, .option] : .command)
                .help(allSelected ? "Deselect all photos (⌥⌘A)" : "Select all photos (⌘A)")
                .disabled(ids.isEmpty)
                if !selection.isEmpty {
                    Text("\(selection.count) selected")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                Button("Show Again") {
                    preferences.value.hiddenAssetIDs.removeAll { selection.contains($0) }
                    selection = []
                    anchor = nil
                }
                .disabled(selection.isEmpty)
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(20)
        }
        .frame(width: 640, height: 520)
    }
}

/// Finder-style click selection over an ordered list: click = only this,
/// ⌘-click = add or remove one, ⇧-click = add the range from the last plain or ⌘ click.
enum FinderSelection {
    static func click(
        _ id: String,
        in ids: [String],
        selection: Set<String>,
        anchor: String?,
        shift: Bool,
        command: Bool
    ) -> (selection: Set<String>, anchor: String?) {
        if shift, let anchor, let from = ids.firstIndex(of: anchor), let to = ids.firstIndex(of: id) {
            return (selection.union(ids[min(from, to)...max(from, to)]), anchor)
        }
        if command {
            return (selection.symmetricDifference([id]), id)
        }
        return ([id], id)
    }
}

private struct AlbumPickerView: View {
    @ObservedObject private var preferences: PreferencesStore
    @ObservedObject private var photoLibrary: PhotoLibraryService
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var selectedPhotoCount: Int?
    let model: AppModel

    init(model: AppModel) {
        self.model = model
        preferences = model.preferences
        photoLibrary = model.photoLibrary
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("Choose Albums")
                .font(.title2.bold())
                .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)

            Divider()

            VStack(spacing: 16) {
                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search albums", text: $search)
                        .textFieldStyle(.plain)
                    if !search.isEmpty {
                        Button {
                            search = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 9))

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        albumRow(
                            title: "All Photos",
                            subtitle: "Entire Photos library",
                            systemImage: "photo.stack",
                            selected: preferences.value.selectedAlbumIDs.isEmpty,
                            action: model.useAllPhotos
                        )

                        if !userAlbums.isEmpty {
                            albumSection("Albums", albums: userAlbums)
                        }
                        if !smartAlbums.isEmpty {
                            albumSection("Built-in Smart Albums", albums: smartAlbums)
                        }
                        if filteredAlbums.isEmpty {
                            ContentUnavailableView.search(text: search)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 40)
                        }
                    }
                    .padding(2)
                }
                .frame(maxHeight: .infinity)
            }
            .padding(20)

            Divider()

            HStack {
                Button {
                    photoLibrary.refreshAlbums()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                if let selectedPhotoCount {
                    Text("\(selectedPhotoCount) photo\(selectedPhotoCount == 1 ? "" : "s") selected")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .padding(.leading, 8)
                        .help("Photos the slideshow will show: the chosen albums, after Filters and without hidden photos")
                }
                Spacer()
                Text("Changes are saved automatically")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(20)
        }
        .frame(minWidth: 600, idealWidth: 660, minHeight: 620, idealHeight: 720)
        .task(id: preferences.value) {
            selectedPhotoCount = model.selectedPhotoCount
        }
    }

    private var filteredAlbums: [AlbumSource] {
        guard !search.isEmpty else { return photoLibrary.albums }
        return photoLibrary.albums.filter {
            $0.title.localizedCaseInsensitiveContains(search)
        }
    }

    private var userAlbums: [AlbumSource] {
        filteredAlbums.filter { $0.kind == .user }
    }

    private var smartAlbums: [AlbumSource] {
        filteredAlbums.filter { $0.kind == .smart }
    }

    private func albumSection(_ title: String, albums: [AlbumSource]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            ForEach(albums) { album in
                albumRow(
                    title: album.title,
                    subtitle: album.kind == .user ? "Album" : "Provided by Photos",
                    systemImage: album.kind == .user ? "rectangle.stack" : "gearshape",
                    selected: preferences.value.selectedAlbumIDs.contains(album.id)
                ) { model.toggleAlbum(album.id) }
            }
        }
    }

    private func albumRow(
        title: String,
        subtitle: String,
        systemImage: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                Image(systemName: systemImage)
                    .frame(width: 24)
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(12)
            .contentShape(Rectangle())
            .background(
                selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.035),
                in: RoundedRectangle(cornerRadius: 10)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .stroke(selected ? Color.accentColor.opacity(0.35) : .clear)
            }
        }
        .buttonStyle(.plain)
    }
}
