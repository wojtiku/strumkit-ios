import SwiftUI

/// Calibration, display tolerance, and access to audio diagnostics.
struct SettingsView: View {
    @Bindable var viewModel: TunerViewModel
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .caption2) private var presetWidth = 64.0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: Binding(
                        get: { viewModel.config.a4 },
                        set: { viewModel.updateA4($0) }
                    ), in: TunerConstants.minCalibrationHz...TunerConstants.maxCalibrationHz, step: 1) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("A4")
                            Text("\(Int(viewModel.config.a4)) Hz")
                        }
                        .monospacedDigit()
                    }
                    .frame(minHeight: 44)
                    .accessibilityLabel("Calibration, A4")
                    .accessibilityValue("\(Int(viewModel.config.a4)) hertz")

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: presetWidth), spacing: 8)], spacing: 8) {
                        ForEach(TunerPresentation.calibrationPresets) { preset in
                            let selected = viewModel.config.a4 == preset.hz
                            Button { viewModel.updateA4(preset.hz) } label: {
                                VStack(spacing: 2) {
                                    Text("\(Int(preset.hz))").font(.subheadline.weight(.semibold).monospacedDigit())
                                    Text(preset.name).font(.caption2)
                                }
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .padding(.vertical, 4)
                                .foregroundStyle(selected ? TunerTheme.background : TunerTheme.label)
                                .background(selected ? TunerTheme.label : TunerTheme.tick,
                                            in: RoundedRectangle(cornerRadius: 12))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(preset.name), \(Int(preset.hz)) hertz")
                            .accessibilityAddTraits(selected ? [.isSelected] : [])
                        }
                    }
                } header: {
                    Text("Calibration")
                } footer: {
                    Text("Sets the pitch of A4. Every string target and reference tone follows it.")
                        .foregroundStyle(TunerTheme.secondaryLabel)
                }

                Section {
                    Picker("In-tune tolerance", selection: Binding(
                        get: { viewModel.precision },
                        set: { if $0 != viewModel.precision { viewModel.togglePrecision() } }
                    )) {
                        Text("Standard ±5¢").tag(false)
                        Text("Fine ±2¢").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 44)
                } header: {
                    Text("In-tune tolerance")
                } footer: {
                    Text("Fine narrows the green zone on the dial and shows tenths of a cent. Good for intonation work, slower for a quick tune-up. Guided still moves on at ±5¢.")
                        .foregroundStyle(TunerTheme.secondaryLabel)
                }

                Section {
                    NavigationLink {
                        AudioDiagnosticsView(viewModel: viewModel)
                    } label: {
                        Text("Audio diagnostics").frame(minHeight: 44)
                    }
                } footer: {
                    Text("Audio stays on your device. Nothing is recorded or uploaded.")
                        .foregroundStyle(TunerTheme.secondaryLabel)
                }
            }
            .scrollContentBackground(.hidden)
            .background(TunerTheme.background)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.frame(minWidth: 44, minHeight: 44)
                }
            }
        }
        .foregroundStyle(TunerTheme.label)
        .tint(TunerTheme.label)
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}
