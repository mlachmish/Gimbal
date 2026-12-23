import SwiftUI
import AppKit

final class PracticeModel: ObservableObject {
    @Published var mode: Mode = .halves
    @Published var position = "Free"
    @Published var screen = ""
    @Published var automatic = true
    @Published var trusted = AXIsProcessTrusted()
    @Published var warning = ""
    @Published var test = ""
    @Published var running = false
    var command: (Command) -> Void = { _ in }
    var runChecks: () -> Void = {}
    var quit: () -> Void = {}
    var close: () -> Void = {}
    func refresh(_ result: Feedback, _ plan: Plan, auto: Bool) {
        mode = plan.mode
        position = result.position
        automatic = auto
        screen = plan.display.name
    }

    func requestAccess() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }
}

private let sea = Color(red: 0.31, green: 0.94, blue: 0.76)
private let ink = Color(red: 0.052, green: 0.08, blue: 0.115)

private struct MapView: View {
    let mode: Mode
    let position: String
    var body: some View {
        GeometryReader { proxy in
            let frames = mode.frames(in: CGRect(origin: .zero, size: proxy.size))
            ForEach(frames.indices, id: \.self) { index in
                let frame = frames[index]
                let selected = position == mode.labels[index] || position == "Maximized"
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(selected ? sea : Color.white.opacity(0.14))
                    .frame(width: max(0, frame.width - 4), height: max(0, frame.height - 4))
                    .position(x: frame.midX, y: frame.midY)
            }
        }
        .padding(3).frame(width: 102, height: 63)
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(.white.opacity(0.38), lineWidth: 1.5))
        .accessibilityElement().accessibilityLabel("Window position").accessibilityValue(mode.rawValue + ", " + position)
    }
}

private struct KeyCap: ButtonStyle {
    let primary: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(maxWidth: .infinity).frame(height: 52)
            .foregroundStyle(primary ? ink : Color.white)
            .background(primary ? sea : Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 11))
            .opacity(configuration.isPressed ? 0.65 : 1)
    }
}

struct PracticeView: View {
    @ObservedObject var model: PracticeModel
    private func control(_ name: String, _ symbol: String, _ key: String, _ command: Command) -> some View {
        Button { model.command(command) } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                Text(name).font(.system(size: 11, weight: .medium))
            }
        }.buttonStyle(KeyCap(primary: name == "Turn right")).help("⌃⌥⌘" + key)
            .accessibilityLabel(name)
    }

    private func transfer(_ direction: Int) -> some View {
        let previous = direction < 0
        let command = Command.display(direction)
        let binding = HotKeys.bindings.first { $0.command == command }
        return Button { model.command(command) } label: {
            HStack(spacing: 6) {
                Image(systemName: previous ? "arrow.left" : "arrow.right")
                Text(previous ? "Prev display" : "Next display")
                Spacer(minLength: 0)
                Text(binding?.text ?? "").foregroundStyle(.secondary)
            }.font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 10).frame(height: 32)
                .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain).help(binding?.title ?? "Move between displays")
            .accessibilityLabel(binding?.title ?? "Move between displays")
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.085, green: 0.15, blue: 0.20), ink],
                           startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            VStack(spacing: 15) {
                HStack(spacing: 9) {
                    Image(systemName: "circle.grid.2x2.fill").foregroundStyle(sea)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("Gimbal").font(.system(size: 18, weight: .bold))
                        Text(AppVersion.current).font(.system(size: 12)).monospacedDigit()
                            .foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button { model.quit() } label: {
                        Image(systemName: "power").font(.system(size: 12, weight: .medium))
                    }.help("Quit Gimbal").buttonStyle(.plain).accessibilityLabel("Quit Gimbal")
                    Text("PRACTICE").font(.system(size: 10, weight: .bold)).tracking(1.5)
                        .foregroundStyle(sea).padding(.horizontal, 10).padding(.vertical, 5)
                        .background(sea.opacity(0.10), in: Capsule())
                }
                HStack(spacing: 17) {
                    MapView(mode: model.mode, position: model.position)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(model.mode.rawValue).font(.system(size: 24, weight: .semibold, design: .rounded))
                        Text(model.screen + "  ·  " + model.position).font(.system(size: 12))
                            .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 7) {
                    control("Turn left", "arrow.counterclockwise", "←", .turn(-1))
                    control("Turn right", "arrow.clockwise", "→", .turn(1))
                    control("Switch", "rectangle.split.2x2", "↓", .toggle)
                    control("Maximize", "arrow.up.left.and.arrow.down.right", "↑", .maximize)
                }.disabled(model.running)
                HStack(spacing: 7) {
                    transfer(-1)
                    transfer(1)
                }.disabled(model.running)
                HStack {
                    Text("⌃⌥⌘  +  ←  →  ↓  ↑").font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(model.automatic ? "Auto layout" : "Reset to auto") { model.command(.reset) }
                        .buttonStyle(.plain).foregroundStyle(sea).disabled(model.running || model.automatic)
                }
                Divider()
                HStack(spacing: 7) {
                    Circle().fill(model.trusted ? sea : .orange).frame(width: 7, height: 7)
                    Text(model.trusted ? "Other apps enabled" : "Practice window only").font(.system(size: 12))
                    Spacer()
                    if !model.trusted {
                        Button("Allow Accessibility…") { model.requestAccess() }.controlSize(.small)
                    } else {
                        Button("Done") { model.close() }.controlSize(.small)
                    }
                }
                HStack(spacing: 8) {
                    Button(model.running ? "Testing…" : "Test displays") { model.runChecks() }
                        .controlSize(.small).disabled(model.running)
                    Text(!model.warning.isEmpty ? model.warning : model.test.isEmpty ? "Moves this window on each display." : model.test)
                        .font(.system(size: 11)).foregroundStyle(model.warning.isEmpty ? .secondary : Color.orange)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }.frame(maxWidth: 366).padding(18)
        }.foregroundStyle(.white).preferredColorScheme(.dark)
    }
}
