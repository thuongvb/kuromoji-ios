//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation
import Kuromoji

public enum ProgressLog {

    nonisolated(unsafe) private static var startTimes: [Date] = []

    public static func begin(_ message: String) {
        FileHandle.standardError.write(Data("\(message)... ".utf8))
        startTimes.append(Date())
    }

    public static func end() {
        guard let start = startTimes.popLast() else { return }
        let elapsed = String(format: "%.1f", Date().timeIntervalSince(start))
        FileHandle.standardError.write(Data("done. [\(elapsed)s]\n".utf8))
    }

    public static func println(_ message: String) {
        FileHandle.standardError.write(Data("\(message)\n".utf8))
    }
}

/// Compiles a MeCab source dictionary into the binary format the runtime reads.
///
/// This is the Swift equivalent of `com.atilika.kuromoji.compile.DictionaryCompilerBase`,
/// so an iOS project no longer needs a JDK and Maven to produce dictionaries.
open class DictionaryCompilerBase {

    public init() {}

    /// Creates the compiler for this dictionary's column layout.
    open func makeTokenInfoDictionaryCompiler() -> TokenInfoDictionaryCompilerBase {
        fatalError("Subclasses must override makeTokenInfoDictionaryCompiler()")
    }

    public func build(
        inputDirectory: URL,
        outputDirectory: URL,
        encoding: String.Encoding
    ) throws {
        try FileManager.default.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true
        )

        try buildTokenInfoDictionary(inputDirectory, outputDirectory, encoding)
        try buildUnknownWordDictionary(inputDirectory, outputDirectory, encoding)
        try buildConnectionCosts(inputDirectory, outputDirectory)
    }

    private func buildTokenInfoDictionary(
        _ inputDirectory: URL,
        _ outputDirectory: URL,
        _ encoding: String.Encoding
    ) throws {
        ProgressLog.begin("compiling tokeninfo dict")
        let compiler = makeTokenInfoDictionaryCompiler()

        let csvFiles = try csvFiles(in: inputDirectory)
        guard !csvFiles.isEmpty else {
            throw KuromojiError.malformedSourceDictionary(
                "No .csv files found in \(inputDirectory.path)"
            )
        }

        ProgressLog.println("analyzing dictionary features")
        for file in csvFiles {
            try compiler.analyzeTokenInfo(try readLines(file, encoding))
        }

        ProgressLog.println("reading tokeninfo")
        for file in csvFiles {
            try compiler.readTokenInfo(try readLines(file, encoding))
        }

        let surfaces = compiler.surfaces

        ProgressLog.begin("compiling fst")

        let fstBytes = SurfaceFormFSTCompiler(surfaces: surfaces).compile()
        try Data(fstBytes).write(to: outputDirectory.appendingPathComponent(FST.fileName))

        ProgressLog.println("validating saved fst")

        let fst = try FST(input: DataInput(fstBytes))
        for surface in surfaces where fst.lookup(JString(surface)) < 0 {
            ProgressLog.println("failed to look up [\(surface)]")
        }

        ProgressLog.end()

        ProgressLog.begin("processing target map")

        for (i, surface) in surfaces.enumerated() {
            let id = fst.lookup(JString(surface))
            precondition(id > 0, "Surface '\(surface)' is missing from the compiled FST")
            compiler.addMapping(id, i)
        }

        try compiler.write(to: outputDirectory)
        ProgressLog.end()

        ProgressLog.end()
    }

    private func buildUnknownWordDictionary(
        _ inputDirectory: URL,
        _ outputDirectory: URL,
        _ encoding: String.Encoding
    ) throws {
        ProgressLog.begin("compiling unknown word dict")

        var charDefCompiler = CharacterDefinitionsCompiler()
        try charDefCompiler.readCharacterDefinition(
            try read(inputDirectory.appendingPathComponent("char.def"), encoding)
        )

        let charDefOutput = DataOutput()
        try charDefCompiler.compile(charDefOutput)
        try charDefOutput.data.write(
            to: outputDirectory.appendingPathComponent(CharacterDefinitions.fileName)
        )

        var unkDefCompiler = UnknownDictionaryCompiler(
            categoryMap: charDefCompiler.makeCharacterCategoryMap()
        )
        try unkDefCompiler.readUnknownDefinition(
            try read(inputDirectory.appendingPathComponent("unk.def"), encoding)
        )

        let unkDefOutput = DataOutput()
        try unkDefCompiler.compile(unkDefOutput)
        try unkDefOutput.data.write(
            to: outputDirectory.appendingPathComponent(UnknownDictionary.fileName)
        )

        ProgressLog.end()
    }

    private func buildConnectionCosts(_ inputDirectory: URL, _ outputDirectory: URL) throws {
        ProgressLog.begin("compiling connection costs")

        var compiler = ConnectionCostsCompiler()
        try compiler.readCosts(
            try read(inputDirectory.appendingPathComponent("matrix.def"), .utf8)
        )

        let output = DataOutput()
        compiler.compile(output)
        try output.data.write(
            to: outputDirectory.appendingPathComponent(ConnectionCosts.fileName)
        )

        ProgressLog.end()
    }

    // MARK: - Source files

    /// Every `.csv` in the directory, sorted by name so that compilation is
    /// reproducible regardless of the filesystem's ordering.
    private func csvFiles(in directory: URL) throws -> [URL] {
        let contents = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )
        return contents
            .filter { $0.pathExtension == "csv" }
            .sorted { $0.lastPathComponent.javaCompare(to: $1.lastPathComponent) < 0 }
    }

    private func read(_ url: URL, _ encoding: String.Encoding) throws -> String {
        let data = try Data(contentsOf: url)

        if let text = String(data: data, encoding: encoding) {
            return text
        }
        // matrix.def and some distributions are plain ASCII; fall back rather
        // than fail on a stray byte
        if let text = String(data: data, encoding: .isoLatin1) {
            return text
        }
        throw KuromojiError.malformedSourceDictionary("Could not decode \(url.lastPathComponent)")
    }

    private func readLines(_ url: URL, _ encoding: String.Encoding) throws -> [String] {
        JavaText.lines(of: try read(url, encoding))
    }
}

/// Compiles IPADIC.
public final class IPADICDictionaryCompiler: DictionaryCompilerBase {

    public override func makeTokenInfoDictionaryCompiler() -> TokenInfoDictionaryCompilerBase {
        IPADICTokenInfoDictionaryCompiler()
    }
}
