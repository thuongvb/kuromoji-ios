//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Compact key-value store supporting exact and prefix lookup.
///
/// The Java version links nodes with object references, including a
/// self-reference on the root. Here nodes live in a flat array addressed by
/// index, which keeps the same structure without creating ARC reference cycles.
public struct PatriciaTrie<Value> {

    /// Maps a key to the bit at a given position, MSB first over UTF-16 code
    /// units. Bits past the end of the key read as set, which is what makes the
    /// trie's shortest-differing-bit logic terminate.
    public enum StringKeyMapper {

        private static var characterSize: Int { 16 }

        public static func isSet(_ bit: Int, _ key: JString?) -> Bool {
            guard let key else { return false }

            if bit >= length(key) { return true }

            let codePoint = key.codePointAt(bit / characterSize)
            let mask = 1 << (characterSize - 1 - (bit % characterSize))
            return codePoint & mask != 0
        }

        public static func length(_ key: JString?) -> Int {
            guard let key else { return 0 }
            return key.length * characterSize
        }

        public static func toBitString(_ key: JString) -> String {
            var builder = ""
            for i in 0..<length(key) {
                builder += isSet(i, key) ? "1" : "0"
                if (i + 1) % 4 == 0 && i < length(key) {
                    builder += " "
                }
            }
            return builder
        }
    }

    private struct Node {
        var key: JString?
        var value: Value?
        var bit: Int
        var left: Int = -1
        var right: Int = -1
    }

    private var nodes: [Node]
    private var entries = 0

    private let rootIndex = 0

    public init() {
        // Root holds no key; its left points at itself and its right holds the
        // value for the empty key.
        nodes = [Node(key: nil, value: nil, bit: -1, left: 0, right: -1)]
    }

    public var count: Int { entries }

    public var isEmpty: Bool { entries == 0 }

    // MARK: - Lookup

    public func get(_ key: JString) -> Value? {
        // The empty key is stored in the root
        if key.isEmpty {
            let right = nodes[rootIndex].right
            return right == -1 ? nil : nodes[right].value
        }

        let nearest = findNearestNode(key)

        if let nearestKey = nodes[nearest].key, nearestKey == key {
            return nodes[nearest].value
        }
        return nil
    }

    public func containsKey(_ key: JString) -> Bool {
        get(key) != nil
    }

    /// True when any key in the trie starts with `prefix`.
    public func containsKeyPrefix(_ prefix: JString) -> Bool {
        // An empty string is a prefix of everything
        if prefix.isEmpty { return true }

        let nearest = findNearestNode(prefix)

        // The nearest node is the root, so no match
        guard let nearestKey = nodes[nearest].key else { return false }

        return nearestKey.startsWith(prefix)
    }

    // MARK: - Mutation

    @discardableResult
    public mutating func put(_ key: JString, _ value: Value) -> Value {
        // The empty key is stored in the root
        if key.isEmpty {
            nodes.append(Node(key: key, value: value, bit: -1))
            nodes[rootIndex].right = nodes.count - 1
            entries += 1
            return value
        }

        let nearest = findNearestNode(key)

        // Key already exists -- replace the value
        if let nearestKey = nodes[nearest].key, nearestKey == key {
            nodes[nearest].value = value
            return value
        }

        let bit = findFirstDifferingBit(key, nodes[nearest].key)
        nodes.append(Node(key: key, value: value, bit: bit))
        insertNode(nodes.count - 1)

        entries += 1
        return value
    }

    // MARK: - Traversal

    public func keys() -> [JString] {
        var result: [JString] = []
        collect(nodes[rootIndex].left, -1) { node in
            if let key = node.key { result.append(key) }
        }
        return result
    }

    public func values() -> [Value] {
        var result: [Value] = []
        collect(nodes[rootIndex].left, -1) { node in
            if let value = node.value { result.append(value) }
        }
        return result
    }

    private func collect(_ index: Int, _ bit: Int, _ visit: (Node) -> Void) {
        guard index != -1 else { return }
        let node = nodes[index]
        guard node.bit > bit else { return }
        collect(node.left, node.bit, visit)
        collect(node.right, node.bit, visit)
        visit(node)
    }

    // MARK: - Internals

    private func findNearestNode(_ key: JString) -> Int {
        var current = nodes[rootIndex].left
        var parent = rootIndex

        while nodes[parent].bit < nodes[current].bit {
            parent = current
            current = StringKeyMapper.isSet(nodes[current].bit, key)
                ? nodes[current].right
                : nodes[current].left
        }
        return current
    }

    /// Leftmost bit index at which the two keys differ.
    private func findFirstDifferingBit(_ key1: JString, _ key2: JString?) -> Int {
        var bit = 0
        while StringKeyMapper.isSet(bit, key1) == StringKeyMapper.isSet(bit, key2) {
            bit += 1
        }
        return bit
    }

    private mutating func insertNode(_ nodeIndex: Int) {
        let nodeBit = nodes[nodeIndex].bit
        let nodeKey = nodes[nodeIndex].key

        var current = nodes[rootIndex].left
        var parent = rootIndex

        while nodes[parent].bit < nodes[current].bit && nodes[current].bit < nodeBit {
            parent = current
            current = StringKeyMapper.isSet(nodes[current].bit, nodeKey)
                ? nodes[current].right
                : nodes[current].left
        }

        if !StringKeyMapper.isSet(nodeBit, nodeKey) {
            nodes[nodeIndex].left = nodeIndex
            nodes[nodeIndex].right = current
        } else {
            nodes[nodeIndex].left = current
            nodes[nodeIndex].right = nodeIndex
        }

        if !StringKeyMapper.isSet(nodes[parent].bit, nodeKey) {
            nodes[parent].left = nodeIndex
        } else {
            nodes[parent].right = nodeIndex
        }
    }
}
