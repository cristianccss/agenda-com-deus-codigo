import SwiftUI

enum Theme {
    static let gold = Color(red: 0.96, green: 0.78, blue: 0.40)
    static let panel = Color(white: 0.09)
    static let card = Color(white: 0.15)
}

/// Slider com título, valor e reset por toque duplo no título.
struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var format: String = "%.0f"
    var resetValue: Double = 0
    let onBegin: () -> Void
    let onEnd: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 86, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { onBegin(); value = resetValue; onEnd() }
            Slider(value: $value, in: range) { editing in
                if editing { onBegin() } else { onEnd() }
            }
            .tint(Theme.gold)
            Text(String(format: format, value))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(abs(value - resetValue) < 0.0001 ? .gray : Theme.gold)
                .frame(width: 42, alignment: .trailing)
        }
        .frame(height: 30)
    }
}

extension EditorModel {
    func row(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double> = -100...100,
             format: String = "%.0f", reset: Double = 0) -> SliderRow {
        SliderRow(title: title, value: value, range: range, format: format, resetValue: reset,
                  onBegin: { self.beginEdit() }, onEnd: { self.endEdit() })
    }
}

/// Seletor de abas da parte inferior.
struct TabButton: View {
    let title: String
    let symbol: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 17))
                Text(title).font(.system(size: 10, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(selected ? Theme.gold : .gray)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }
}
