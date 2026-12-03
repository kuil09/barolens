import AppKit
import Testing
@testable import Barolens

@Test(arguments: ["HiraginoSans-W3", "HiraginoSans-W6"])
@MainActor func visionRecognizesThreeLanguagesInRenderedImage(japaneseFontName: String) async throws {
    // A system-font CJK fallback is not a stable Japanese fixture across macOS releases.
    // At the same size, the macOS 27 fallback made Vision read 変更 as 恋更 on the
    // unchanged beta.10 baseline. Use native Japanese glyphs, keeping every original
    // assertion and additionally checking the complete Japanese sentence at two weights.
    let japaneseFont = try #require(NSFont(name: japaneseFontName, size: 32))
    let context = try #require(CGContext(data: nil, width: 1400, height: 360, bitsPerComponent: 8, bytesPerRow: 0,
                                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(NSColor.white.cgColor); context.fill(CGRect(x: 0, y: 0, width: 1400, height: 360))
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let lines = ["Please save your changes before closing this window.", "변경 사항을 저장한 후에 창을 닫아 주세요.", "変更を保存してからウィンドウを閉じてください。"]
    for (i, line) in lines.enumerated() {
        (line as NSString).draw(at: CGPoint(x: 30, y: 280 - i * 100), withAttributes: [.font: i == 2 ? japaneseFont : NSFont.systemFont(ofSize: 32), .foregroundColor: NSColor.black])
    }
    NSGraphicsContext.restoreGraphicsState()
    let image = try #require(context.makeImage())
    let blocks = try await OCRService().recognize(image, source: nil)
    #expect(Set(blocks.compactMap(\.language)) == Set(TranslationBenchmark.languages))
    #expect(blocks.contains { $0.text.contains("save your changes") })
    #expect(blocks.contains { $0.text.contains("변경") && $0.text.contains("저장") })
    #expect(blocks.contains { $0.text.contains("変更") && $0.text.contains("保存") })
    #expect(blocks.contains { $0.text == lines[2] })
}

@Test @MainActor func visionRecognizesFrenchGermanAndChineseWithoutThreeLanguageRestriction() async throws {
    let context = try #require(CGContext(data: nil, width: 1800, height: 360, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(NSColor.white.cgColor); context.fill(CGRect(x: 0, y: 0, width: 1800, height: 360))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let lines = ["Veuillez enregistrer les modifications avant de fermer cette fenêtre.",
                 "Bitte speichern Sie Ihre Änderungen, bevor Sie dieses Fenster schließen.",
                 "请保存所有修改，然后再关闭这个窗口。"]
    for (index, line) in lines.enumerated() {
        (line as NSString).draw(at: CGPoint(x: 30, y: 280 - index * 100),
            withAttributes: [.font: NSFont.systemFont(ofSize: 32), .foregroundColor: NSColor.black])
    }
    NSGraphicsContext.restoreGraphicsState()
    let languages = ["fr", "de", "zh"].compactMap(BarolensLanguage.init(rawValue:))
    let blocks = try await OCRService().recognize(#require(context.makeImage()), source: nil, languages: languages)
    #expect(Set(blocks.compactMap { $0.language?.languageCode }) == ["fr", "de", "zh"])
    #expect(blocks.contains { $0.text.contains("enregistrer") })
    #expect(blocks.contains { $0.text.contains("speichern") })
    #expect(blocks.contains { $0.text.contains("保存") })
}

@Test @MainActor func visionRecognizesMixedEnglishAndKoreanOnOneBaseline() async throws {
    let context = try #require(CGContext(data: nil, width: 1900, height: 240, bitsPerComponent: 8, bytesPerRow: 0,
                                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(NSColor.white.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: 1900, height: 240))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    // One tightly spaced text run, not independently rendered labels on separate lines.
    let line = "Save your changes before closing. 변경 사항을 저장한 후에 창을 닫아 주세요."
    (line as NSString).draw(at: CGPoint(x: 30, y: 90),
        withAttributes: [.font: NSFont.systemFont(ofSize: 32), .foregroundColor: NSColor.black])
    NSGraphicsContext.restoreGraphicsState()

    let blocks = try await OCRService().recognize(#require(context.makeImage()),
                                                   source: .english, languages: [.english, .korean])
    let english = try #require(blocks.first { $0.language == .english && $0.text.contains("your changes") },
                               "Recognized: \(blocks.map(\.text))")
    let korean = try #require(blocks.first { $0.language == .korean && $0.text.contains("저장") },
                              "Recognized: \(blocks.map(\.text))")
    #expect(english.bounds.midX < korean.bounds.midX)
    #expect(english.bounds.intersection(korean.bounds).width < 0.01)
    let pipelineContext = RegionalTranslationPipeline.Context(source: .english, target: .japanese,
        languages: [.english, .korean, .japanese])
    #expect(RegionalTranslationPipeline.accepts(english, in: pipelineContext))
    #expect(!RegionalTranslationPipeline.accepts(korean, in: pipelineContext))
}

@Test @MainActor func visionKeepsTraditionalChineseMarketProseWithInlineTickers() async throws {
    let context = try #require(CGContext(data: nil, width: 1400, height: 360, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let font = try #require(NSFont(name: "PingFangTC-Regular", size: 32))
    let source = try #require(BarolensLanguage(rawValue: "zh-TW"))
    context.setFillColor(NSColor.black.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: 1400, height: 360))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let rows = [
        "市場關注聯準會（Fed）利率決策，AI族群跌幅擴大，",
        "同時那斯達克指數下跌356.02點，標普S&P 500指數則下跌36.",
        "08點，或0.50%。"
    ]
    for (i, line) in rows.enumerated() {
        (line as NSString).draw(at: CGPoint(x: 30, y: 265 - i * 38),
            withAttributes: [.font: font, .foregroundColor: NSColor.white])
    }
    NSGraphicsContext.restoreGraphicsState()
    let blocks = try await OCRService().recognize(#require(context.makeImage()),
        source: source, languages: [source, .korean, .english, .japanese])
    let tc = RegionalTranslationPipeline.Context(source: source, target: .korean, languages: [source, .korean, .english, .japanese])
    let accepted = blocks.filter { RegionalTranslationPipeline.accepts($0, in: tc) }
    let combined = accepted.map(\.translationText).joined(separator: "\n")
    #expect(combined.contains("聯準會") && combined.contains("Fed") && (combined.contains("AI") || combined.contains("Al")), "OCR: \(blocks.map { ($0.text, $0.language?.rawValue) })")
    #expect(combined.contains("那斯達克") && combined.contains("S&P") && combined.contains("356.02"))
    #expect(combined.contains("36.08") && combined.contains("0.50"))
}

@Test @MainActor func visionKeepsChineseProseWithNamesAndLeavesEnglishUIUnselected() async throws {
    let width = 2000, height = 320
    let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let font = try #require(NSFont(name: "PingFangSC-Regular", size: 36))
    let chinese = try #require(BarolensLanguage(rawValue: "zh-CN"))
    let languages: [BarolensLanguage] = [chinese, .english, .korean, .japanese]
    context.setFillColor(NSColor.white.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let rows = ["刚刚，Telegram 创始人 Pavel Durov 在 Blockchain Life 2026 大会上发布消息。",
                "Please save your changes before closing this window."]
    for (index, text) in rows.enumerated() {
        (text as NSString).draw(at: CGPoint(x: 30, y: 240 - index * 100),
            withAttributes: [.font: index == 0 ? font : NSFont.systemFont(ofSize: 36), .foregroundColor: NSColor.black])
    }
    NSGraphicsContext.restoreGraphicsState()
    let blocks = try await OCRService().recognize(#require(context.makeImage()), source: chinese, languages: languages)
    let pipeline = RegionalTranslationPipeline.Context(source: chinese, target: .korean, languages: languages)
    let selected = blocks.filter { RegionalTranslationPipeline.accepts($0, in: pipeline) }
    let body = try #require(selected.first { $0.text.contains("创始人") }, "OCR: \(blocks.map(\.text))")
    #expect(body.translationText.contains("Pavel Durov"))
    #expect(body.translationText.contains("Blockchain Life 2026"))
    let english = try #require(blocks.first { $0.text.contains("before closing") })
    #expect(english.language == .english)
    #expect(!RegionalTranslationPipeline.accepts(english, in: pipeline))
    #expect(body.bounds.intersection(english.bounds).isNull)
}

@Test @MainActor func visionKeepsJapaneseTextStartingWithMultiwordEnglishName() async throws {
    let context = try #require(CGContext(data: nil, width: 1800, height: 320, bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let font = try #require(NSFont(name: "HiraginoSans-W3", size: 36))
    context.setFillColor(NSColor.white.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: 1800, height: 320))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let rows = ["・ Google DeepMindのエンジニアが研究所で新しい技術を開発しています。",
                "Please save your changes before closing this window."]
    for (index, text) in rows.enumerated() {
        (text as NSString).draw(at: CGPoint(x: 30, y: 240 - index * 100),
            withAttributes: [.font: index == 0 ? font : NSFont.systemFont(ofSize: 36), .foregroundColor: NSColor.black])
    }
    NSGraphicsContext.restoreGraphicsState()
    let langs: [BarolensLanguage] = [.japanese, .english, .korean]
    let blocks = try await OCRService().recognize(#require(context.makeImage()), source: .japanese, languages: langs)
    let route = RegionalTranslationPipeline.Context(source: .japanese, target: .korean, languages: langs)
    let body = try #require(blocks.first { $0.translationText.contains("Google DeepMind") && $0.text.contains("エンジニア") },
                            "OCR: \(blocks.map(\.text))")
    #expect(RegionalTranslationPipeline.accepts(body, in: route))
    let english = try #require(blocks.first { $0.text.contains("before closing") })
    #expect(!RegionalTranslationPipeline.accepts(english, in: route))
    #expect(body.bounds.intersection(english.bounds).isNull)
}
