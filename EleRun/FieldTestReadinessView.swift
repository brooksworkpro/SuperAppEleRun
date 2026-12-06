import SwiftUI

struct FieldTestReadinessView: View {
    @Binding var chestConcern: Bool
    @Binding var faintingConcern: Bool
    @Binding var medicalConcern: Bool

    var body: some View {
        DisclosureGroup("Short readiness check (optional)") {
            VStack(alignment: .leading, spacing: 14) {
                Toggle("Chest discomfort with activity or at rest?", isOn: $chestConcern)
                Toggle("Unexplained fainting or dizziness?", isOn: $faintingConcern)
                Toggle("A condition or clinician’s advice that limits hard exercise?", isOn: $medicalConcern)
                Text(hasConcern
                     ? "Get medical advice before this hard test; for severe symptoms now, seek urgent help."
                     : "A short prompt, not the full PAR-Q+ or medical clearance.")
                    .font(.footnote).foregroundStyle(.secondary)
            }.padding(.top, 12)
        }
        .font(.subheadline).tint(RunStyle.orange)
        .padding(18).background(.background, in: RoundedRectangle(cornerRadius: 20))
    }
    private var hasConcern: Bool { chestConcern || faintingConcern || medicalConcern }
}
