import SwiftUI

/// The exporter only receives a public landmark, route type and chosen units.
/// It has no reference to the workout, dates, location or profile.
struct ExpeditionPostcard: View {
    let peak: ExpeditionPeak
    let units: RunUnits
    var measure: ExpeditionMeasure = .elevation
    private let ember = Color(hex: 0xFF894F)

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                ExpeditionScene(peak: peak, progress: 1)
                    .frame(width: 400).padding(.top, 18)
                    .frame(width: 360, height: 290).clipped()
                LinearGradient(stops: [.init(color: Color(hex: 0x08080F), location: 0.22),
                                       .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 88)
                HStack(spacing: 6) {
                    Image(systemName: "mountain.2.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(ember)
                    Text("EleRun").font(.system(size: 20, weight: .heavy, design: .rounded)).italic()
                    Spacer()
                    small(String(format: "SUMMIT  %02d / %02d", peak.position, ExpeditionPeak.allCases.count))
                }.padding(.horizontal, 21).padding(.top, 17)
            }
            small("VIRTUAL SUMMIT REACHED").foregroundStyle(ember).padding(.top, 6)
            Text(peak.name).font(.system(size: 34, weight: .bold, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.75).padding(.top, 5)
            Text(measure.achievement(peak, units: units))
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.86)).padding(.top, 4)
            Spacer(minLength: 4)
            small("ELEVATE YOUR RUN").foregroundStyle(ember).padding(.bottom, 21)
        }
        .frame(width: 360, height: 450)
        .foregroundStyle(.white).background(Color(hex: 0x08080F))
        .environment(\.layoutDirection, .leftToRight)
        .environment(\.colorScheme, .dark)
    }

    private func small(_ label: String) -> some View {
        Text(label).font(.system(size: 10, weight: .bold, design: .rounded)).tracking(1.6).lineLimit(1)
    }

    @MainActor func render() -> CGImage? {
        let renderer = ImageRenderer(content: self)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.cgImage
    }
}

struct ExpeditionShareSheet: View {
    let peak: ExpeditionPeak
    let units: RunUnits
    var measure: ExpeditionMeasure = .elevation
    @Environment(\.dismiss) private var dismiss
    @State private var picture: Image?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Space.x16) {
                    if let picture {
                        picture.resizable().scaledToFit().frame(maxWidth: 360)
                            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
                            .accessibilityLabel("Virtual summit reached. \(peak.name), \(measure.achievement(peak, units: units)).")
                        Text("The card shows the summit target. Your route, dates and personal stats stay private.")
                            .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                        ShareLink(item: picture, preview: SharePreview("EleRun · \(peak.name)", image: picture)) {
                            Label("Share image", systemImage: "square.and.arrow.up")
                        }.buttonStyle(ClimbButtonStyle()).accessibilityIdentifier("expedition.shareImage")
                    } else if failed {
                        Button("Try creating the card again") { prepare() }
                    } else {
                        ProgressView("Preparing your card")
                    }
                }.padding(Space.x20)
            }
            .emberScreen().navigationTitle("Summit card").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.task { prepare() }
    }

    private func prepare() {
        guard let rendered = ExpeditionPostcard(peak: peak, units: units, measure: measure).render() else {
            failed = true
            return
        }
        picture = Image(decorative: rendered, scale: 3)
    }
}
