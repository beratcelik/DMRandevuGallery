import SwiftUI

/// Ayarlar'daki "Otomatik paylaşım" bölümü: Planla düğmesini gösterme anahtarı, pencere (günler,
/// saatler, iki paylaşım arası) ve sıra. Android ikizi: `ui/PublishSection.kt`.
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

    /// İki paylaşım arası için sunulan süreler (dakika); sunucu 15 dk ile 24 sa arasını kabul ediyor.
    private static let intervals = [15, 30, 45, 60, 90, 120, 180, 240, 360, 720, 1440]

    @State private var days: Set<Int>
    @State private var start: Int
    @State private var end: Int
    @State private var interval: Int
    @State private var busy = false
    @State private var message: String?
    @State private var messageIsError = false
    @Environment(\.openURL) private var openURL

    init(model: GalleryViewModel, state: PublishState, onSessionLost: @escaping () -> Void) {
        self.model = model
        self.state = state
        self.onSessionLost = onSessionLost
        _days = State(initialValue: Set(state.window.days))
        _start = State(initialValue: state.window.startHour)
        _end = State(initialValue: state.window.endHour)
        _interval = State(initialValue: state.window.intervalMinutes)
    }

    private var draft: PublishWindow {
        PublishWindow(days: days.sorted(), startHour: start, endHour: end, intervalMinutes: interval)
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
            Picker(Strings.settingsPublishInterval, selection: $interval) {
                ForEach(Self.intervals, id: \.self) { Text(Strings.publishInterval($0)).tag($0) }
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
