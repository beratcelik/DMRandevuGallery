import SwiftUI

/// Ayarlar'daki "Otomatik paylaşım" bölümü: Planla düğmesini gösterme anahtarı, pencere (günler,
/// saatler) ve sıra. Android ikizi: `ui/PublishSection.kt`.
///
/// İKİ PAYLAŞIM ARASI YOK: sıradakiler pencere açıkken art arda paylaşılıyor; seçici kalktı.
/// SIRADA PAYLAŞILANLAR YOK: liste uzadıkça onlarla doluyordu (sunucu da artık göndermiyor).
/// AÇIKLAMA: satırda yalnızca ilk satırı görünüyor; tamamı, sırada bekleyende düzenlenebilir hâlde,
/// ``PublishCaptionSheet``'te.
///
/// NEDEN "KAYDET" DÜĞMESİ, her değişiklikte kayıt değil: bir günü kapatıp açmak ya da saati kaydırmak
/// birkaç dokunuş sürüyor; her biri sunucuya gitseydi zamanlayıcı ara hâllerden birine göre bir
/// video başlatabilirdi.
///
/// NEDEN MESAJLAR BÖLÜMÜN İÇİNDE: sayfa kendi penceresinde açılıyor ve galerinin bildirimi arkasında
/// kalıyor.
struct PublishSection: View {

    @Bindable var model: GalleryViewModel
    let state: PublishState
    let onSessionLost: () -> Void

    @State private var days: Set<Int>
    @State private var start: Int
    @State private var end: Int
    @State private var busy = false
    @State private var message: String?
    @State private var messageIsError = false
    /// Açıklaması açık olan satır (nil: sayfa kapalı).
    @State private var captionItem: PublishItem?
    @Environment(\.openURL) private var openURL

    init(model: GalleryViewModel, state: PublishState, onSessionLost: @escaping () -> Void) {
        self.model = model
        self.state = state
        self.onSessionLost = onSessionLost
        _days = State(initialValue: Set(state.window.days))
        _start = State(initialValue: state.window.startHour)
        _end = State(initialValue: state.window.endHour)
    }

    private var draft: PublishWindow {
        PublishWindow(days: days.sorted(), startHour: start, endHour: end)
    }

    var body: some View {
        Section {
            Toggle(Strings.settingsPublishButton, isOn: $model.publishButtonShown)
                .accessibilityIdentifier("publishButtonToggle")

            if let problem = state.problem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(Strings.settingsPublishDays).font(.subheadline)
                // Yedi gün bir satıra sığmalı: sistemin kenarlıklı düğmesi "Çar"ı iki satıra
                // kırıyordu. Kapsüller satırı eşit paylaşıyor ve yazı tek satırda kalıyor.
                HStack(spacing: 4) {
                    ForEach(1...7, id: \.self) { day in
                        let on = days.contains(day)
                        Button {
                            if on { days.remove(day) } else { days.insert(day) }
                        } label: {
                            Text(Strings.publishDaysShort[day - 1])
                                .font(.caption.weight(on ? .semibold : .regular))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .foregroundStyle(on ? Color.white : Color.secondary)
                                .background(Capsule().fill(on ? Color.accentColor : Color.secondary.opacity(0.18)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }

            Picker(Strings.settingsPublishFrom, selection: $start) {
                ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
            }
            .onChange(of: start) { _, value in if end <= value { end = value + 1 } }
            Picker(Strings.settingsPublishTo, selection: $end) {
                ForEach((start + 1)...24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
            }
            Button(Strings.settingsPublishSave) {
                run(success: Strings.settingsPublishSaved) { try await model.savePublishWindow(draft) }
            }
            .disabled(busy || draft == state.window || days.isEmpty || end <= start)

            if let message {
                Text(message)
                    .foregroundStyle(messageIsError ? Color.red : Color.accentColor)
            }
        } header: {
            Text(Strings.settingsPublish)
        } footer: {
            Text(Strings.settingsPublishHint)
        }

        Section(Strings.settingsPublishQueue) {
            if state.items.isEmpty {
                Text(Strings.settingsPublishQueueEmpty)
                    .foregroundStyle(.secondary)
            }
            ForEach(state.items) { item in
                row(item)
            }
        }
        .task { await model.refreshPublish() }
        .sheet(item: $captionItem) { item in
            PublishCaptionSheet(
                item: item,
                onSave: { caption in
                    try await model.updatePublishCaption(item.id, caption: caption)
                    message = Strings.publishCaptionSaved
                    messageIsError = false
                },
                onSessionLost: onSessionLost
            )
        }
    }

    @ViewBuilder
    private func row(_ item: PublishItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text([status(item), time(item)].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(item.isFailed ? Color.red : item.isPublished ? Color.accentColor : Color.primary)
            Text(item.caption.split(separator: "\n").first.map(String.init) ?? Strings.publishNoCaption)
                .font(.footnote)
                .lineLimit(2)
            if let error = item.error {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
            HStack {
                if !item.caption.isEmpty {
                    Button(item.captionEditable ? Strings.publishCaptionEdit : Strings.publishCaptionShow) {
                        captionItem = item
                    }
                    .accessibilityIdentifier("publishCaption")
                }
                if !item.isPublishing {
                    Button(Strings.publishRemove, role: .destructive) {
                        run(success: nil) { try await model.removeFromPublishQueue(item.id) }
                    }
                    .disabled(busy)
                }
                if let link = item.permalink, let url = URL(string: link) {
                    Button(Strings.publishOpen) { openURL(url) }
                }
            }
            .buttonStyle(.borderless)
            .font(.footnote)
        }
    }

    private func status(_ item: PublishItem) -> String {
        if item.isQueued { return Strings.publishStatusQueued }
        if item.isPublishing { return Strings.publishStatusPublishing }
        if item.isPublished { return Strings.publishStatusPublished }
        return Strings.publishStatusFailed
    }

    private func time(_ item: PublishItem) -> String? {
        if item.isQueued { return formatPublishAt(item.scheduledAt) }
        if item.isPublished { return formatPublishAt(item.publishedAt) }
        return nil
    }

    private func run(success: String?, _ block: @escaping () async throws -> Void) {
        busy = true
        message = nil
        Task {
            defer { busy = false }
            do {
                try await block()
                message = success
                messageIsError = false
            } catch is UnauthorizedError {
                onSessionLost()
            } catch let error as PublishFailedError {
                message = error.serverMessage ?? Strings.publishFailed
                messageIsError = true
            } catch {
                message = Strings.publishFailed
                messageIsError = true
            }
        }
    }
}

/// Sıradaki bir videonun açıklamasının tamamı. Sırada bekliyorsa düzenlenip kaydediliyor; paylaşım
/// başlamışsa ya da başarısız olduysa yalnızca okunuyor.
///
/// NEDEN AYRI BİR SAYFA: satırda açıklamanın yalnızca ilk satırı sığıyor ve sahip, sıraya aldığı
/// bir Reels'in açıklamasını paylaşılmadan önce kontrol edemiyordu.
private struct PublishCaptionSheet: View {

    let item: PublishItem
    let onSave: (String) async throws -> Void
    let onSessionLost: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var saving = false
    @State private var failure: String?
    @FocusState private var focused: Bool

    init(item: PublishItem, onSave: @escaping (String) async throws -> Void, onSessionLost: @escaping () -> Void) {
        self.item = item
        self.onSave = onSave
        self.onSessionLost = onSessionLost
        _text = State(initialValue: item.caption)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 8) {
                if item.captionEditable {
                    TextEditor(text: $text)
                        .focused($focused)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        .accessibilityIdentifier("publishCaptionEditor")
                } else {
                    ScrollView {
                        Text(item.caption)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if let failure {
                    Text(failure).font(.footnote).foregroundStyle(.red)
                }
            }
            .padding()
            .navigationTitle(Strings.publishCaptionTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(Strings.cancel) { dismiss() }
                }
                if item.captionEditable {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(Strings.publishCaptionSave) { save() }
                            .disabled(saving || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || text == item.caption)
                            .accessibilityIdentifier("publishCaptionSave")
                    }
                }
            }
        }
    }

    private func save() {
        saving = true
        failure = nil
        Task {
            defer { saving = false }
            do {
                try await onSave(text)
                dismiss()
            } catch is UnauthorizedError {
                onSessionLost()
                dismiss()
            } catch let error as PublishFailedError {
                failure = error.serverMessage ?? Strings.publishFailed
            } catch {
                failure = Strings.publishFailed
            }
        }
    }
}
