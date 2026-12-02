import SwiftUI

struct ReviewsView: View {
    let session: MasterSession

    @State private var rating: Int?
    @State private var entries: [MasterReview] = []
    @State private var summary: ReviewStats?
    @State private var loading = true
    @State private var error: String?
    @State private var offset = 0
    @State private var hasMore = false
    @State private var latestRequest: UUID?

    var body: some View {
        List {
            if let summary {
                Section("Оценки") {
                    LabeledContent("Средняя оценка", value: summary.total == 0 ? "—"
                                   : summary.average.formatted(.number.precision(.fractionLength(1))) + " из 5")
                    LabeledContent("Всего отзывов", value: summary.total.formatted())
                    ForEach(Array(summary.distribution.enumerated()), id: \.offset) { index, count in
                        LabeledContent("\(5 - index) из 5", value: count.formatted())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Section("Отзывы") {
                Picker("Оценка", selection: $rating) {
                    Text("Все оценки").tag(nil as Int?)
                    ForEach(Array((1...5).reversed()), id: \.self) { value in
                        Text("\(value) из 5").tag(Optional(value))
                    }
                }
                ForEach(entries) { review in
                    NavigationLink {
                        ReviewDetailView(review: review)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(review.authorName).font(.headline)
                            Label("\(review.rating) из 5", systemImage: "star.fill")
                                .foregroundStyle(.secondary)
                            if let comment = review.comment, !comment.isEmpty {
                                Text(comment).lineLimit(2)
                            }
                        }
                    }
                }
                if let error {
                    Text(error).foregroundStyle(.secondary)
                    Button("Повторить") { Task { await load(reset: entries.isEmpty) } }
                } else if loading {
                    ProgressView("Загружаем отзывы…")
                } else if entries.isEmpty {
                    Text("Отзывов с такой оценкой пока нет").foregroundStyle(.secondary)
                } else if hasMore {
                    Button("Загрузить ещё") { Task { await load(reset: false) } }
                }
            }
        }
        .navigationTitle("Отзывы")
        .task(id: rating) { await load(reset: true) }
        .refreshable { await load(reset: true) }
    }

    private func load(reset: Bool) async {
        guard reset || (!loading && hasMore) else { return }
        let expectedRating = rating
        let request = UUID()
        latestRequest = request
        if reset {
            entries = []
            offset = 0
            hasMore = false
        }
        let requestedOffset = offset
        loading = true
        error = nil
        defer { if latestRequest == request { loading = false } }
        do {
            let page = try await session.authenticated { api, token in
                try await api.reviews(rating: expectedRating, offset: requestedOffset, token: token)
            }
            try Task.checkCancellation()
            guard latestRequest == request, expectedRating == rating else { return }
            let known = Set(entries.map(\.id))
            entries.append(contentsOf: page.reviews.filter { !known.contains($0.id) })
            offset = requestedOffset + page.reviews.count
            hasMore = page.reviews.count >= page.limit && offset <= 5000
            summary = page.stats
        } catch {
            guard !Task.isCancelled, latestRequest == request, expectedRating == rating else { return }
            self.error = error.localizedDescription
        }
    }
}

private struct ReviewDetailView: View {
    let review: MasterReview

    var body: some View {
        List {
            Section("Отзыв") {
                LabeledContent("Автор", value: review.authorName)
                LabeledContent("Оценка", value: "\(review.rating) из 5")
                LabeledContent("Дата", value: displayDate(review.createdAt))
                LabeledContent("Источник", value: review.source == "site" ? "Сайт" : Appointment.platformName(review.source))
                LabeledContent("Статус", value: review.status == "published" ? "Опубликован" : review.status)
                if let comment = review.comment, !comment.isEmpty { Text(comment) }
            }
            if let appointment = review.appointmentTime {
                Section("Визит") {
                    LabeledContent("Дата", value: displayDate(appointment))
                    LabeledContent("Услуги", value: review.services)
                    LabeledContent("Стоимость", value: review.totalPrice.formatted(.currency(code: "RUB")))
                    LabeledContent("Канал записи", value: Appointment.platformName(review.platform))
                }
            }
            Section("Клиент") {
                let client = review.client
                let name = [client.firstName, client.lastName].filter { !$0.isEmpty }.joined(separator: " ")
                if !name.isEmpty { LabeledContent("Имя", value: name) }
                if let url = ContactURL.phone(client.phone) { Link(client.phone, destination: url) }
                if !client.email.isEmpty, let url = URL(string: "mailto:\(client.email)") { Link(client.email, destination: url) }
                contact("Telegram", value: client.username.isEmpty ? client.telegramId?.queryValue ?? "" : client.username,
                        url: ContactURL.profile(client.username, host: "t.me"))
                let vk = client.socialVk.isEmpty ? client.vkId.map { "https://vk.com/id\($0.queryValue)" } ?? "" : client.socialVk
                contact("ВКонтакте", value: vk, url: ContactURL.web(vk) ?? ContactURL.profile(vk, host: "vk.com"))
                contact("MAX ID", value: client.maxUserId?.queryValue ?? "", url: nil)
                contact("Instagram", value: client.socialInstagram, url: ContactURL.web(client.socialInstagram)
                        ?? ContactURL.profile(client.socialInstagram, host: "instagram.com"))
                contact("Facebook", value: client.socialFacebook, url: ContactURL.web(client.socialFacebook)
                        ?? ContactURL.profile(client.socialFacebook, host: "facebook.com"))
            }
        }
        .navigationTitle("Карточка отзыва")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func displayDate(_ text: String) -> String {
        SalonDate.timestamp(text)?.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened,
                                                            timeZone: SalonDate.timeZone)) ?? text
    }

    @ViewBuilder
    private func contact(_ label: String, value: String, url: URL?) -> some View {
        if !value.isEmpty {
            if let url {
                Link(destination: url) { LabeledContent(label, value: value) }
            } else {
                LabeledContent(label, value: value)
            }
        }
    }
}
