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
    var isWholeNumber: Bool { self == .number || self == .pulse }
}

struct InvalidMeasurementsKey: PreferenceKey {
    static var defaultValue: Set<String> { [] }
    static func reduce(value: inout Set<String>, nextValue: () -> Set<String>) {
        value.formUnion(nextValue())
    }
}

struct MeasurementStepper: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    var input: MeasurementInput = .number
    var detail: String? = nil
    @State private var text = ""
    @State private var inches = ""
    @State private var prepared = false
    @FocusState private var focus: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                entry
                control("minus", change: -step)
                control("plus", change: step)
            }
            if let error = inputError { Text(error).font(.caption).foregroundStyle(.red) }
            if let detail { Text(detail).font(.caption2).foregroundStyle(.secondary) }
        }
        .runCard()
        .preference(key: InvalidMeasurementsKey.self, value: inputError == nil ? [] : [title])
        .onAppear { refresh(); prepared = true }
        .onChange(of: text) { _, _ in applyEntry() }
        .onChange(of: inches) { _, _ in applyEntry() }
        .onChange(of: value) { _, _ in if focus == nil { refresh() } }
        .onChange(of: input) { _, _ in refresh() }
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
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 5) {
                numberField($text, index: 0, label: input.isFeetAndInches ? "\(title), feet" : title)
                Text(input.isFeetAndInches ? "ft" : input.symbol).font(.subheadline).foregroundStyle(.secondary)
                if input.isFeetAndInches {
                    numberField($inches, index: 1, label: "\(title), inches")
                    Text("in").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Text("Tap a number to type").font(.caption2).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func numberField(_ binding: Binding<String>, index: Int, label: String) -> some View {
        TextField("0", text: binding)
            .font(.title2.weight(.semibold)).monospacedDigit().minimumScaleFactor(0.6)
            .keyboardType(range.lowerBound < 0 ? .numbersAndPunctuation : .decimalPad)
            .focused($focus, equals: index)
            .padding(.vertical, 6).padding(.horizontal, 5)
            .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 7))
            .accessibilityLabel(label).accessibilityIdentifier("measurement.\(title).\(index)")
    }
    private var enteredValue: Double? {
        guard let number = parse(text) else { return nil }
        if input.isFeetAndInches {
            guard number.rounded() == number, let remaining = parse(inches), (0..<12).contains(remaining) else { return nil }
            return (number * 12 + remaining) * 2.54
        }
        if input.isWholeNumber, number.rounded() != number { return nil }
        return number / input.scale
    }
    private var inputError: String? {
        guard prepared else { return nil }
        guard let number = enteredValue else {
            return input.isFeetAndInches ? "Enter feet and inches (inches must be less than 12)." : "Enter a valid \(input.isWholeNumber ? "whole " : "")number."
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
        number.formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
    }
    private func applyEntry() {
        guard prepared, focus != nil, inputError == nil, let number = enteredValue else { return }
        value = min(range.upperBound, max(range.lowerBound, number))
    }
    private func refresh() {
        if input.isFeetAndInches {
            let total = (value / 2.54 * 100).rounded() / 100
            let feet = floor(total / 12)
            text = formatted(feet)
            inches = formatted(total - feet * 12)
        } else { text = formatted(value * input.scale) }
    }
    private func control(_ symbol: String, change: Double) -> some View {
        Button {
            focus = nil
            value = min(range.upperBound, max(range.lowerBound, value + change))
            refresh()
        } label: {
            Image(systemName: symbol).font(.title3.weight(.semibold)).foregroundStyle(.primary)
                .frame(width: 44, height: 44).background(.primary.opacity(0.065), in: Circle())
        }.buttonStyle(.plain).accessibilityLabel("\(change > 0 ? "Increase" : "Decrease") \(title)")
    }
}
