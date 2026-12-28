import SwiftUI
import QuartzCore

struct TunerView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel = TunerViewModel.live()
    @State private var isShowingSettings = false
    @State private var isShowingTuning = false

    private var activeTarget: StringTarget? {
        guard let index = highlightedStringIndex, viewModel.targets.indices.contains(index) else { return nil }
        return viewModel.targets[index]
    }

    private var highlightedStringIndex: Int? {
        TunerPresentation.highlightedStringIndex(config: viewModel.config, targets: viewModel.targets,
            guidedTargetIndex: viewModel.guidedTargetIndex, reading: viewModel.currentReading)
    }

    private var microphoneProblem: TunerPresentation.MicrophoneProblem? {
        TunerPresentation.microphoneProblem(status: viewModel.engineStatus)
    }

    /// With no microphone there is nothing to lock onto or be guided through, so the
    /// **Strings** do the one thing still possible, as they do in Chromatic: play a tone.
    private var stringsMode: TunerMode {
        microphoneProblem == nil ? viewModel.config.mode : .chromatic
    }

    private var isConfirmed: Bool {
        HeadstockPresentation.confirmed(reading: viewModel.currentReading, target: activeTarget,
                                        precision: viewModel.precision)
    }

    private var tunedTargets: [StringTarget] {
        zip(viewModel.targets, viewModel.guidedProgress).filter(\.1).map(\.0)
    }

    private var allTuned: Bool {
        viewModel.config.mode == .guided && !viewModel.targets.isEmpty
            && tunedTargets.count == viewModel.targets.count
    }

    private var playingTone: StringTarget? {
        guard let index = viewModel.activeToneStringIndex, viewModel.targets.indices.contains(index) else { return nil }
        return viewModel.targets[index]
    }

    private var holdFadeSchedule: AnimationTimelineSchedule {
        .animation(minimumInterval: 1.0 / 30.0, paused: viewModel.currentReading?.freshness != .held)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            TunerScreenContent(showsProblem: microphoneProblem != nil,
                               stringCount: viewModel.targets.count) {
                hero
            } strings: {
                strings
            }
            .backgroundPreferenceValue(HeadstockArtworkBounds.self) { anchor in
                GeometryReader { geometry in
                    if let anchor {
                        let artwork = geometry[anchor]
                        let scale = TunerPresentation.headstockScale(width: artwork.width, height: artwork.height)
                        let nutOffset = 212 * scale
                        let length = TunerPresentation.neckLength(nutY: artwork.minY + nutOffset,
                                                                 modeSwitchTop: geometry.size.height)
                        let drawingHeight = nutOffset + length
                        HeadstockDrawing(count: viewModel.targets.count,
                            selectedIndex: stringsMode == .chromatic ? nil : highlightedStringIndex,
                            isConfirmed: isConfirmed)
                            .frame(width: 150 * scale, height: drawingHeight)
                            .mask(LinearGradient(stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black, location: drawingHeight > 0 ? nutOffset / drawingHeight : 0),
                                .init(color: .clear, location: 1)
                            ], startPoint: .top, endPoint: .bottom))
                            .position(x: artwork.midX, y: artwork.minY + drawingHeight / 2)
                    }
                }
                .clipped()
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            }
            modePicker
        }
        .background(TunerTheme.background.ignoresSafeArea())
        .foregroundStyle(TunerTheme.label)
        .tint(TunerTheme.label)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $isShowingSettings) {
            SettingsView(viewModel: viewModel)
        }
        .sheet(isPresented: $isShowingTuning) {
            TuningSheetView(viewModel: viewModel)
        }
        .task { await viewModel.start() }
        // Both hands are on the instrument, so nobody is touching the screen to keep it lit.
        .onChange(of: viewModel.engineStatus, initial: true) { _, status in
            UIApplication.shared.isIdleTimerDisabled = status == .listening
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                Task { await viewModel.start() }
            case .inactive:
                if viewModel.engineStatus != .requesting { viewModel.stop() }
            case .background:
                viewModel.stop()
            @unknown default:
                break
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: isConfirmed) { _, confirmed in confirmed }
        // A String done in Guided is a bigger event than touching the pitch, and it is felt
        // without looking up from the peg.
        .sensoryFeedback(.success, trigger: tunedTargets.count) { old, new in new > old }
        .onChange(of: viewModel.guidedProgress) { old, new in announceProgress(from: old, to: new) }
    }

    private func announceProgress(from old: [Bool], to new: [Bool]) {
        guard let message = TunerPresentation.guidedAnnouncement(from: old, to: new, targets: viewModel.targets,
                                                                 nextIndex: viewModel.guidedTargetIndex) else { return }
        AccessibilityNotification.Announcement(message).post()
    }

    private var strings: some View {
        HeadstockSelectorView(
            targets: viewModel.targets,
            selectedIndex: highlightedStringIndex,
            mode: stringsMode,
            guidedProgress: viewModel.guidedProgress,
            activeToneIndex: viewModel.activeToneStringIndex,
            isConfirmed: isConfirmed,
            onToggleLock: { viewModel.toggleStringLock(index: $0) },
            onUnlock: { viewModel.unlockString() },
            onSelectGuided: { viewModel.selectGuidedString(index: $0) },
            onPlayTone: { viewModel.playReferenceTone(index: $0) },
            onResetGuided: { viewModel.resetGuidedSession() }
        )
    }

    private var topBar: some View {
        HStack(spacing: 0) {
            Button { isShowingTuning = true } label: {
                HStack(spacing: 6) {
                    Text(TunerPresentation.tuningTitle(instrument: viewModel.config.instrument,
                                                      tuningId: viewModel.config.tuningId))
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Image(systemName: "chevron.down")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 14, height: 14)
                        .foregroundStyle(TunerTheme.secondaryLabel)
                }
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(TunerPresentation.tuningTitle(instrument: viewModel.config.instrument,
                                                             tuningId: viewModel.config.tuningId))
            .accessibilityHint("Opens instrument and tuning choices")
            Spacer(minLength: 8)
            Button { isShowingSettings = true } label: {
                HStack(spacing: 0) {
                    if let notice = TunerPresentation.calibrationNotice(a4: viewModel.config.a4) {
                        Text(notice)
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(TunerTheme.secondaryLabel)
                            .fixedSize()
                            // The tuning's name matters more, and they share one line.
                            .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    }
                    Image(systemName: "slider.horizontal.3")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                        .frame(width: 44, height: 44)
                }
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Settings")
            .accessibilityValue(TunerPresentation.calibrationNotice(a4: viewModel.config.a4).map { "\($0) hertz" } ?? "")
        }
        .buttonStyle(.plain)
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var modePicker: some View {
        Picker("Mode", selection: Binding(
            get: { TunerPresentation.selectedMode(viewModel.config.mode) },
            set: { viewModel.setMode($0) }
        )) {
            Text("Auto").tag(TunerMode.auto)
            Text("Guided").tag(TunerMode.guided)
            Text("Chromatic").tag(TunerMode.chromatic)
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 480, minHeight: 44)
        .padding(.top, 4)
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private var hero: some View {
        if let problem = microphoneProblem {
            TunerMicrophoneProblemView(problem: problem) { Task { await viewModel.start() } }
        } else {
            TimelineView(holdFadeSchedule) { _ in
                TunerDialView(dial: TunerPresentation.dial(
                    reading: viewModel.currentReading,
                    lastTone: viewModel.lastTone,
                    feedback: viewModel.feedbackState,
                    precision: viewModel.precision,
                    selectedTarget: activeTarget,
                    mode: viewModel.config.mode,
                    holdFade: TunerPresentation.holdOpacity(for: viewModel.currentReading, now: CACurrentMediaTime()),
                    readoutCents: viewModel.readoutCents,
                    tuned: Set(tunedTargets),
                    allTuned: allTuned,
                    playingTone: playingTone,
                    status: viewModel.engineStatus
                ), targets: viewModel.targets, mode: viewModel.config.mode)
            }
            .padding(.horizontal, 16)
        }
    }
}

struct TunerMicrophoneProblemView: View {
    let problem: TunerPresentation.MicrophoneProblem
    var onRetry: () -> Void = {}

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: problem.icon)
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(TunerTheme.secondaryLabel)
                .accessibilityHidden(true)
            Text(problem.title).font(.headline)
            Text(problem.explanation)
                .font(.subheadline)
                .foregroundStyle(TunerTheme.secondaryLabel)
            Button(problem.canRetry ? "Try Again" : "Open Settings") {
                if problem.canRetry {
                    onRetry()
                } else if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(.body.weight(.semibold))
            .padding(.horizontal, 28)
            .frame(minHeight: 50)
            .background(TunerTheme.label, in: Capsule())
            .foregroundStyle(TunerTheme.background)
            .padding(.top, 8)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16)
        .fixedSize(horizontal: false, vertical: true)
    }
}
