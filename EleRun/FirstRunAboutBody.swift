import SwiftUI

struct FirstRunAbout: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Bindable var draft: FirstRunDraft
    let back: () -> Void
    let next: () -> Void
    @State private var invalid: Set<String> = []
    @State private var ageFocusRequest = 0
    @FocusState private var nameFocused: Bool
    var body: some View {
        FirstRunPage {
            VStack(alignment: .leading, spacing: 24) {
                FirstRunTopBar(step: 1, back: back)
                FirstRunHeading(title: "Let’s start with you")
                TextField("First name", text: $draft.profile.name)
                    .textContentType(.givenName).textInputAutocapitalization(.words).submitLabel(.next)
                    .focused($nameFocused).onSubmit { nameFocused = false; ageFocusRequest += 1 }
                    .padding(20).frame(minHeight: 56)
                    .background(RunStyle.surface, in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityLabel("First name")
                MeasurementStepper(title: "Age", value: Binding(get: { Double(draft.profile.age) }, set: { draft.profile.age = Int($0) }),
                                   range: 1...120, step: 1, focusRequest: ageFocusRequest)
                comparisonGroup
            }
        } actions: {
            PrimaryButton(title: "Continue", action: next).disabled(!draft.aboutValid || !invalid.isEmpty)
        }
        .onPreferenceChange(InvalidMeasurementsKey.self) { invalid = $0 }
    }
    private var comparisonGroup: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Fitness comparison group").font(.headline)
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                ForEach(ReferenceSex.allCases) { sex in
                    FirstRunPill(title: sex.rawValue, selected: draft.referenceSex == sex) { draft.referenceSex = sex }
                }
            }
            Text("The study’s norms differ for women and men. You can change this later.")
                .font(.footnote).foregroundStyle(RunStyle.secondaryText)
        }
    }
}

struct FirstRunBody: View {
    @Environment(EleRunStore.self) private var store
    @Bindable var draft: FirstRunDraft
    let back: () -> Void
    let next: () -> Void
    @State private var invalid: Set<String> = []
    private var units: RunUnits { store.preferences.units }
    var body: some View {
        FirstRunPage {
            VStack(alignment: .leading, spacing: 24) {
                FirstRunTopBar(step: 2, back: back)
                FirstRunHeading(title: "Your measurements", subtitle: "Waist size is one of the strongest signals in your estimate.")
                health
                measurements
            }
        } actions: {
            PrimaryButton(title: "Continue", action: next).disabled(!invalid.isEmpty || draft.readingHealth)
        }
        .onPreferenceChange(InvalidMeasurementsKey.self) { invalid = $0 }
    }
    @ViewBuilder private var health: some View {
        if store.health.isAvailable {
            VStack(alignment: .leading, spacing: 8) {
                FirstRunHealthButton(title: "Fill from Apple Health", busy: draft.readingHealth) {
                    Task { await draft.fillHealth([.height, .weight, .waist], store: store) }
                }
                Text("Uses your latest height, weight and waist, if you’ve saved them.")
                    .font(.caption).foregroundStyle(RunStyle.secondaryText)
                if let message = draft.bodyHealthMessage { Text(message).font(.footnote).foregroundStyle(RunStyle.secondaryText) }
            }
        }
    }
    private var measurements: some View {
        VStack(spacing: 16) {
            MeasurementStepper(title: "Height", value: $draft.profile.heightCM, range: 100...230,
                               step: units == .imperial ? 2.54 : 1, input: .height(units))
            MeasurementStepper(title: "Weight", value: $draft.profile.weightKG, range: 30...350,
                               step: units == .imperial ? 0.45359237 : 1, input: .weight(units))
            VStack(alignment: .leading, spacing: 10) {
                Label("Waist", systemImage: "ruler").font(.footnote.weight(.semibold)).foregroundStyle(RunStyle.accentText)
                    .padding(.horizontal, 20).padding(.top, 16)
                MeasurementStepper(title: "Waist", value: $draft.profile.waistInches, range: 18...80,
                                   step: units == .imperial ? 0.5 : 0.5 / 2.54, input: .waist(units))
            }
            .background(RunStyle.surface, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(RunStyle.orange.opacity(0.45), lineWidth: 1))
            Text("Measure around your belly button, standing relaxed, after you breathe out.")
                .font(.footnote).foregroundStyle(RunStyle.secondaryText)
        }
    }
}
