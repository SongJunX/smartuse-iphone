import SwiftUI

enum Tone {
    static let blue = Color(red: 0.204, green: 0.345, blue: 0.965)
    static let ink = Color(red: 0.071, green: 0.106, blue: 0.204)
    static let muted = Color(red: 0.34, green: 0.39, blue: 0.49)
    static let paper = Color(red: 0.957, green: 0.968, blue: 0.99)
    static let mint = Color(red: 0.25, green: 0.92, blue: 0.78)
}
struct Mark: View {
    var body: some View {
        HStack(alignment: .center, spacing: 2.5) {
            ForEach(0..<5) { n in
                Capsule().fill(n == 4 ? Color(red: 0.14, green: 0.78, blue: 0.64) : Tone.blue)
                    .frame(width: 4.5, height: [10, 22, 31, 21, 10][n])
                    .offset(y: [1,-1,0,2,-1][n])
            }
        }.rotationEffect(.degrees(12)).accessibilityHidden(true)
    }
}

struct VoiceHero: View {
    let listening: Bool
    let toggle: () -> Void
    @Environment(\.accessibilityReduceMotion) var reduced

    var body: some View {
        VStack(spacing: 7) {
            Text(listening ? L10n.t("듣고 있어요", "Listening…") : L10n.t("무엇을 도와드릴까요?", "How can I help?"))
                .font(.system(size: 26, weight: .bold)).tracking(-0.6)
                .foregroundStyle(.white)
            Text(listening ? L10n.t("말을 마치면 명령을 확인할게요", "Pause when you’re done speaking") : L10n.t("마이크를 눌러 말해 보세요", "Tap the microphone to speak"))
                .font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.88))
            ZStack {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !listening || reduced)) { context in
                    let t = listening && !reduced ? context.date.timeIntervalSinceReferenceDate * 3.8 : 0
                    Canvas { ctx, size in
                        let w = size.width, h = size.height
                        for band in 0...1 {
                            for n in 0...30 {
                                var p = Path()
                                let a = Double(n) / 30
                                for i in 0...128 {
                                    let x = Double(i) / 128.0
                                    let phase = x * .pi * 2.65 + a * 1.68 + t * 0.23
                                    let scale = 0.19 + 0.1 * cos(5.1 * x + t + 2.8 * a)
                                    let wave = sin(phase) * scale + (a - 0.5) * 0.21
                                    let v = band == 0 ? wave : -wave * 0.86 + 0.025
                                    let pt = CGPoint(x: x * w, y: (0.5 + v) * h)
                                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                                }
                                let hue = band == 0 ? Tone.mint : Color.white
                                ctx.stroke(p, with: .color(hue.opacity(0.06 + a * a * 0.46)), lineWidth: 0.85)
                            }
                        }
                    }
                }
                Button(action: toggle) {
                    Image(systemName: listening ? "stop.fill" : "mic.fill")
                        .font(.system(size: 33, weight: .semibold))
                        .foregroundStyle(Tone.blue)
                        .frame(width: 82, height: 82)
                        .background(.white, in: Circle())
                        .shadow(color: .indigo.opacity(0.25), radius: 10, y: 6)
                        .padding(8).background(.white.opacity(0.20), in: Circle())
                        .padding(8).background(.white.opacity(0.10), in: Circle())
                        .overlay(Circle().stroke(.white.opacity(0.28)))
                }.buttonStyle(.plain).accessibilityLabel(listening ? L10n.t("듣기 완료", "Finish listening") : L10n.t("음성 명령", "Voice command"))
            }.frame(height: 136)
            HStack(spacing: 6) {
                Circle().fill(Tone.mint).frame(width: 7, height: 7)
                Text(listening ? L10n.t("한국어 인식 중", "Listening in English") : L10n.t("기기 내 음성 인식", "On-device speech recognition")).font(.caption.weight(.medium))
            }.foregroundStyle(.white)
        }
        .padding(.top, 28).padding(.bottom, 19).frame(maxWidth: .infinity)
        .background {
            ZStack {
                LinearGradient(colors: [Color(red: 0.14, green: 0.26, blue: 0.91), Tone.blue,
                                        Color(red: 0.25, green: 0.19, blue: 0.82)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [.cyan.opacity(0.58), .clear], center: .bottomLeading, startRadius: 0, endRadius: 232)
                RadialGradient(colors: [.indigo.opacity(0.66), .clear], center: .topTrailing, startRadius: 0, endRadius: 180)
            }
        }.clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
    }
}

struct CommandBar: View {
    @Binding var text: String
    var placeholder: String
    var submit: () -> Void
    var listening = false
    var mic: (() -> Void)?
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 11) {
            if let mic {
                Button(action: mic) {
                    Image(systemName: listening ? "stop.fill" : "mic.fill").font(.title3).foregroundStyle(Tone.blue)
                        .frame(width: 32, height: 40)
                }.accessibilityLabel(L10n.t("음성 명령", "Voice command"))
            } else {
                Image(systemName: "keyboard").font(.title3).foregroundStyle(Tone.muted).accessibilityHidden(true)
            }
            TextField(placeholder, text: $text, axis: .horizontal)
                .focused($focused).submitLabel(.go).onSubmit { focused = false; submit() }
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .accessibilityIdentifier("command")
            Button { focused = false; submit() } label: {
                Image(systemName: "arrow.up").font(.system(size: 19, weight: .bold))
                    .foregroundStyle(.white).frame(width: 40, height: 40)
                    .background(text.clean.isEmpty ? Tone.ink : Tone.blue, in: Circle())
            }.disabled(text.clean.isEmpty).accessibilityLabel(L10n.t("명령 실행", "Run command")).accessibilityIdentifier("submit")
        }.padding(.vertical, 10).padding(.leading, 17).padding(.trailing, 10)
            .background(.white, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(focused ? Tone.blue : Tone.ink.opacity(0.07)))
    }
}
