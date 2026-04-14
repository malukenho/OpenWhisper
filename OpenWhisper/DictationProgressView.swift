import SwiftUI
import Combine

struct DictationStats {
    struct Comparison: Identifiable, Hashable {
        let scale: Scale
        let count: Double

        var id: String { scale.singular }

        var displayText: String {
            "\(Self.format(count)) \(count.isApproximatelyOne ? scale.singular : scale.plural)"
        }

        private static func format(_ value: Double) -> String {
            if value >= 10 || value.isNearWholeNumber {
                return Int(value.rounded()).formatted()
            }

            return value.formatted(.number.precision(.fractionLength(1)))
        }
    }

    struct Scale: Hashable {
        let singular: String
        let plural: String
        let words: Int
        let symbol: String
    }

    static let scales: [Scale] = [
        .init(singular: "phrase", plural: "phrases", words: 4, symbol: "quote.bubble"),
        .init(singular: "sentence", plural: "sentences", words: 14, symbol: "text.quote"),
        .init(singular: "tweet", plural: "tweets", words: 35, symbol: "bubble.left.and.bubble.right"),
        .init(singular: "paragraph", plural: "paragraphs", words: 70, symbol: "text.alignleft"),
        .init(singular: "email", plural: "emails", words: 120, symbol: "envelope"),
        .init(singular: "page", plural: "pages", words: 500, symbol: "doc.text"),
        .init(singular: "newspaper article", plural: "newspaper articles", words: 800, symbol: "newspaper"),
        .init(singular: "blog post", plural: "blog posts", words: 1_200, symbol: "rectangle.and.pencil.and.ellipsis"),
        .init(singular: "essay", plural: "essays", words: 2_000, symbol: "doc.plaintext"),
        .init(singular: "chapter", plural: "chapters", words: 4_500, symbol: "text.book.closed"),
        .init(singular: "short story", plural: "short stories", words: 7_500, symbol: "book"),
        .init(singular: "novella", plural: "novellas", words: 17_000, symbol: "books.vertical"),
        .init(singular: "book", plural: "books", words: 80_000, symbol: "books.vertical.fill"),
        .init(singular: "encyclopedia volume", plural: "encyclopedia volumes", words: 180_000, symbol: "building.columns")
    ]

    let wordCount: Int
    let characterCount: Int
    let dictationCount: Int
    let comparisons: [Comparison]
    let heroComparisons: [Comparison]

    init(entries: [TranscriptionEntry]) {
        let dictatedTexts = entries.map { $0.processedText ?? $0.text }
        let totalWords = dictatedTexts.reduce(0) { $0 + Self.wordCount(in: $1) }
        let totalCharacters = dictatedTexts.reduce(0) { $0 + $1.count }
        let totalDictations = entries.count

        wordCount = totalWords
        characterCount = totalCharacters
        dictationCount = totalDictations

        let allComparisons = Self.scales.map { scale in
            Comparison(scale: scale, count: Double(totalWords) / Double(scale.words))
        }

        if totalWords > 0 {
            let primaryIndex = allComparisons.lastIndex(where: { $0.count >= 1 }) ?? 0
            let windowSize = 5
            let startIndex = max(0, min(primaryIndex - 2, allComparisons.count - windowSize))
            let endIndex = min(allComparisons.count, startIndex + windowSize)
            let comparisonWindow = Array(allComparisons[startIndex..<endIndex])
            comparisons = comparisonWindow

            var hero = [allComparisons[primaryIndex]]
            hero.append(contentsOf: comparisonWindow.filter { $0.id != hero.first?.id })
            heroComparisons = hero
        } else {
            comparisons = []
            heroComparisons = []
        }
    }

    var averageWordsPerDictation: Int {
        guard dictationCount > 0 else { return 0 }
        return Int((Double(wordCount) / Double(dictationCount)).rounded())
    }

    static func wordCount(in text: String) -> Int {
        guard !text.isEmpty else { return 0 }

        var count = 0
        text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: [.byWords, .localized]) { _, _, _, _ in
            count += 1
        }
        return count
    }
}

struct DictationProgressCard: View {
    enum Style {
        case compact
        case regular
    }

    let stats: DictationStats
    let style: Style

    @State private var heroIndex = 0
    @State private var timerSub: AnyCancellable?

    var body: some View {
        VStack(alignment: .leading, spacing: style == .compact ? 10 : 14) {
            header

            if stats.wordCount == 0 {
                emptyState
            } else {
                hero
                comparisonsGrid
                footer
            }
        }
        .padding(style == .compact ? 12 : 16)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: style == .compact ? 16 : 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: style == .compact ? 16 : 20, style: .continuous)
                .strokeBorder(Color.white.opacity(style == .compact ? 0.08 : 0.12), lineWidth: 1)
        )
        .onAppear(perform: startCycling)
        .onDisappear { timerSub?.cancel() }
        .onChange(of: stats.heroComparisons.map(\.id)) { _, _ in
            heroIndex = 0
            startCycling()
        }
    }

    private var currentHero: DictationStats.Comparison? {
        guard !stats.heroComparisons.isEmpty else { return nil }
        return stats.heroComparisons[heroIndex % stats.heroComparisons.count]
    }

    private var header: some View {
        Label("Dictation Progress", systemImage: "text.badge.checkmark")
            .font(style == .compact ? .caption.weight(.semibold) : .headline)
            .foregroundStyle(.secondary)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Start dictating to grow your writing footprint.")
                .font(style == .compact ? .callout.weight(.medium) : .title3.weight(.semibold))
            Text("Once you finish a dictation, we’ll translate your total into phrases, tweets, blog posts, books, and more.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let currentHero {
                Label {
                    Text("You’ve dictated")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: currentHero.scale.symbol)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Text(currentHero.displayText)
                    .font(heroFont)
                    .fontWeight(.semibold)
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.35, dampingFraction: 0.85), value: heroIndex)
            }

            Text("\(stats.wordCount.formatted()) words across \(stats.dictationCount.formatted()) dictation\(stats.dictationCount == 1 ? "" : "s")")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var comparisonsGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: style == .compact ? 110 : 140), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(stats.comparisons) { comparison in
                Text(comparison.displayText)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(style == .compact ? 0.08 : 0.10))
                    )
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            statPill(title: "Average", value: "\(stats.averageWordsPerDictation.formatted()) words")
            statPill(title: "Characters", value: stats.characterCount.formatted())
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private func statPill(title: String, value: String) -> some View {
        HStack(spacing: 4) {
            Text(title)
            Text(value)
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(Color.white.opacity(style == .compact ? 0.06 : 0.08))
        )
    }

    private var heroFont: Font {
        switch style {
        case .compact:
            return .title3
        case .regular:
            return .system(size: 28)
        }
    }

    @ViewBuilder
    private var background: some View {
        if #available(macOS 26, *) {
            RoundedRectangle(cornerRadius: style == .compact ? 16 : 20, style: .continuous)
                .fill(.ultraThinMaterial)
        } else {
            RoundedRectangle(cornerRadius: style == .compact ? 16 : 20, style: .continuous)
                .fill(Color.secondary.opacity(style == .compact ? 0.13 : 0.10))
        }
    }

    private func startCycling() {
        timerSub?.cancel()
        guard stats.heroComparisons.count > 1 else { return }

        timerSub = Timer.publish(every: 2.8, on: .main, in: .common)
            .autoconnect()
            .sink { _ in
                withAnimation(.spring(response: 0.4, dampingFraction: 0.88)) {
                    heroIndex = (heroIndex + 1) % stats.heroComparisons.count
                }
            }
    }
}

private extension Double {
    var isApproximatelyOne: Bool {
        abs(self - 1) < 0.05
    }

    var isNearWholeNumber: Bool {
        abs(self.rounded() - self) < 0.05
    }
}
