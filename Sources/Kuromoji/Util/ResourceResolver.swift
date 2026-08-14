//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Resolves a dictionary resource name to its bytes.
///
/// The Java version hands back an `InputStream` from the classpath. On Apple
/// platforms the equivalent source is a bundle, and the files are small enough
/// (and read exactly once, at tokenizer construction) that returning the whole
/// blob is simpler than streaming.
public protocol ResourceResolver: Sendable {
    func resolve(_ resourceName: String) throws -> [UInt8]
}

/// Reads dictionary files from a directory on disk.
public struct DirectoryResourceResolver: ResourceResolver {

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public func resolve(_ resourceName: String) throws -> [UInt8] {
        let url = directory.appendingPathComponent(resourceName)
        guard let data = FileManager.default.contents(atPath: url.path) else {
            throw KuromojiError.resourceNotFound(name: resourceName, searched: directory.path)
        }
        return [UInt8](data)
    }
}

/// Reads dictionary files from a bundle, optionally inside a subdirectory.
public struct BundleResourceResolver: ResourceResolver {

    private let directory: URL

    public init(bundle: Bundle, subdirectory: String? = nil) throws {
        guard let resourceURL = bundle.resourceURL else {
            throw KuromojiError.resourceNotFound(
                name: subdirectory ?? "<resources>",
                searched: bundle.bundlePath
            )
        }
        if let subdirectory {
            self.directory = resourceURL.appendingPathComponent(subdirectory)
        } else {
            self.directory = resourceURL
        }
    }

    public func resolve(_ resourceName: String) throws -> [UInt8] {
        try DirectoryResourceResolver(directory: directory).resolve(resourceName)
    }
}

/// Serves dictionary files held in memory. Useful for tests and for
/// dictionaries downloaded at runtime rather than shipped in the app bundle.
public struct InMemoryResourceResolver: ResourceResolver {

    private let resources: [String: [UInt8]]

    public init(resources: [String: [UInt8]]) {
        self.resources = resources
    }

    public func resolve(_ resourceName: String) throws -> [UInt8] {
        guard let bytes = resources[resourceName] else {
            throw KuromojiError.resourceNotFound(name: resourceName, searched: "memory")
        }
        return bytes
    }
}
