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
