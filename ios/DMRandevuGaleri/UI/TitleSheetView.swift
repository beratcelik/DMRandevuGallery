import SwiftUI

/// Videoya başlık yazma sayfası: metin, dört biçim ve seçilenin videonun bir karesi üstünde
/// döngüyle oynayan, sürüklenebilir önizlemesi.
///
/// NEDEN AYARLAR'DA DEĞİL (filigranın ve altyazının biçimi gibi): başlık her videoda başka; ne
/// yazıldığına göre biçim de değişiyor. Biçim yine de saklanıyor, bir sonraki başlıkta seçili
/// geliyor.
///
/// `existing` bu videonun başlığı (düzenleniyor) ya da nil (yeni). `onSave` nil ile çağrılırsa
/// başlık kaldırılıyor. Android ikizi `TitleSheet.kt`.
struct TitleSheetView: View {

    let existing: VideoTitle?
    let watermark: Watermark?
    /// 9:16 dışa aktarma açıksa dolgusu: önizleme o zaman 9:16 çerçeveyi gösteriyor.
    let vertical: VerticalFill?
    let loadPreviewFrame: () async -> PreviewFrame?
    let onSave: (VideoTitle?) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var text: String
    @State private var style: TitleStyle
    /// Önizlemede sürüklenerek verilen yer; nil ise başlık yerini kendisi buluyor.
    @State private var position: TitlePosition?
    @State private var frame: PreviewFrame?
    @FocusState private var fieldFocused: Bool

    init(
        existing: VideoTitle?,
        lastStyle: TitleStyle,
        watermark: Watermark?,
        vertical: VerticalFill?,
        loadPreviewFrame: @escaping () async -> PreviewFrame?,
        onSave: @escaping (VideoTitle?) -> Void
    ) {
        self.existing = existing
        self.watermark = watermark
        self.vertical = vertical
        self.loadPreviewFrame = loadPreviewFrame
        self.onSave = onSave
        _text = State(initialValue: existing?.text ?? "")
        _style = State(initialValue: existing?.style ?? lastStyle)
        _position = State(initialValue: existing?.position)
    }

    private var normalized: String { TitleText.normalize(text) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(Strings.titleSheetTitle)
                        .font(.headline)
                    Text(Strings.titleHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    TitlePreview(
                        // Boşken örnek bir cümleyle: efekt yazmadan da görülsün.
                        title: VideoTitle(
                            text: normalized.isEmpty ? Strings.titleSample : normalized,
                            style: style,
                            position: position
                        ),
                        frame: frame,
                        watermark: watermark,
                        vertical: vertical,
                        onMove: { position = $0 }
                    )
                    .frame(maxWidth: frame?.isLandscape == true && vertical == nil ? .infinity : 170)
                    .frame(maxWidth: .infinity)

                    HStack {
                        Text(Strings.titleDragHint)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if position != nil {
                            Button(Strings.titlePositionReset) { position = nil }
                                .font(.caption)
                                .accessibilityIdentifier("titlePositionReset")
                        }
                    }

                    Picker(Strings.titleToggle, selection: $style) {
                        ForEach(TitleStyle.allCases, id: \.self) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("titleStyle")

                    TextField(Strings.titlePlaceholder, text: $text, axis: .vertical)
                        .lineLimit(2...TitleText.maxLines)
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.sentences)
                        .focused($fieldFocused)
                        .onChange(of: text) { _, value in
                            if value.count > TitleText.maxChars { text = String(value.prefix(TitleText.maxChars)) }
                        }
                        .accessibilityIdentifier("titleField")
                    Text("\(text.count)/\(TitleText.maxChars)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
            }
            .scrollDismissesKeyboard(.interactively)

            // Düğmeler altta sabit: klavye açıkken de erişilebilsinler (bkz. CaptionSheetView).
            HStack(spacing: 12) {
                if existing != nil {
                    Button(Strings.titleRemove, role: .destructive) {
                        onSave(nil)
                        dismiss()
                    }
                    .accessibilityIdentifier("titleRemove")
                }
                Spacer()
                Button(Strings.close) { dismiss() }
                    .buttonStyle(.bordered)
                Button(Strings.titleSave) {
                    onSave(VideoTitle(text: normalized, style: style, position: position))
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(normalized.isEmpty)
                .accessibilityIdentifier("titleSave")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .task { frame = await loadPreviewFrame() }
        .presentationDetents([.large])
    }
}

/// Başlık, videonun bir karesi üstünde, efektiyle birlikte döngüde; `onMove` verilmişse başlık
/// parmakla sürüklenip yeri değiştirilebiliyor. Çizim dışa aktarmanınki (``TitleRenderer``); kare
/// küçültülmüş olsa da başlık videonun kendi piksel boyunda yerleşip küçültülüyor, yani oranlar
/// indirilecek videodakiyle aynı.
///
/// 9:16 dışa aktarma açıkken ve video yatay (ya da kare) ise önizleme 9:16 çerçeveyi gösteriyor:
/// ortada video, çevresinde seçilen dolgu, başlık videonun üstündeki bantta (``titleStage``).
///
/// Biçim değişince döngü baştan başlıyor: yeni efekt hemen görülsün. Yazı değişince başlamıyor,
/// yoksa her harfte başlık yeniden kayardı. Sürüklerken başlık durağan, efektin bittiği hâliyle;
/// bırakınca döngü baştan.
///
/// NEDEN ÖNİZLEMEDE, VİDEONUN ÜSTÜNDE DEĞİL: oynayan videoda yatay kaydırma ihbar kararı, dikey
/// kaydırma müşteri değiştirmek; başlığı orada sürüklemek yanlışlıkla bir ihbar ya da silme demekti.
struct TitlePreview: View {

    let title: VideoTitle
    let frame: PreviewFrame?
    let watermark: Watermark?
    let vertical: VerticalFill?
    var onMove: ((TitlePosition) -> Void)?

    @State private var start = Date()
    @State private var cache = TitleLaidCache()
    /// Sürükleme başladığında bloğun yeri (oran); sürüklenmiyorsa nil.
    @State private var dragOrigin: TitlePosition?

    private var videoSize: CGSize {
        let width = frame?.videoWidth ?? PreviewFrame.nominalVideoWidth
        let aspect = frame.map { Double($0.image.width) / Double($0.image.height) } ?? 9.0 / 16.0
        return CGSize(width: width, height: (width / aspect).rounded())
    }

    var body: some View {
        let (stage, laid) = cache.laid(title, watermark: watermark, vertical: vertical, video: videoSize)
        let canvasWidth = stage.canvas.width
        let canvasHeight = stage.canvas.height
        TimelineView(.animation(paused: dragOrigin != nil)) { context in
            Canvas { canvas, size in
                let scale = size.width / canvasWidth
                drawBackground(&canvas, size: size, plan: stage.plan, scale: scale)
                let elapsed = Int64(context.date.timeIntervalSince(start) * 1_000_000)
                let timeUs = dragOrigin != nil ? Self.stillUs : max(elapsed, 0) % Self.loopUs
                canvas.withCGContext { cg in
                    cg.scaleBy(x: scale, y: scale)
                    TitleRenderer.draw(in: cg, laid, timeUs: timeUs)
                }
            }
        }
        .aspectRatio(canvasWidth / canvasHeight, contentMode: .fit)
        .background(
            LinearGradient(
                colors: [Color(red: 0.18, green: 0.23, blue: 0.27), Color(red: 0.79, green: 0.83, blue: 0.85)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay {
            GeometryReader { proxy in
                Color.clear
                    .contentShape(.rect)
                    .gesture(drag(laid: laid, canvasWidth: canvasWidth, canvasHeight: canvasHeight, box: proxy.size))
            }
            .allowsHitTesting(onMove != nil)
        }
        .onChange(of: title.style) { _, _ in start = Date() }
        .accessibilityIdentifier("titlePreview")
    }

    /// Önizlemede sürükleme: yer, sürüklemenin başladığı yerden parmağın yolu kadar ötesi (oran),
    /// başlık kareden taşmayacak şekilde.
    private func drag(laid: TitleRenderer.Laid, canvasWidth: Double, canvasHeight: Double, box: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let bounds = laid.geometry.bounds
                let origin = dragOrigin ?? TitlePosition(x: bounds.left / canvasWidth, y: bounds.top / canvasHeight)
                if dragOrigin == nil { dragOrigin = origin }
                let x = origin.x + value.translation.width / box.width
                let y = origin.y + value.translation.height / box.height
                onMove?(TitlePosition(
                    x: min(max(x, 0), max(0, 1 - bounds.width / canvasWidth)),
                    y: min(max(y, 0), max(0, 1 - bounds.height / canvasHeight))
                ))
            }
            .onEnded { _ in
                dragOrigin = nil
                start = Date()
            }
    }

    /// Videonun karesi: kendi karesindeyse bütün kutu, 9:16 çerçevedeyse dolgunun ortasında.
    private func drawBackground(_ canvas: inout GraphicsContext, size: CGSize, plan: VerticalFrame.Plan?, scale: Double) {
        let box = CGRect(origin: .zero, size: size)
        guard let plan else {
            if let frame { canvas.draw(Image(decorative: frame.image, scale: 1), in: box) }
            return
        }
        switch vertical {
        case .white:
            canvas.fill(Path(box), with: .color(.white))
        case .blur:
            canvas.fill(Path(box), with: .color(.black))
            if let frame {
                let cover = max(size.width / Double(frame.image.width), size.height / Double(frame.image.height))
                let width = Double(frame.image.width) * cover
                let height = Double(frame.image.height) * cover
                var blurred = canvas
                blurred.addFilter(.blur(radius: VerticalFrame.blurSigma * size.width))
                blurred.draw(
                    Image(decorative: frame.image, scale: 1),
                    in: CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
                )
            }
            canvas.fill(Path(box), with: .color(.black.opacity(1 - VerticalFrame.blurDim)))
        default:
            canvas.fill(Path(box), with: .color(.black))
        }
        if let frame {
            canvas.draw(
                Image(decorative: frame.image, scale: 1),
                in: CGRect(
                    x: Double(plan.videoLeft) * scale,
                    y: Double(plan.videoTop) * scale,
                    width: Double(plan.videoWidth) * scale,
                    height: Double(plan.videoHeight) * scale
                )
            )
        }
    }

    /// Önizlemenin döngüsü: başlığın bütün ömrü ve ardından kısa bir boşluk, sonra baştan.
    private static let loopUs = TitleMotion.endUs + 500_000

    /// Sürüklerken gösterilen an: efekt bitmiş, solma başlamamış.
    private static let stillUs = TitleMotion.endUs - TitleMotion.fadeUs - 1
}

extension TitleStyle {
    /// Seçicide görünen ad.
    var label: String {
        switch self {
        case .bracket: return Strings.titleStyleBracket
        case .highlight: return Strings.titleStyleHighlight
        case .pop: return Strings.titleStylePop
        case .flash: return Strings.titleStyleFlash
        }
    }
}
