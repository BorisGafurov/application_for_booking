import SwiftUI

struct ReviewsView: View {
    let session: MasterSession
    let cabinetOverview: CabinetOverview

    @State private var rating: Int?
    @State private var entries: [MasterReview] = []
    @State private var summary: ReviewStats?
    @State private var loading = true
    @State private var error: String?
    @State private var offset = 0
    @State private var hasMore = false
    @State private var latestRequest: UUID?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                cabinetOverview
                if let summary {
                    averageCard(summary)
                    distributionCard(summary)
                }
                HStack {
                    ScrollView(.horizontal) {
                        HStack(spacing: 5) {
                            filter(nil)
                            ForEach((1...5).reversed(), id: \.self) { filter($0) }
                        }
                    }
                    .scrollIndicators(.hidden)
                    Button("Обновить", systemImage: "arrow.clockwise") { Task { await load(reset: true) } }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(SrezStyle.olive)
                        .disabled(loading)
                }
                ForEach(entries) { review in
                    NavigationLink {
                        ReviewDetailView(review: review)
                            .toolbar(.visible, for: .navigationBar)
                    } label: {
                        reviewCard(review)
                    }
                    .buttonStyle(SrezPressStyle())
                }
                if let error {
                    HStack {
                        Text(error).foregroundStyle(SrezStyle.danger)
                        Button("Повторить") { Task { await load(reset: entries.isEmpty) } }
                            .buttonStyle(SrezButtonStyle())
                    }
                    .padding(12)
                    .srezPanel(border: SrezStyle.danger)
                } else if loading {
                    ProgressView("Загружаем отзывы…").frame(maxWidth: .infinity, minHeight: 112)
                        .srezPanel()
                } else if entries.isEmpty {
                    ContentUnavailableView("Отзывов с такой оценкой пока нет", systemImage: "star")
                        .srezPanel()
                } else if hasMore {
                    Button("Загрузить ещё") { Task { await load(reset: false) } }
                        .buttonStyle(SrezButtonStyle())
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .task(id: rating) { await load(reset: true) }
        .refreshable { await load(reset: true) }
    }

    private func averageCard(_ summary: ReviewStats) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("СРЕДНЯЯ ОЦЕНКА").font(.system(size: 10, weight: .bold))
                .tracking(1.5).foregroundStyle(SrezStyle.olive)
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(summary.total == 0 ? "—" : summary.average.formatted(.number.precision(.fractionLength(1))))
                    .font(.system(size: 36, weight: .black).monospacedDigit())
                    .foregroundStyle(SrezStyle.accent)
                Text("из 5").font(.caption).foregroundStyle(.secondary)
            }
            stars(Int(summary.average.rounded()))
            Divider()
            LabeledContent("Всего отзывов", value: summary.total.formatted())
                .font(.caption2)
        }
        .padding(16)
        .srezPanel(border: SrezStyle.accent.opacity(0.3), lineWidth: 2)
    }

    private func distributionCard(_ summary: ReviewStats) -> some View {
        VStack(spacing: 6) {
            ForEach(Array(summary.distribution.enumerated()), id: \.offset) { index, count in
                HStack(spacing: 8) {
                    Text((5 - index).formatted()).frame(width: 10)
                    Image(systemName: "star.fill").foregroundStyle(SrezStyle.accent)
                    GeometryReader { proxy in
                        let fraction = summary.total > 0 ? min(1, CGFloat(count) / CGFloat(summary.total)) : 0
                        Capsule().fill(SrezStyle.divider.opacity(0.6)).overlay(alignment: .leading) {
                            Capsule().fill(SrezStyle.accent).frame(width: proxy.size.width * fraction)
                        }
                    }
                    .frame(height: 6)
                    Text(count.formatted()).frame(minWidth: 15, alignment: .trailing)
                }
                .font(.system(size: 10, design: .monospaced))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(5 - index) из 5, отзывов: \(count)")
            }
        }
        .padding(16)
        .srezPanel(lineWidth: 2)
    }

    private func stars(_ number: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(1...5, id: \.self) { value in
                Image(systemName: value <= number ? "star.fill" : "star")
                    .foregroundStyle(value <= number ? SrezStyle.accent : SrezStyle.divider)
            }
        }
        .font(.system(size: 13))
        .accessibilityLabel("\(number) из 5")
    }

    private func filter(_ value: Int?) -> some View {
        Button {
            rating = value
        } label: {
            HStack(spacing: 3) {
                Text(value?.formatted() ?? "Все")
                if value != nil { Image(systemName: "star.fill").font(.system(size: 9)) }
            }
            .fixedSize()
        }
        .buttonStyle(SrezButtonStyle(primary: rating == value))
        .accessibilityAddTraits(rating == value ? .isSelected : [])
    }

    private func reviewCard(_ review: MasterReview) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(review.authorName).font(.system(size: 15, weight: .bold))
                Spacer()
                Text(reviewDateLabel(review.createdAt)).font(.caption2).foregroundStyle(.secondary)
            }
            stars(review.rating)
            if let comment = review.comment, !comment.isEmpty {
                Text(comment).font(.subheadline).lineLimit(3)
            }
        }
        .padding(16)
        .srezPanel(lineWidth: 2)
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
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SrezReportCard("Отзыв", icon: "star") {
                    LabeledContent("Автор", value: review.authorName)
                    LabeledContent("Оценка", value: "\(review.rating) из 5")
                    LabeledContent("Дата", value: reviewDateLabel(review.createdAt))
                    LabeledContent("Источник", value: review.source == "site" ? "Сайт" : Appointment.platformName(review.source))
                    LabeledContent("Статус", value: review.status == "published" ? "Опубликован" : review.status)
                    if let comment = review.comment, !comment.isEmpty { Text(comment) }
                }
                if let appointment = review.appointmentTime {
                    SrezReportCard("Визит", icon: "calendar") {
                        LabeledContent("Дата", value: reviewDateLabel(appointment))
                        LabeledContent("Услуги", value: review.services)
                        LabeledContent("Стоимость", value: review.totalPrice.formatted(.currency(code: "RUB")))
                        LabeledContent("Канал записи", value: Appointment.platformName(review.platform))
                    }
                }
                SrezReportCard("Клиент", icon: "person") {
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
            .padding(12)
        }
        .scrollIndicators(.hidden)
        .background(SrezStyle.canvas)
        .navigationTitle("Карточка отзыва")
        .navigationBarTitleDisplayMode(.inline)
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

private func reviewDateLabel(_ text: String) -> String {
    SalonDate.timestamp(text)?.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened,
                                                        timeZone: SalonDate.timeZone)) ?? text
}
