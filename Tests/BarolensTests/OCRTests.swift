import CoreGraphics
import Testing
@testable import Barolens

private func line(_ text: String, x: CGFloat = 0.1, y: CGFloat = 0.8,
                  width: CGFloat = 0.35, language: BarolensLanguage? = .english,
                  confidence: Float = 0.9) -> TextBlock {
    TextBlock(text: text, bounds: CGRect(x: x, y: y, width: width, height: 0.03),
              language: language, confidence: confidence)
}

@Suite struct OCRTests {
@Test func recognitionLanguageValidation() throws {
    let supported = ["ko-KR", "ja-JP", "en-US", "fr-FR"]
    #expect(try OCRService.recognitionLanguages(supported: supported, source: nil) == supported)
    #expect(Set(try OCRService.recognitionLanguages(supported: supported, source: .korean)) == Set(supported))
    #expect(try OCRService.recognitionLanguages(supported: ["ja-JP"], source: .japanese) == ["ja-JP"])
    #expect(try OCRService.recognitionLanguages(supported: ["en-US"], source: nil) == ["en-US"])
    #expect(throws: OCRServiceError.unsupportedRecognitionLanguages(["ko"])) {
        try OCRService.recognitionLanguages(supported: ["en-US"], source: .korean)
    }
}

@Test func conservativeLanguageDetection() {
    #expect(OCRService.detectLanguage("설정") == .korean)
    #expect(OCRService.detectLanguage("カメラの設定") == .japanese)
    #expect(OCRService.detectLanguage("This is a complete sentence written in English.") == .english)
    for text in ["OK", "Oui", "設定", "12345", "", "Привет"] {
        #expect(OCRService.detectLanguage(text) == nil)
    }
    #expect(OCRService.detectLanguage("OK", source: .japanese) == nil)
    #expect(OCRService.detectLanguage("This is an English sentence with one 가", source: .korean) == nil)
    #expect(OCRService.detectLanguage("한국어와日本語です", source: .korean) == nil)
    #expect(OCRService.detectLanguage("Bonjour tout le monde, comment allez vous aujourd'hui?")?.languageCode == "fr")
    #expect(OCRService.detectLanguage("这是一个中文句子")?.languageCode == "zh")
    #expect(OCRService.detectLanguage("Bonjour tout le monde, comment allez vous aujourd'hui?", languages: [.english, .korean]) == nil)
}

@Test func separateStrongMixedLanguageRunsWithoutRelabelingInlineNames() {
    let adjacent = "日本語の設定を変更してください。 한국어 설정을 변경해 주세요."
    let runs = OCRService.languageRuns(in: adjacent)
    #expect(runs.map(\.language) == [.japanese, .korean])
    #expect(runs.map { String(adjacent[$0.range]) } == ["日本語の設定を変更してください。", "한국어 설정을 변경해 주세요."])

    let separated = "Bonjour tout le monde, comment allez vous aujourd'hui? | Bitte speichern Sie Ihre Änderungen vor dem Schließen."
    let labelRuns = OCRService.languageRuns(in: separated)
    #expect(labelRuns.map { $0.language.languageCode } == ["fr", "de"])
    #expect(labelRuns.allSatisfy { !separated[$0.range].contains("|") })

    #expect(OCRService.languageRuns(in: "OpenAIのアカウント設定を変更します。").isEmpty)
    #expect(OCRService.languageRuns(in: "This is an English sentence with one 가").isEmpty)
    #expect(OCRService.languageRuns(in: "한국어와日本語です").isEmpty)
}

@Test func neighboringContextIsLocalAndDoesNotGuessLatin() {
    let lines = [line("これは日本語の説明です", y: 0.8), line("設定", y: 0.75),
                 line("設定", x: 0.6, y: 0.75), line("Oui", y: 0.60), line("設定", y: 0.3)]
    let result = OCRService.assignLanguages(to: lines)
    #expect(result.map(\.language) == [.japanese, .japanese, nil, nil, nil])
    #expect(result[1].id == lines[1].id)
    // Direct Japanese context wins; isolated Han labels can use the explicitly chosen Korean source.
    #expect(OCRService.assignLanguages(to: lines, source: .korean).map(\.language) == [.japanese, .japanese, .korean, nil, .korean])
    let conflicting = [lines[0], lines[1], line("한국어 설명입니다", y: 0.70)]
    #expect(OCRService.assignLanguages(to: conflicting)[1].language == nil)
    let unknownNeighbor = [lines[0], lines[1], line("Oui", y: 0.70)]
    #expect(OCRService.assignLanguages(to: unknownNeighbor)[1].language == nil)
}

@Test func paragraphGroupingPreservesColumnsAndCoordinates() {
    let a = line("This is the first paragraph line.", y: 0.8, confidence: 0.8)
    let b = line("This is the second paragraph line.", y: 0.76)
    let c = line("This belongs to another column.", x: 0.6, y: 0.8)
    let d = line("This continues the other column.", x: 0.6, y: 0.76)
    let result = OCRService.groupParagraphs([d, b, c, a])
    #expect(result.count == 2)
    #expect(result[0].text == a.text + "\n" + b.text)
    #expect(result[0].bounds == a.bounds.union(b.bounds))
    #expect(result[0].bounds.minY == 0.76)
    #expect(result[0].id == a.id)
    #expect(result[0].confidence > 0.8 && result[0].confidence < 0.9)
    #expect(result[1].text == c.text + "\n" + d.text)
}

@Test func controlsGapsAndDifferentLanguagesStaySeparate() {
    #expect(OCRService.groupParagraphs([line("Settings"), line("Continue", y: 0.76)]).count == 2)
    let a = line("This is a sufficiently long sentence.")
    #expect(OCRService.groupParagraphs([a, line(a.text, y: 0.65)]).count == 2)
    #expect(OCRService.groupParagraphs([a, line(a.text, y: 0.76, language: .japanese)]).count == 2)
    #expect(OCRService.groupParagraphs([a, line(a.text, x: 0.5)]).count == 2)
    #expect(OCRService.groupParagraphs([]).isEmpty)
    #expect(OCRService.groupParagraphs([line("  ")]).isEmpty)
}
}

@Test func inlineNamesDoNotEraseChineseOrMergeSeparateEnglish() throws {
    let chinese = try #require(BarolensLanguage(rawValue: "zh-TW"))
    let langs = [chinese, .english, .korean, .japanese]
    let message = "市場關注聯準會（Fed）利率政策，AI族群走弱，S&P 500指數同步下跌。"
    #expect(OCRService.detectLanguage(message, source: chinese, languages: langs) == chinese)
    let separate = "市場關注聯準會將公布最新利率決策。 | Save your changes before closing."
    #expect(OCRService.detectLanguage(separate, source: chinese, languages: langs) == nil)
    #expect(OCRService.languageRuns(in: separate).map(\.language.languageCode) == ["zh", "en"])
    #expect(OCRService.detectLanguage("市場關注聯準會將公布最新利率決策。 BUY NOW", source: chinese, languages: langs) == nil)
    #expect(OCRService.detectLanguage("Please save your changes before closing.", source: chinese, languages: langs) == .english)
}

@Test func wrappedDecimalDoesNotJoinAnOrdinaryNextLine() {
    #expect(TextBlock.continuesWrappedDecimal(after: "標普指數下跌36.", with: "08點，或0.50%。"))
    #expect(!TextBlock.continuesWrappedDecimal(after: "今天是第36.", with: "08 步繼續操作"))
    #expect(!TextBlock.continuesWrappedDecimal(after: "The index ended at 36.", with: "08% of participants voted."))
}

@Test func japanesePostsKeepLongVowelsAndLaughterWithoutChangingTranslationText() {
    let upper = "プログラミングを勉強しながらコーディングの練習を続けています"
    let post = ["今日はアイスアメリカーノを二杯も飲んだｗｗ", "朝から友達の冗談を聞いて笑ったw", "明日は温かいお茶を飲みたいな😂"]
    let catalog: [BarolensLanguage] = [.japanese, .korean, .english]
    #expect(OCRService.detectLanguage(upper, source: .japanese, languages: catalog) == .japanese)
    let input = post.enumerated().map { idx, text in
        line(text, y: 0.8 - CGFloat(idx) * 0.035, width: 0.65 - CGFloat(idx) * 0.10,
             language: OCRService.detectLanguage(text))
    }
    let grouped = OCRService.classifyParagraphs(input, source: .japanese, languages: catalog)
    #expect(grouped.count == 1)
    #expect(grouped.first?.language == .japanese)
    #expect(grouped.first?.translationText == post.joined())
    for foreign in ["www", "This w stands alone.", "한국어와日本語です", "ー"] {
        #expect(OCRService.detectLanguage(foreign, source: .japanese, languages: catalog) != .japanese)
    }
}

@Test func unclassifiedLineDoesNotDropKnownJapaneseNeighbors() {
    let phrases = ["今日は外でゆっくり昼ご飯を食べます",
                   "詳細 exampleproductname 公式サイトをご確認ください",
                   "明日も同じ場所で友達と昼ご飯を食べます"]
    let lines = phrases.enumerated().map { idx, text in
        line(text, y: 0.8 - CGFloat(idx) * 0.035, width: 0.55,
             language: OCRService.detectLanguage(text))
    }
    let result = OCRService.classifyParagraphs(lines, source: .japanese, languages: [.japanese, .english, .korean])
    #expect(result.map(\.language) == [.japanese, nil, .japanese])
    #expect(result.filter { $0.language == .japanese }.map(\.translationText) == [phrases[0], phrases[2]])
    let product = "詳しくは ExampleProductName を見てください"
    #expect(OCRService.detectLanguage(product, source: .japanese) == .japanese)
    #expect(OCRService.detectLanguage("ExampleProductName 日本語", source: .japanese) != .japanese)
    var mixed = lines
    mixed[1] = line("오늘은 밖에서 점심 식사를 합니다", y: 0.765, width: 0.55, language: .korean)
    let separated = OCRService.classifyParagraphs(mixed, source: .japanese, languages: [.japanese, .korean])
    #expect(separated.map(\.language) == [.japanese, .korean, .japanese])
}

@Test func confidentKoreanAndTraditionalChineseLinesSurviveUncertainNeighbors() throws {
    let traditional = try #require(BarolensLanguage(rawValue: "zh-TW"))
    let catalog: [BarolensLanguage] = [.korean, .japanese, .english, traditional]
    let examples: [(BarolensLanguage, [String])] = [
        (.korean, ["바람이 거세게 불어서 창문부터 닫아 주세요",
                    "주문 정보 exampleproductname 공식 사이트를 확인하세요",
                    "오후에는 기온이 조금 더 내려갈 것 같습니다"]),
        (traditional, ["請將剛剛變更的資料儲存之後再關閉這個視窗",
                       "請開啟 exampleproductname 官方網站查看相關資訊",
                       "設定完成後我們會將確認通知傳送給您"])
    ]
    for (source, phrases) in examples {
        let input = phrases.enumerated().map { idx, text in
            line(text, y: 0.8 - CGFloat(idx) * 0.035, width: 0.55,
                 language: OCRService.detectLanguage(text, languages: catalog))
        }
        let result = OCRService.classifyParagraphs(input, source: source, languages: catalog)
        #expect(result.map { $0.language } == [source, nil, source])
        #expect(result.filter { $0.language == source }.map { $0.translationText } == [phrases[0], phrases[2]])
    }
}

@Test func reportedMixedChinesePostPreservesCompleteTranslationInput() throws {
    let chinese = try #require(BarolensLanguage(rawValue: "zh-CN"))
    let catalog: [BarolensLanguage] = [chinese, .korean, .english, .japanese]
    let post = [
        "卧槽， Telegram 生态可能要迎来一轮大爆发！",
        "刚刚， Telegram 创始人 Pavel Durov 在 Blockchain Life 2026 大会上放出一系列消息。",
        "AI、社交媒体、免费云服务、预测市场、加密支付、DeFi，他几乎把硅谷最热门的几个赛道全部搬进了 Telegram。",
        "1. Telegram 新闻信息流",
    ]
    for original in post {
        let input = line(original, width: 0.8, language: nil)
        let result = OCRService.classifyParagraphs([input], source: chinese, languages: catalog)
        #expect(result.first?.language == chinese, Comment(rawValue: original))
        #expect(result.first?.translationText == original)
        #expect(result.first?.bounds == input.bounds)
        #expect(OCRService.languageRuns(in: original).isEmpty)
    }
    let wrapped = [line("刚刚， Telegram 创始人 Pavel Durov 在 Blockchain Life 2026 大会上放出一系", width: 0.85, language: nil),
                   line("列消息。", y: 0.765, width: 0.15, language: nil)]
    let result = OCRService.classifyParagraphs(wrapped, source: chinese, languages: catalog)
    #expect(result.count == 1)
    #expect(result.first?.language == chinese)
    #expect(result.first?.translationText.contains("Blockchain Life 2026") == true)
}

@Test @MainActor func mixedPassagesKeepSeparateSentencesInTheirOwnLanguages() throws {
    let traditional = try #require(BarolensLanguage(rawValue: "zh-TW"))
    let cases: [(String, BarolensLanguage)] = [
        ("請開啟 ExampleProductName 官方網站查看相關資訊。", traditional),
        ("최신 소식은 Telegram 공식 채널에서 확인해 주세요.", .korean),
        ("次のニュースは Telegram の公式チャンネルから公開されます。", .japanese),
    ]
    let english = "Please save any unsaved changes before closing."
    for (sentence, language) in cases {
        #expect(OCRService.detectLanguage(sentence) == language)
        let mixed = sentence + " " + english
        let runs = OCRService.languageRuns(in: mixed)
        #expect(runs.map(\.language) == [language, .english])
        #expect(runs.map { String(mixed[$0.range]) } == [sentence, english])
        #expect(OCRService.detectLanguage(mixed, source: language) == nil)
    }
    let sameScript = "Bonjour tout le monde, comment allez vous aujourd'hui? " + english
    #expect(OCRService.languageRuns(in: sameScript).map(\.language.languageCode) == ["fr", "en"])
    let labels = [line(cases[0].0, language: nil),
                  line("한국어 설정을 변경해 주세요.", x: 0.7, language: nil),
                  line(english, y: 0.75, language: nil)]
    let result = OCRService.classifyParagraphs(labels, source: traditional, languages: [traditional, .english, .korean])
    #expect(Set(result.compactMap(\.language)) == [traditional, .korean, .english])
    let context = RegionalTranslationPipeline.Context(source: traditional, target: .korean,
        languages: [traditional, .english, .korean])
    #expect(result.filter { RegionalTranslationPipeline.accepts($0, in: context) }.map(\.translationText) == [cases[0].0])
    #expect(OCRService.detectLanguage("請開啟系統選單查看相關資訊。 BUY NOW", source: traditional) == nil)
    #expect(OCRService.detectLanguage("Telegram", source: traditional) != traditional)
}

@Test func adjacentControlsAreNotAbsorbedAsNames() throws {
    let chinese = try #require(BarolensLanguage(rawValue: "zh-CN"))
    for text in ["Open Settings 中国大陆用户可以查阅最新政策公告。",
                 "中国大陆用户可以查阅最新政策公告。 Open Settings",
                 "中国大陆用户可以查阅最新政策公告。 | AI"] {
        #expect(OCRService.detectLanguage(text, source: chinese) != chinese)
    }
}

@Test @MainActor func sameScriptMixedLineKeepsHonorificAndNeverPaintsUnlocatedText() throws {
    let french = try #require(BarolensLanguage(rawValue: "fr"))
    let main = "Le rapport de M. Dupont présente le plan Marketing Cloud à 14 h."
    let foreign = "Save your changes."
    let text = main + " " + foreign
    let runs = OCRService.languageRuns(in: text)
    #expect(runs.map { String(text[$0.range]) } == [main, foreign])
    #expect(runs.map(\.language) == [french, .english])
    let boxes = [CGRect(x: 0.05, y: 0.4, width: 0.53, height: 0.03),
                 CGRect(x: 0.61, y: 0.4, width: 0.28, height: 0.03)]
    let allowed: [BarolensLanguage] = [french, .english, .korean]
    let blocks = OCRService.locatedLanguageRuns(runs, in: text, confidence: 0.9, languages: allowed) {
        String(text[$0]) == main ? boxes[0] : boxes[1]
    }
    let context = RegionalTranslationPipeline.Context(source: french, target: .korean, languages: allowed)
    let selected = blocks.filter { RegionalTranslationPipeline.accepts($0, in: context) }
    #expect(selected.map(\.translationText) == [main])
    #expect(selected.map(\.bounds) == [boxes[0]])
    #expect(OCRService.locatedLanguageRuns(runs, in: text, confidence: 0.9, languages: allowed) {
        String(text[$0]) == main ? boxes[0] : nil
    }.isEmpty)
    #expect(OCRService.locatedLanguageRuns(runs, in: text, confidence: 0.9, languages: allowed) { _ in boxes[0] }.isEmpty)
}

@Test @MainActor func leadingMultiwordNamesStayWithGrammaticallyConnectedProse() throws {
    let chinese = try #require(BarolensLanguage(rawValue: "zh-CN"))
    let examples: [(String, BarolensLanguage)] = [
        ("・ Google DeepMindのエンジニアが「悪いけど、研究所で働くようになった」と話した。", .japanese),
        ("• Google DeepMind のエンジニアが研究所で新しい技術を開発しています。", .japanese),
        ("Google DeepMind의 엔지니어가 연구소에서 새로운 기술을 공개했습니다.", .korean),
        ("Google DeepMind的工程师在研究机构展示了最新技术。", chinese),
    ]
    let lang: [BarolensLanguage] = [.japanese, .korean, .english, chinese]
    for (s, source) in examples {
        let input = line(s, width: 0.85, language: nil)
        let selected = try #require(OCRService.classifyParagraphs([input], source: source, languages: lang).first)
        #expect(selected.language == source, Comment(rawValue: s))
        #expect(selected.translationText == s)
        #expect(selected.bounds == input.bounds)
        #expect(OCRService.languageRuns(in: s).isEmpty)
    }
    let first = "・ Google DeepMindのエンジニアが「悪いけど、研究所で働くようになっ"
    let second = "てから分かった」と話した。"
    let rows = [line(first, width: 0.85, language: nil), line(second, y: 0.765, width: 0.31, language: nil)]
    let wrapped = OCRService.classifyParagraphs(rows, source: .japanese, languages: lang)
    #expect(wrapped.count == 1)
    #expect(wrapped.first?.language == .japanese)
    #expect(wrapped.first?.translationText == first + second)

    let english = "Please save all your changes before closing this window."
    let sameLine = english + " " + examples[0].0
    #expect(OCRService.languageRuns(in: sameLine).map(\.language) == [.english, .japanese])
    #expect(OCRService.detectLanguage("Open Settings | 研究所で新しい技術を開発しています。", source: .japanese) == nil)
    #expect(OCRService.detectLanguage("Open Settings 研究所で新しい技術を開発しています。", source: .japanese) == nil)
}
