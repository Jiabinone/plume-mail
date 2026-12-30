import Foundation

/// A deterministic, bounded-capacity in-memory cache with Least-Recently-Used (LRU) eviction.
///
/// Value semantics with O(1) lookup, insertion, update, and removal via an index-backed
/// doubly-linked list. Non-mutating `subscript` reads preserve SwiftUI `@Observable` read
/// hygiene, while `value(forKey:)` and `setValue(_:forKey:)` promote entries to most-recently-used.
public struct BoundedCache<Key: Hashable, Value> {
    fileprivate struct Node {
        let key: Key
        var value: Value
        var prev: Int?
        var next: Int?
    }

    public let capacity: Int

    private var nodes: [Node?] = []
    private var freeIndices: [Int] = []
    private var indexByKey: [Key: Int] = [:]
    private var head: Int? = nil // Most recently used
    private var tail: Int? = nil // Least recently used

    public init(capacity: Int) {
        self.capacity = max(0, capacity)
    }

    public var count: Int {
        indexByKey.count
    }

    public var isEmpty: Bool {
        indexByKey.isEmpty
    }

    /// Values ordered from most-recently-used to least-recently-used.
    public var values: [Value] {
        var result: [Value] = []
        result.reserveCapacity(indexByKey.count)
        var current = head
        while let idx = current, let node = nodes[idx] {
            result.append(node.value)
            current = node.next
        }
        return result
    }

    /// Non-mutating lookup that returns the stored value without altering recency order.
    /// Assigning a non-nil value calls `setValue(_:forKey:)`; assigning `nil` removes the entry.
    public subscript(key: Key) -> Value? {
        get {
            guard let idx = indexByKey[key] else { return nil }
            return nodes[idx]?.value
        }
        set {
            if let newValue {
                setValue(newValue, forKey: key)
            } else {
                removeValue(forKey: key)
            }
        }
    }

    /// Returns the value for `key` and promotes it to most-recently-used.
    public mutating func value(forKey key: Key) -> Value? {
        guard let idx = indexByKey[key], let node = nodes[idx] else {
            return nil
        }
        moveToHead(idx)
        return node.value
    }

    /// Inserts or updates `value` for `key`, promoting it to most-recently-used and evicting
    /// the least-recently-used entry if inserting would exceed `capacity`.
    public mutating func setValue(_ value: Value, forKey key: Key) {
        guard capacity > 0 else { return }

        if let idx = indexByKey[key] {
            nodes[idx]?.value = value
            moveToHead(idx)
            return
        }

        if indexByKey.count >= capacity, let lruIndex = tail, let lruNode = nodes[lruIndex] {
            indexByKey.removeValue(forKey: lruNode.key)
            unlink(lruIndex)
            nodes[lruIndex] = Node(key: key, value: value, prev: nil, next: nil)
            indexByKey[key] = lruIndex
            insertAtHead(lruIndex)
            return
        }

        let newIndex: Int
        if let recycled = freeIndices.popLast() {
            newIndex = recycled
            nodes[newIndex] = Node(key: key, value: value, prev: nil, next: nil)
        } else {
            newIndex = nodes.count
            nodes.append(Node(key: key, value: value, prev: nil, next: nil))
        }
        indexByKey[key] = newIndex
        insertAtHead(newIndex)
    }

    @discardableResult
    public mutating func removeValue(forKey key: Key) -> Value? {
        guard let idx = indexByKey.removeValue(forKey: key), let removed = nodes[idx] else {
            return nil
        }
        unlink(idx)
        nodes[idx] = nil
        freeIndices.append(idx)
        return removed.value
    }

    public mutating func removeAll(where shouldBeRemoved: ((key: Key, value: Value)) throws -> Bool) rethrows {
        var keysToRemove: [Key] = []
        var current = head
        while let idx = current, let node = nodes[idx] {
            let nextIdx = node.next
            if try shouldBeRemoved((key: node.key, value: node.value)) {
                keysToRemove.append(node.key)
            }
            current = nextIdx
        }
        for key in keysToRemove {
            removeValue(forKey: key)
        }
    }

    public mutating func removeAll() {
        nodes.removeAll()
        freeIndices.removeAll()
        indexByKey.removeAll()
        head = nil
        tail = nil
    }

    // MARK: - Doubly-Linked List Helpers

    private mutating func moveToHead(_ idx: Int) {
        guard head != idx else { return }
        unlink(idx)
        insertAtHead(idx)
    }

    private mutating func insertAtHead(_ idx: Int) {
        nodes[idx]?.prev = nil
        nodes[idx]?.next = head
        if let currentHead = head {
            nodes[currentHead]?.prev = idx
        }
        head = idx
        if tail == nil {
            tail = idx
        }
    }

    private mutating func unlink(_ idx: Int) {
        guard let node = nodes[idx] else { return }
        if let prevIdx = node.prev {
            nodes[prevIdx]?.next = node.next
        } else {
            head = node.next
        }
        if let nextIdx = node.next {
            nodes[nextIdx]?.prev = node.prev
        } else {
            tail = node.prev
        }
        nodes[idx]?.prev = nil
        nodes[idx]?.next = nil
    }
}

extension BoundedCache: Sendable where Key: Sendable, Value: Sendable {}
extension BoundedCache.Node: Sendable where Key: Sendable, Value: Sendable {}
