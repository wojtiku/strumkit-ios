import SwiftUI

struct AudioDiagnosticsView: View {
    let viewModel: TunerViewModel
    #if DEBUG
    @State private var recording: URL?
    #endif

    var body: some View {
        Form {
            Section("Microphone & Diagnostics") {
                ProgressView(value: min(1, max(0, viewModel.diagnostics.level * 10))) {
                    LabeledContent("Input Level", value: "\(Int(min(100, max(0, viewModel.diagnostics.level * 1000))))%")
                        .font(.caption)
                }
                .tint(TunerTheme.label)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Input level")
                .accessibilityValue("\(Int(min(100, max(0, viewModel.diagnostics.level * 1000)))) percent")

                LabeledContent("Capture Engine", value: "AVAudioEngine (.measurement)")
                LabeledContent("Sample Rate", value: "\(Int(viewModel.diagnostics.sampleRate)) Hz")
                LabeledContent("Analysis Latency", value: String(format: "%.1f ms", viewModel.diagnostics.analysisMs))
                LabeledContent("Status", value: viewModel.engineStatus.displayTitle)

                let input = viewModel.inputLevel
                LabeledContent("Measured input RMS", value: String(format: "%.7f", input.rms))
                LabeledContent("Measured input peak", value: String(format: "%.7f", input.peak))
                LabeledContent("Windows analysed", value: "\(input.frames)")
                LabeledContent("Fell behind", value: "\(viewModel.diagnostics.overloads) times")
                if viewModel.diagnostics.overloads > 0 {
                    Label("Analysis is slower than the audio, and some of it was thrown away. Readings will be late or missing.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                }
                if input.frames > 30 && input.peak < 1e-5 {
                    Label("The capture tap is delivering silence. No detector can hear anything until real audio reaches it — this is an input problem, not an algorithm problem.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                }
            }
            #if DEBUG
            Section {
                Button("Keep the last \(Int(RecentAudio.seconds)) seconds") { recording = viewModel.saveRecentAudio() }
                if let recording {
                    ShareLink(item: recording) { Text("Share \(recording.lastPathComponent)") }
                }
            } footer: {
                Text("Development builds only. When a reading looks wrong, keep the sound that caused it. It stays on this device unless you share it.")
            }
            #endif
        }
        .scrollContentBackground(.hidden)
        .background(TunerTheme.background)
        .navigationTitle("Audio diagnostics")
        .navigationBarTitleDisplayMode(.inline)
    }
}
