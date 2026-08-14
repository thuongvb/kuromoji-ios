//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// The bigram connection cost matrix (MeCab's `matrix.def`).
public final class ConnectionCosts: @unchecked Sendable {

    public static let fileName = "connectionCosts.bin"

    private let size: Int
    private let costs: ByteBuffer

    public init(size: Int, costs: ByteBuffer) {
        self.size = size
        self.costs = costs
    }

    @inline(__always)
    public func get(_ forwardId: Int, _ backwardId: Int) -> Int {
        Int(costs.getShort((backwardId + forwardId * size) * 2))
    }

    public static func newInstance(resolver: ResourceResolver) throws -> ConnectionCosts {
        try read(DataInput(try resolver.resolve(fileName)))
    }

    public static func read(_ input: DataInput) throws -> ConnectionCosts {
        let size = try input.readInt()
        let buffer = try ByteBufferIO.read(input)
        return ConnectionCosts(size: size, costs: buffer)
    }
}
