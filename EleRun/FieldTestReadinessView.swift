import SwiftUI

struct FieldTestReadinessView: View {
    @Binding var chestConcern: Bool
    @Binding var faintingConcern: Bool
    @Binding var medicalConcern: Bool
    var concernText = "Get medical advice before this hard test; for severe symptoms now, seek urgent help."
    @State var expanded = false

    var body: some View {
        DisclosureGroup("Short readiness check (optional)", isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 14) {
                Group {
                    Toggle("Chest discomfort with activity or at rest?", isOn: $chestConcern)
                    Toggle("Unexplained fainting or dizziness?", isOn: $faintingConcern)
                    Toggle("A condition or clinician’s advice that limits hard exercise?", isOn: $medicalConcern)
                }.tint(RunStyle.orange).padding(.trailing, 2) // The group clips at its edge.
                Text(hasConcern
                     ? concernText
                     : "A short prompt, not the full PAR-Q+ or medical clearance.")
                    .font(.footnote).foregroundStyle(.secondary)
            }.padding(.top, 12)
        }
        .font(RunType.subheadline).tint(RunStyle.primaryText)
        .emberCard()
    }
    private var hasConcern: Bool { chestConcern || faintingConcern || medicalConcern }
}
