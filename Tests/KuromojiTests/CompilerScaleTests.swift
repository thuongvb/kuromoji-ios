import XCTest
@testable import Kuromoji
@testable import KuromojiDictionaryCompiler
@testable import KuromojiIPADIC

/// The miniature dictionary in `TestDictionary` keeps every FST address in a
/// single byte and every feature id under 256. Real dictionaries do neither, so
/// these tests generate enough entries to cross both thresholds.
final class CompilerScaleTests: XCTestCase {

    private static let kana = Array("あいうえおかきくけこさしすせそたちつてとなにぬねの")

    /// Deterministic pseudo-random words, so a failure is reproducible.
    private static func words(count: Int, minLength: Int = 2, maxLength: Int = 4) -> [String] {
        var words: [String] = []
        var seed: UInt64 = 0x9E3779B97F4A7C15

        while words.count < count {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let length = minLength + Int((seed >> 33) % UInt64(maxLength - minLength + 1))

            var word = ""
            var bits = seed
            for _ in 0..<length {
                bits = bits &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                word.append(kana[Int((bits >> 33) % UInt64(kana.count))])
            }
            words.append(word)
        }
        return Array(Set(words)).sorted()
    }

    func testFSTHandlesMultiByteAddresses() throws {
        // Long, sparsely-shared words so that minimization cannot keep the
        // transducer small
        let surfaces = Self.words(count: 20_000, minLength: 5, maxLength: 9)

        let bytes = SurfaceFormFSTCompiler(surfaces: surfaces).compile()
        // Past the 64 KB mark, where jump addresses need three bytes
        XCTAssertGreaterThan(bytes.count, 65_536)

        let fst = try FST(input: DataInput(bytes))

        var ids = Set<Int>()
        for surface in surfaces {
            let id = fst.lookup(JString(surface))
            XCTAssertGreaterThan(id, 0, "no id for \(surface)")
            ids.insert(id)
        }
        XCTAssertEqual(ids.count, surfaces.count, "every surface needs a distinct id")
    }

    func testCompilesAndTokenizesALargeDictionary() throws {
        let surfaces = Self.words(count: 4000)
        let directory = try compile(surfaces: surfaces, distinctPartsOfSpeech: 8)

        let tokenizer = try IPADICTokenizer(dictionary: .directory(directory))

        // Every entry has to come back as a single known token
        for surface in surfaces.prefix(500) {
            let tokens = tokenizer.tokenize(surface)
            XCTAssertEqual(tokens.map(\.surface), [surface])
            XCTAssertTrue(tokens[0].isKnown, "\(surface) came back as unknown")
        }
    }

    func testHandlesMoreThan255DistinctFeatureValues() throws {
        let surfaces = Self.words(count: 1200)
        let directory = try compile(surfaces: surfaces, distinctPartsOfSpeech: 300)

        let tokenizer = try IPADICTokenizer(dictionary: .directory(directory))

        // Above 255 the compiler stores part-of-speech ids as shorts alongside
        // the costs instead of as bytes; allFeaturesArray reads either layout.
        for (index, surface) in surfaces.enumerated() where index % 97 == 0 {
            let tokens = tokenizer.tokenize(surface)
            XCTAssertEqual(tokens.map(\.surface), [surface])

            let features = tokens[0].allFeaturesArray
            XCTAssertEqual(features.count, 9)
            XCTAssertEqual(features[0], "POS\(index % 300)")
            XCTAssertEqual(features[6], surface)      // base form
            XCTAssertEqual(features[7], "ヨミ")        // reading
        }
    }

    // MARK: - Helpers

    private func compile(surfaces: [String], distinctPartsOfSpeech: Int) throws -> URL {
        let rows = surfaces.enumerated().map { index, surface in
            [
                surface, "1", "1", "\(3000 + index % 500)",
                "POS\(index % distinctPartsOfSpeech)", "一般", "*", "*", "*", "*",
                surface, "ヨミ", "ヨミ"
            ].joined(separator: ",")
        }

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("kuromoji-scale-\(UUID().uuidString)")
        let source = root.appendingPathComponent("source")
        let output = root.appendingPathComponent("compiled")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }

        try rows.joined(separator: "\n")
            .write(to: source.appendingPathComponent("words.csv"), atomically: true, encoding: .utf8)
        try TestDictionary.charDef
            .write(to: source.appendingPathComponent("char.def"), atomically: true, encoding: .utf8)
        try TestDictionary.unkDef
            .write(to: source.appendingPathComponent("unk.def"), atomically: true, encoding: .utf8)
        try TestDictionary.matrixDef
            .write(to: source.appendingPathComponent("matrix.def"), atomically: true, encoding: .utf8)

        try IPADICDictionaryCompiler().build(
            inputDirectory: source,
            outputDirectory: output,
            encoding: .utf8
        )
        return output
    }
}
