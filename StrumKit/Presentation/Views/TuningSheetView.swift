import SwiftUI

struct TuningSheetView: View {
    @Bindable var viewModel: TunerViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var detent: PresentationDetent = .large

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Instrument", selection: Binding(
                    get: { viewModel.config.instrument },
                    set: { viewModel.setInstrument($0) }
                )) {
                    ForEach(InstrumentCategory.allCases) { instrument in
                        Text(instrument.label).tag(instrument)
                    }
                }
                .pickerStyle(.segmented)
                .frame(minHeight: 44)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)

                ScrollViewReader { proxy in
                    Form {
                        Section {
                            ForEach(TunerPresentation.tuningRows(config: viewModel.config,
                                customMidi: viewModel.preferences.customMidi(for: viewModel.config.instrument))) { row in
                                Button {
                                    viewModel.setTuningPreset(id: row.id)
                                    if row.id == Tuning.customTuningId {
                                        detent = .large
                                        revealCustomStrings(proxy)
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(row.name).font(.body)
                                            Text(row.subtitle)
                                                .font(.footnote)
                                                .foregroundStyle(TunerTheme.secondaryLabel)
                                        }
                                        Spacer(minLength: 0)
                                        if row.selected {
                                            Image(systemName: "checkmark")
                                                .font(.body.weight(.semibold))
                                                .accessibilityHidden(true)
                                        }
                                    }
                                    .frame(minHeight: 44, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(row.selected ? [.isSelected] : [])
                                .id(row.id)
                            }
                        }

                        if viewModel.config.tuningId == Tuning.customTuningId {
                            Section("Custom strings") {
                                ForEach(TunerPresentation.customStringRows(config: viewModel.config,
                                                                           targets: viewModel.targets)) { row in
                                    Stepper(value: Binding(
                                        get: { row.midi },
                                        set: { viewModel.updateCustomMidi(stringIndex: row.id, midi: $0) }
                                    ), in: TunerConstants.customMidiMin...TunerConstants.customMidiMax) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("String \(row.target.number)")
                                            Text(row.target.note).font(.body.weight(.semibold).monospacedDigit())
                                        }
                                    }
                                    .frame(minHeight: 44)
                                    .accessibilityLabel("String \(row.target.number)")
                                    .accessibilityValue(row.target.note)
                                    .id(row.id)
                                }
                            }
                        }
                    }
                    .contentMargins(.top, 0)
                    .scrollContentBackground(.hidden)
                    // The list is longer than the sheet: open it where the player's choice is.
                    .onAppear {
                        if viewModel.config.tuningId == Tuning.customTuningId {
                            revealCustomStrings(proxy)
                        } else {
                            proxy.scrollTo(viewModel.config.tuningId, anchor: .center)
                        }
                    }
                }
            }
            .background(TunerTheme.background)
            .foregroundStyle(TunerTheme.label)
            .navigationTitle("Tuning")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.frame(minWidth: 44, minHeight: 44)
                }
            }
        }
        .tint(TunerTheme.label)
        .preferredColorScheme(.dark)
        .presentationDetents(viewModel.config.tuningId == Tuning.customTuningId ? [.large] : [.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
    }

    /// The editor sits below every **Preset**, off the bottom of the screen, so choosing
    /// Custom would otherwise look as if it had done nothing.
    private func revealCustomStrings(_ proxy: ScrollViewProxy) {
        // The section is only in the list after the choice has been rendered.
        Task { @MainActor in
            withAnimation(reduceMotion ? nil : .default) {
                proxy.scrollTo(viewModel.targets.count - 1, anchor: .bottom)
            }
        }
    }
}
