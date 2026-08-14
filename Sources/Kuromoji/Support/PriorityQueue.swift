//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Binary min-heap, standing in for `java.util.PriorityQueue`.
public struct PriorityQueue<Element> {

    private var storage: [Element] = []
    private let isOrderedBefore: (Element, Element) -> Bool

    public init(isOrderedBefore: @escaping (Element, Element) -> Bool) {
        self.isOrderedBefore = isOrderedBefore
    }

    public var isEmpty: Bool { storage.isEmpty }

    public var count: Int { storage.count }

    public mutating func add(_ element: Element) {
        storage.append(element)
        siftUp(from: storage.count - 1)
    }

    public mutating func poll() -> Element? {
        guard !storage.isEmpty else { return nil }

        storage.swapAt(0, storage.count - 1)
        let element = storage.removeLast()
        if !storage.isEmpty {
            siftDown(from: 0)
        }
        return element
    }

    private mutating func siftUp(from index: Int) {
        var child = index
        while child > 0 {
            let parent = (child - 1) / 2
            guard isOrderedBefore(storage[child], storage[parent]) else { break }
            storage.swapAt(child, parent)
            child = parent
        }
    }

    private mutating func siftDown(from index: Int) {
        var parent = index
        while true {
            let left = parent * 2 + 1
            let right = left + 1
            var candidate = parent

            if left < storage.count, isOrderedBefore(storage[left], storage[candidate]) {
                candidate = left
            }
            if right < storage.count, isOrderedBefore(storage[right], storage[candidate]) {
                candidate = right
            }
            if candidate == parent { return }

            storage.swapAt(parent, candidate)
            parent = candidate
        }
    }
}
