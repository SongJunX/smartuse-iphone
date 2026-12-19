import AVFoundation
import CoreTransferable
import ImageIO
import PhotosUI
import SwiftUI
import Vision

/// Reads only the photo the user picks. This view has no connection to the planner or pointer.
struct ScreenshotView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var editing: Bool
    @State private var pickerItem: PhotosPickerItem?
    @State private var source: Source?
    @State private var query: String
    @State private var savedQuery: String?
    @State private var page: ScreenshotPage?
    @State private var hits: [ScreenshotHit] = []
    @State private var index = 0
    @State private var zoomed = false
    @State private var failure: String?
    @State private var voice = AVSpeechSynthesizer()

    private enum Source: Equatable {
        case demo
        case photo(PhotosPickerItem)
    }

    init(initialQuery: String) {
        _query = State(initialValue: initialQuery.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var body: some View {
        NavigationStack {
            GeometryReader { space in
                ScrollView {
                    VStack(spacing: 20) {
                        if let page {
                            results(page, height: max(255, space.size.height - 274))
                        } else if source != nil && failure == nil {
                            ProgressView(L10n.t("기기에서 글자를 찾고 있어요", "Reading text on this iPhone…"))
                            Button(L10n.t("취소", "Cancel")) { reset() }
                        } else {
                            introduction
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, minHeight: space.size.height)
                }
                .scrollDismissesKeyboard(.immediately)
                .privacySensitive()
                .opacity(scenePhase == .active ? 1 : 0)
            }
            .background(ScanStyle.paper.ignoresSafeArea())
            .navigationTitle(L10n.t("화면에서 찾기", "Find in screenshot"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t("닫기", "Close")) { dismiss() }
                }
                if page != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button(L10n.t("처음으로", "Start over"), systemImage: "arrow.counterclockwise") { reset() }
                    }
                }
            }
        }
        .foregroundStyle(ScanStyle.ink)
        .tint(ScanStyle.blue)
        .preferredColorScheme(.light)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            pickerItem = nil
            guard source != .photo(item) else { return }
            reset()
            source = .photo(item)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { voice.stopSpeaking(at: .immediate) }
        }
        .onDisappear { voice.stopSpeaking(at: .immediate) }
        .task(id: source) { await read() }
    }

    private var introduction: some View {
        VStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 25)
                    .fill(ScanStyle.blue.opacity(0.09))
                    .frame(width: 204, height: 138)
                    .rotationEffect(.degrees(-8))
                VStack(alignment: .leading, spacing: 12) {
                    ForEach([88, 128, 66], id: \.self) { length in
                        HStack(spacing: 10) {
                            Circle().fill(length == 128 ? ScanStyle.mint : ScanStyle.ink.opacity(0.12))
                                .frame(width: 19, height: 19)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(length == 128 ? ScanStyle.blue : ScanStyle.ink.opacity(0.12))
                                .frame(width: CGFloat(length), height: 8)
                        }
                        .padding(6)
                        .overlay {
                            if length == 128 {
                                RoundedRectangle(cornerRadius: 9)
                                    .stroke(ScanStyle.blue, lineWidth: 2)
                            }
                        }
                    }
                }
                .padding(18)
                .background(.white, in: RoundedRectangle(cornerRadius: 24))
                .shadow(color: ScanStyle.ink.opacity(0.08), radius: 15, y: 8)
                Image(systemName: "magnifyingglass")
                    .font(.title.weight(.bold)).foregroundStyle(.white)
                    .padding(14).background(ScanStyle.blue, in: Circle())
                    .offset(x: 86, y: 50)
            }
            .accessibilityHidden(true)
            .padding(.bottom, 14)

            Text(failure == nil ? L10n.t("스크린샷 속 글자를 찾아요", "Find text in a screenshot")
                                : L10n.t("사진을 읽지 못했어요", "Couldn’t read this photo"))
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text(failure ?? (query.isEmpty
                ? L10n.t("사진을 고르고 찾고 싶은 말을 입력하면\n화면 어디에 있는지 표시해 드려요.",
                         "Choose a photo and enter a word or phrase to highlight it on the screen.")
                : L10n.t("‘\(String(query.prefix(36)))’ 위치를 찾을 사진을 골라 주세요.",
                         "Choose a photo to look for “\(String(query.prefix(36)))”.")))
                .multilineTextAlignment(.center)
                .foregroundStyle(ScanStyle.secondary)
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label(L10n.t("사진 선택", "Choose photo"), systemImage: "photo.on.rectangle")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(ScanStyle.blue, in: RoundedRectangle(cornerRadius: 17))
                    .foregroundStyle(.white)
            }
            .accessibilityIdentifier("screenshot.pick")
            Button {
                failure = nil
                savedQuery = query
                query = L10n.t("배터리", "Battery")
                source = .demo
            } label: {
                Label(L10n.t("예시 화면으로 연습", "Try a sample screenshot"), systemImage: "play.circle")
                    .font(.headline)
                    .frame(minHeight: 42)
            }
            .accessibilityIdentifier("screenshot.demo")
            Label(L10n.t("선택한 사진은 이 기기에서만 분석하고 저장하거나 전송하지 않아요.",
                         "Smartuse reads photos on this iPhone and never saves or uploads them."), systemImage: "lock.fill")
                .font(.footnote)
                .foregroundStyle(ScanStyle.secondary)
        }
        .padding(.horizontal, 4)
    }

    private func results(_ page: ScreenshotPage, height: CGFloat) -> some View {
        VStack(spacing: 15) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(ScanStyle.blue)
                TextField(L10n.t("찾을 글자 입력", "Word or phrase"), text: $query)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .focused($editing)
                    .submitLabel(.search)
                    .onSubmit { editing = false }
                    .accessibilityIdentifier("screenshot.query")
                if !query.isEmpty {
                    Button(L10n.t("지우기", "Clear"), systemImage: "xmark.circle.fill") { query = "" }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(ScanStyle.secondary)
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(.white, in: RoundedRectangle(cornerRadius: 16))
            .task(id: query) {
                voice.stopSpeaking(at: .immediate)
                hits = []
                index = 0
                zoomed = false
                let matches = await page.find(query)
                guard !Task.isCancelled else { return }
                hits = matches
            }

            Image(decorative: page.image, scale: 1)
                .resizable()
                .scaledToFit()
                .overlay { markers }
                .scaleEffect(magnification.scale, anchor: magnification.anchor)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
                .frame(maxHeight: height)
                .shadow(color: ScanStyle.ink.opacity(0.12), radius: 10, y: 4)
                .accessibilityHidden(true)

            if hits.indices.contains(index) {
                selection(hits[index])
            } else {
                Text(L10n.t("일치하는 글자가 없어요. 더 짧은 단어로 찾아보세요.", "No matches. Try a shorter search."))
                    .font(.subheadline).foregroundStyle(ScanStyle.secondary)
                    .frame(maxWidth: .infinity, minHeight: 76)
            }
            HStack {
                Label(source == .demo ? L10n.t("예시 화면", "Sample") : L10n.t("기기에서 분석", "On device"), systemImage: "lock.fill")
                    .foregroundStyle(ScanStyle.secondary)
                Spacer()
                if !hits.isEmpty {
                    Button(zoomed ? L10n.t("축소", "Zoom out") : L10n.t("확대", "Zoom in"),
                           systemImage: zoomed ? "minus.magnifyingglass" : "plus.magnifyingglass") {
                        zoomed.toggle()
                    }
                    .frame(minHeight: 44)
                    Spacer()
                }
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label(L10n.t("사진 선택", "Photos"), systemImage: "photo")
                }
                .frame(minHeight: 42)
            }
            .font(.subheadline)
        }
    }

    // Scale the photo and its annotations together. Move the selected label to
    // the center when possible without exposing space beyond the image edges.
    private var magnification: (scale: CGFloat, anchor: UnitPoint) {
        guard zoomed, hits.indices.contains(index) else { return (1, .center) }
        let box = hits[index].box
        let scale = min(3, max(1.1, 0.87 / max(box.width, box.height)))
        func anchor(_ p: CGFloat) -> CGFloat { min(1, max(0, (scale * p - 0.5) / (scale - 1))) }
        return (scale, UnitPoint(x: anchor(box.midX), y: anchor(box.midY)))
    }

    private var markers: some View {
        GeometryReader { space in
            let size = space.size
            Canvas { context, _ in
                for (i, hit) in hits.enumerated() {
                    let rect = hit.rect(in: size).insetBy(dx: -3, dy: -2)
                    let outline = Path(roundedRect: rect, cornerRadius: 4)
                    context.fill(outline, with: .color(ScanStyle.mint.opacity(i == index ? 0.32 : 0.12)))
                    context.stroke(outline, with: .color(ScanStyle.blue.opacity(i == index ? 1 : 0.45)),
                                   lineWidth: i == index ? 2.5 : 1)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { point in
                editing = false
                let choices = hits.indices.filter { hits[$0].rect(in: size).insetBy(dx: -12, dy: -10).contains(point) }
                if let closest = choices.min(by: {
                    abs(hits[$0].rect(in: size).midY - point.y) < abs(hits[$1].rect(in: size).midY - point.y)
                }) {
                    if closest == index { zoomed.toggle() }
                    else { choose(closest) }
                }
            }
        }
    }

    private func selection(_ hit: ScreenshotHit) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(hit.text).font(.headline).lineLimit(2)
                Text(hit.position).font(.footnote).foregroundStyle(ScanStyle.secondary)
            }
            Spacer(minLength: 0)
            if hits.count > 1 {
                Button(L10n.t("이전 결과", "Previous match"), systemImage: "chevron.left") { choose(index - 1) }
                    .labelStyle(.iconOnly).frame(minWidth: 32, minHeight: 44)
                Text("\(index + 1)/\(hits.count)").font(.caption.monospacedDigit())
                    .accessibilityLabel(L10n.t("총 \(hits.count)개 중 \(index + 1)번째", "Match \(index + 1) of \(hits.count)"))
                Button(L10n.t("다음 결과", "Next match"), systemImage: "chevron.right") { choose(index + 1) }
                    .labelStyle(.iconOnly).frame(minWidth: 32, minHeight: 44)
            }
            Button {
                voice.stopSpeaking(at: .immediate)
                let message = AVSpeechUtterance(string: L10n.t("화면 \(hit.position)에 있어요.", "\(hit.position)."))
                message.voice = AVSpeechSynthesisVoice(language: L10n.speechID)
                voice.speak(message)
            } label: {
                Image(systemName: "speaker.wave.2.fill")
                    .frame(width: 44, height: 44)
                    .background(ScanStyle.blue.opacity(0.09), in: Circle())
            }
            .accessibilityLabel(L10n.t("위치 듣기", "Read position aloud"))
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
    }

    private func choose(_ number: Int) {
        guard !hits.isEmpty else { return }
        voice.stopSpeaking(at: .immediate)
        index = (number + hits.count) % hits.count
    }

    private func reset() {
        voice.stopSpeaking(at: .immediate)
        if let savedQuery { query = savedQuery }
        savedQuery = nil
        source = nil
        page = nil
        hits = []
        index = 0
        zoomed = false
        failure = nil
    }

    private func read() async {
        guard let source else { return }
        do {
            let image: CGImage?
            switch source {
            case .photo(let item):
                image = try await item.loadTransferable(type: ResizedPhoto.self)?.image
            case .demo:
                let renderer = ImageRenderer(content: SampleSettings().environment(\.dynamicTypeSize, .large))
                renderer.scale = 3
                image = renderer.cgImage
            }
            try Task.checkCancellation()
            guard let image else { throw CocoaError(.fileReadCorruptFile) }
            let newPage = ScreenshotPage(image)
            let foundText = try await newPage.recognize()
            try Task.checkCancellation()
            if foundText { page = newPage }
            else {
                failure = L10n.t("글자가 선명한 한국어 또는 영어 스크린샷으로 다시 시도해 주세요.",
                                 "Try a screenshot with clearer English or Korean text.")
            }
        } catch {
            guard !Task.isCancelled else { return }
            failure = L10n.t("사진의 크기나 형식을 확인하고 다시 선택해 주세요.", "Check the photo’s size and format, then choose it again.")
        }
        if let failure {
            reset()
            self.failure = failure
        }
    }
}

private enum ScanStyle {
    static let paper = Color(red: 245 / 255, green: 247 / 255, blue: 252 / 255)
    static let ink = Color(red: 18 / 255, green: 27 / 255, blue: 52 / 255)
    static let secondary = Color(red: 0.32, green: 0.37, blue: 0.47)
    static let blue = Color(red: 52 / 255, green: 88 / 255, blue: 246 / 255)
    static let mint = Color(red: 55 / 255, green: 213 / 255, blue: 174 / 255)
}

private struct ResizedPhoto: Transferable {
    let image: CGImage

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { file in
            // Decode straight from Photos' temporary file. Display and OCR use the same upright pixels.
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2560,
                kCGImageSourceShouldCacheImmediately: true
            ]
            guard let input = CGImageSourceCreateWithURL(file.file as CFURL, nil),
                  let result = CGImageSourceCreateThumbnailAtIndex(input, 0, options as CFDictionary)
            else { throw CocoaError(.fileReadCorruptFile) }
            return ResizedPhoto(image: result)
        }
    }
}

private struct ScreenshotHit: Sendable {
    let text: String
    let box: CGRect // Top-left normalized coordinates after the EXIF transform.

    func rect(in size: CGSize) -> CGRect {
        box.applying(CGAffineTransform(scaleX: size.width, y: size.height))
    }

    var position: String {
        let percent = Int((box.midY * 100).rounded())
        if L10n.english {
            let row = box.midY < 0.33 ? "Top" : box.midY < 0.67 ? "Middle" : "Bottom"
            let column = box.midX < 0.33 ? "left" : box.midX < 0.67 ? "center" : "right"
            let location = row == "Middle" && column == "center" ? "Center" : "\(row) \(column)"
            return "\(location), \(percent)% from the top"
        }
        let row = box.midY < 0.33 ? "상단" : box.midY < 0.67 ? "중간" : "하단"
        let column = box.midX < 0.33 ? "왼쪽" : box.midX < 0.67 ? "가운데" : "오른쪽"
        return "\(row) \(column), 위에서 \(percent)% 지점"
    }
}

private actor ScreenshotPage {
    nonisolated let image: CGImage
    private var lines: [VNRecognizedText] = []

    init(_ image: CGImage) { self.image = image }

    func recognize() throws -> Bool {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = L10n.english ? ["en-US", "ko-KR"] : ["ko-KR", "en-US"]
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage: image, orientation: .up).perform([request])
        lines = (request.results ?? []).compactMap { $0.topCandidates(1).first }
        return !lines.isEmpty
    }

    func find(_ raw: String) -> [ScreenshotHit] {
        let term = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var hits: [ScreenshotHit] = []
        for line in lines {
            if Task.isCancelled { return [] }
            let text = line.string
            if term.isEmpty && !text.contains(where: { $0.isLetter || $0.isNumber }) { continue }
            var rest = text.startIndex..<text.endIndex
            while !rest.isEmpty {
                let range: Range<String.Index>
                if term.isEmpty { range = rest }
                else if let match = text.range(of: term, options: [.caseInsensitive, .widthInsensitive], range: rest) {
                    range = match
                } else { break }
                guard range.upperBound > rest.lowerBound else { break }
                rest = range.upperBound..<text.endIndex
                guard let region = try? line.boundingBox(for: range) else { continue }
                let box = region.boundingBox
                let upright = CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
                    .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
                guard !upright.isEmpty else { continue }
                hits.append(ScreenshotHit(text: text, box: upright))
            }
        }
        return hits.sorted {
            $0.box.midY == $1.box.midY ? $0.box.minX < $1.box.minX : $0.box.midY < $1.box.midY
        }
    }
}

private struct SampleSettings: View {
    private let rows = [
        ("wifi", "Wi-Fi"), ("antenna.radiowaves.left.and.right", L10n.t("셀룰러", "Cellular")),
        ("battery.75percent", L10n.t("배터리", "Battery")), ("sun.max.fill", L10n.t("디스플레이 및 밝기", "Display & Brightness")),
        ("speaker.wave.2.fill", L10n.t("사운드", "Sounds")), ("moon.fill", L10n.t("집중 모드", "Focus")),
        ("bell.fill", L10n.t("알림", "Notifications")), ("globe", L10n.t("언어 및 지역", "Language & Region"))
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.t("기기 설정", "Device Settings")).font(.system(size: 32, weight: .bold)).padding(.bottom, 24)
            ForEach(rows, id: \.0) { symbol, name in
                HStack(spacing: 16) {
                    Image(systemName: symbol).font(.system(size: 18))
                        .frame(width: 36, height: 36)
                        .foregroundStyle(ScanStyle.blue)
                        .background(ScanStyle.paper, in: RoundedRectangle(cornerRadius: 12))
                    Text(name).font(.system(size: 20, weight: .medium))
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(ScanStyle.secondary)
                }
                .frame(height: 68)
            }
        }
        .padding(28)
        .frame(width: 390)
        .foregroundStyle(ScanStyle.ink)
        .background(.white)
    }
}
