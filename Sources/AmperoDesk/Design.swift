import SwiftUI

enum Palette {
    static let background = Color(red: 0.055, green: 0.062, blue: 0.085)
    static let sidebar = Color(red: 0.075, green: 0.083, blue: 0.115)
    static let panel = Color(red: 0.095, green: 0.105, blue: 0.145)
    static let panelRaised = Color(red: 0.125, green: 0.138, blue: 0.185)
    static let stroke = Color.white.opacity(0.075)
    static let text = Color(red: 0.94, green: 0.95, blue: 0.98)
    static let muted = Color(red: 0.60, green: 0.64, blue: 0.73)
    static let accent = Color(red: 1.0, green: 0.50, blue: 0.22)
    static let accentSoft = Color(red: 1.0, green: 0.50, blue: 0.22).opacity(0.16)
    static let teal = Color(red: 0.25, green: 0.82, blue: 0.76)
    static let tealSoft = Color(red: 0.25, green: 0.82, blue: 0.76).opacity(0.14)
    static let violet = Color(red: 0.63, green: 0.55, blue: 1.0)
    static let red = Color(red: 1.0, green: 0.38, blue: 0.42)
    static let green = Color(red: 0.36, green: 0.85, blue: 0.55)
}

struct Panel<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Palette.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Palette.stroke, lineWidth: 1)
            )
    }
}

struct SectionTitle: View {
    let title: String
    var subtitle: String? = nil
    var icon: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.accent)
            }
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold))
                .tracking(1.3)
                .foregroundStyle(Palette.text.opacity(0.9))
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 0)
        }
    }
}

struct PillButtonStyle: ButtonStyle {
    var color: Color = Palette.accent
    var filled: Bool = true
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 11 : 12, weight: .semibold))
            .foregroundStyle(filled ? Color.black.opacity(0.86) : color)
            .padding(.horizontal, compact ? 10 : 13)
            .padding(.vertical, compact ? 5 : 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(filled ? color.opacity(configuration.isPressed ? 0.72 : 1.0) : color.opacity(configuration.isPressed ? 0.24 : 0.11))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(filled ? Color.clear : color.opacity(0.35), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.9 : 1)
    }
}

struct SmallToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 8) {
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(configuration.isOn ? Palette.accent : Color.white.opacity(0.13))
                        .frame(width: 32, height: 19)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 15, height: 15)
                        .padding(2)
                }
                configuration.label
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.text)
            }
        }
        .buttonStyle(.plain)
    }
}

struct StatusDot: View {
    let color: Color
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .shadow(color: color.opacity(0.8), radius: 4)
    }
}

struct Tag: View {
    let text: String
    var color: Color = Palette.muted

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.13)))
            .overlay(Capsule().stroke(color.opacity(0.25), lineWidth: 1))
    }
}

struct EmptyHint: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(Palette.muted.opacity(0.8))
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.text)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .padding(.horizontal, 12)
    }
}

struct LogPanel: View {
    @ObservedObject var midi: StompMIDI
    var height: CGFloat = 190

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionTitle(title: "MIDI log", icon: "waveform.path")
                    Spacer()
                    Toggle("Auto log", isOn: $midi.autoLog)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                    Button("Clear") { midi.log.removeAll() }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                }
                if midi.log.isEmpty {
                    Text("Sent and received MIDI messages will appear here.")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 5) {
                            ForEach(midi.log) { entry in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(entry.direction)
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(entry.direction == "IN" ? Palette.teal : (entry.direction == "OUT" ? Palette.accent : Palette.muted))
                                        .frame(width: 36, alignment: .leading)
                                    Text(entry.text)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(Palette.text.opacity(0.9))
                                        .textSelection(.enabled)
                                        // Show the whole packet: long lines wrap, they are not cut.
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                    Text(entry.time, style: .time)
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(Palette.muted.opacity(0.7))
                                }
                            }
                        }
                    }
                    .frame(height: height - 58)
                }
            }
        }
        .frame(height: height)
    }
}
