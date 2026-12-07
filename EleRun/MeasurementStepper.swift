import SwiftUI

/// Display conversions only; bindings always retain the journal's canonical units.
enum MeasurementInput: Equatable {
    case number, pulse, height(RunUnits), weight(RunUnits), waist(RunUnits), elevation(RunUnits)

    var scale: Double {
        switch self {
        case .weight(let units): units.weightScale
        case .waist(let units): units.waistScale
        case .elevation(let units): units.elevationScale
        default: 1
        }
    }
    var symbol: String {
        switch self {
        case .number: ""
        case .pulse: "bpm"
        case .height: "cm"
        case .weight(let units): units == .imperial ? "lb" : "kg"
        case .waist(let units): units == .imperial ? "in" : "cm"
        case .elevation(let units): units == .imperial ? "ft" : "m"
        }
    }
    var isFeetAndInches: Bool { self == .height(.imperial) }
    var isWaist: Bool { if case .waist = self { return true }; return false }
    var isWholeNumber: Bool { !isWaist }
}

struct InvalidMeasurementsKey: PreferenceKey {
    static var defaultValue: Set<String> { [] }
    static func reduce(value: inout Set<String>, nextValue: () -> Set<String>) {
        value.formUnion(nextValue())
    }
}

struct MeasurementStepper: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    @Environment(\.emberNight) private var ember
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    var input: MeasurementInput = .number
    var detail: String? = nil
    var focusRequest: Int = 0
    var pulseHero = false
    @ScaledMetric(relativeTo: .largeTitle) private var pulseSize = 96.0
    @State private var text = ""
    @State private var inches = ""
    @State private var prepared = false
    @FocusState private var focus: Int?

    var body: some View {
        let stacked = typeSize.isAccessibilitySize || input.isFeetAndInches
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(spacing: 12))
        Group {
            if pulseHero {
                VStack(spacing: 16) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        numberField($text, index: 0, label: title).frame(maxWidth: 220)
                        Text("bpm").font(.title3).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity)
                    HStack(spacing: 24) {
                        control("minus", change: -step)
                        control("plus", change: step)
                    }
                    if let error = inputError { Text(error).font(.caption).foregroundStyle(.red) }
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    layout {
                        entry
                        HStack(spacing: 12) {
                            control("minus", change: -step)
                            control("plus", change: step)
                        }
                    }
                    if let error = inputError { Text(error).font(.caption).foregroundStyle(.red) }
                    if let detail { Text(detail).font(.caption2).foregroundStyle(.secondary) }
                }.runCard()
            }
        }
        .preference(key: InvalidMeasurementsKey.self, value: inputError == nil ? [] : [title])
        .onAppear { refresh(); prepared = true }
        .onChange(of: text) { _, _ in applyEntry() }
        .onChange(of: inches) { _, _ in applyEntry() }
        .onChange(of: value) { _, _ in if focus == nil { refresh() } }
        .onChange(of: input) { _, _ in refresh() }
        .onChange(of: focusRequest) { _, _ in focus = 0 }
        .onChange(of: focus) { _, newValue in if newValue == nil, inputError == nil { refresh() } }
        .toolbar {
            if focus != nil {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focus = nil }
                }
            }
        }
    }

    private var entry: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                numberField($text, index: 0, label: input.isFeetAndInches ? "\(title), feet" : title)
                Text(input.isFeetAndInches ? "ft" : input.symbol).font(.subheadline).foregroundStyle(.secondary)
                if input.isFeetAndInches {
                    numberField($inches, index: 1, label: "\(title), inches")
                    Text("in").font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func numberField(_ binding: Binding<String>, index: Int, label: String) -> some View {
        TextField("0", text: binding)
            .font(pulseHero ? .system(size: pulseSize, weight: .thin) : .title.weight(.semibold))
            .multilineTextAlignment(pulseHero ? .center : .leading).monospacedDigit().minimumScaleFactor(0.6)
            .frame(minHeight: 56)
            .keyboardType(range.lowerBound < 0 ? .numbersAndPunctuation : input.isWaist ? .decimalPad : .numberPad)
            .focused($focus, equals: index)
            .padding(.vertical, 6).padding(.horizontal, 12)
            .background(pulseHero ? Color.clear : RunStyle.elevated, in: RoundedRectangle(cornerRadius: ember ? Radius.control : 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: ember ? Radius.control : 12, style: .continuous).strokeBorder(pulseHero ? .clear : RunStyle.hairline(scheme), lineWidth: 1))
            .accessibilityLabel(label).accessibilityIdentifier("measurement.\(title).\(index)")
            .formFieldError(inputError, value: binding.wrappedValue)
    }
    private var enteredValue: Double? {
        guard let number = parse(text) else { return nil }
        if input.isFeetAndInches {
            guard number.rounded() == number, let remaining = parse(inches), remaining.rounded() == remaining, (0..<12).contains(remaining) else { return nil }
            return (number * 12 + remaining) * 2.54
        }
        if input.isWholeNumber, number.rounded() != number { return nil }
        if input.isWaist, abs(number * 2 - (number * 2).rounded()) > 0.000001 { return nil }
        return number / input.scale
    }
    private var inputError: String? {
        guard prepared else { return nil }
        guard let number = enteredValue else {
            if input.isWaist { return "Enter a whole number or a half step, such as 32 or 32.5." }
            return input.isFeetAndInches ? "Enter whole feet and inches (inches must be less than 12)." : "Enter a valid whole number."
        }
        // Small tolerance avoids rejecting an exact converted boundary due to floating-point rounding.
        guard number >= range.lowerBound - 0.000001, number <= range.upperBound + 0.000001 else {
            if input.isFeetAndInches {
                return "Enter a height from \(RunUnits.imperial.height(range.lowerBound)) to \(RunUnits.imperial.height(range.upperBound))."
            }
            return "Enter \(formatted(range.lowerBound * input.scale))–\(formatted(range.upperBound * input.scale)) \(input.symbol)."
        }
        return nil
    }
    private func parse(_ source: String) -> Double? {
        let normalized = source.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard !normalized.isEmpty, normalized.allSatisfy({ "0123456789.-".contains($0) }),
              let number = Double(normalized), number.isFinite else { return nil }
        return number
    }
    private func formatted(_ number: Double) -> String {
        let rounded = input.isWaist ? (number * 2).rounded() / 2 : number.rounded()
        return rounded.formatted(.number.grouping(.never).precision(.fractionLength(0...(input.isWaist ? 1 : 0))))
    }
    private func applyEntry() {
        guard prepared, focus != nil, inputError == nil, let number = enteredValue else { return }
        value = min(range.upperBound, max(range.lowerBound, number))
    }
    private func refresh() {
        if input.isFeetAndInches {
            let total = (value / 2.54).rounded()
            let feet = floor(total / 12)
            text = formatted(feet)
            inches = formatted(total - feet * 12)
        } else {
            let quantum = input.isWaist ? 0.5 : 1.0
            let lower = ceil(range.lowerBound * input.scale / quantum) * quantum
            let upper = floor(range.upperBound * input.scale / quantum) * quantum
            let display = min(upper, max(lower, (value * input.scale / quantum).rounded() * quantum))
            text = formatted(display)
        }
    }
    private func control(_ symbol: String, change: Double) -> some View {
        Button {
            focus = nil
            if input.isFeetAndInches {
                let total = (value / 2.54).rounded() + (change > 0 ? 1 : -1)
                value = min(floor(range.upperBound / 2.54), max(ceil(range.lowerBound / 2.54), total)) * 2.54
                refresh()
                return
            }
            let displayed = (value * input.scale / (input.isWaist ? 0.5 : 1)).rounded() * (input.isWaist ? 0.5 : 1)
            let lower = ceil(range.lowerBound * input.scale / (input.isWaist ? 0.5 : 1)) * (input.isWaist ? 0.5 : 1)
            let upper = floor(range.upperBound * input.scale / (input.isWaist ? 0.5 : 1)) * (input.isWaist ? 0.5 : 1)
            value = min(upper, max(lower, displayed + change * input.scale)) / input.scale
            refresh()
        } label: {
            Image(systemName: symbol).font(.title3.weight(.semibold)).foregroundStyle(.primary)
                .frame(width: 56, height: 56).background(RunStyle.raised(scheme), in: Circle())
                .overlay(Circle().strokeBorder(RunStyle.hairline(scheme), lineWidth: 1))
        }.buttonStyle(.feedbackPlain).accessibilityLabel("\(change > 0 ? "Increase" : "Decrease") \(title)")
    }
}
