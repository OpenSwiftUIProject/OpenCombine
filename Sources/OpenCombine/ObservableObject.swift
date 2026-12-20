//
//  ObservableObject.swift
//  
//
//  Created by Sergej Jaskiewicz on 08/09/2019.
//  Updated by Kyle-Ye on 2026/12/21.
//

/// A type of object with a publisher that emits before the object has changed.
///
/// By default an `ObservableObject` synthesizes an `objectWillChange` publisher that
/// emits the changed value before any of its `@Published` properties changes.
///
///     class Contact : ObservableObject {
///         @Published var name: String
///         @Published var age: Int
///
///         init(name: String, age: Int) {
///             self.name = name
///             self.age = age
///         }
///
///         func haveBirthday() -> Int {
///             age += 1
///         }
///     }
///
///     let john = Contact(name: "John Appleseed", age: 24)
///     cancellable = john.objectWillChange
///         .sink { _ in
///             print("\(john.age) will change")
///         }
///     print(john.haveBirthday())
///     // Prints "24 will change"
///     // Prints "25"
public protocol ObservableObject: AnyObject {

    /// The type of publisher that emits before the object has changed.
    associatedtype ObjectWillChangePublisher: Publisher = ObservableObjectPublisher
        where ObjectWillChangePublisher.Failure == Never

    /// A publisher that emits before the object has changed.
    var objectWillChange: ObjectWillChangePublisher { get }
}

@_spi(ObservableObject)
public protocol _ObservableObjectProperty { // swiftlint:disable:this type_name
    var objectWillChange: ObservableObjectPublisher? { get set }
}

@_spi(ObservableObject)
extension Published: _ObservableObjectProperty {}

// swiftlint:disable:next convenience_type
internal struct ObservableObjectTable {
    internal struct Storage: Hashable {
        internal weak var object: AnyObject?
        internal var identifier: ObjectIdentifier

        internal init(lookup object: AnyObject) {
            self.object = nil
            self.identifier = ObjectIdentifier(object)
        }

        internal init(_ object: AnyObject) {
            self.object = object
            self.identifier = ObjectIdentifier(object)
        }

        internal func hash(into hasher: inout Hasher) {
            hasher.combine(identifier)
        }

        internal static func == (lhs: Storage, rhs: Storage) -> Bool {
            lhs.identifier == rhs.identifier
        }
    }

    private static let lock = UnfairLock.allocate()
    private static var contents: [Storage : ObservableObjectPublisher] = [:]

    private static func collect() -> [ObservableObjectPublisher] {
        let deadKeys = contents.keys.filter { $0.object == nil }
        guard !deadKeys.isEmpty else { return [] }
        var removed: [ObservableObjectPublisher] = []
        removed.reserveCapacity(deadKeys.count)
        for key in deadKeys {
            if let publisher = contents.removeValue(forKey: key) {
                removed.append(publisher)
            }
        }
        return removed
    }

    internal static subscript<Object: ObservableObject>(
        _ object: Object
    ) -> ObservableObjectPublisher {
        let lookupKey = Storage(lookup: object)
        lock.lock()
        return withExtendedLifetime(collect()) {
            defer { lock.unlock() }
            if let existing = contents[lookupKey] {
                return existing
            }
            let newPublisher = ObservableObjectPublisher()
            contents[Storage(object)] = newPublisher
            return newPublisher
        }
    }
}

// Public Apple SDKs strip `@_spi(Reflection)` (`_forEachField(of:options:body:)`) from
// `Swift.swiftinterface`, and `Mirror(reflecting:)` both respects `CustomReflectable`
// and yields value copies that cannot write back through mutating
// `_ObservableObjectProperty.objectWillChange` setters. Calling the underlying
// `libswiftCore` field reflection entry points directly matches `_forEachField` while
// staying uniform across Darwin and non-Darwin platforms.
private struct FieldReflectionMetadata {
    fileprivate let name: UnsafePointer<CChar>? = nil
    fileprivate let freeFunc: (@convention(c) (UnsafePointer<CChar>?) -> Void)? = nil
    fileprivate let isStrong = false
    fileprivate let isVar = false
}

@_silgen_name("swift_reflectionMirror_recursiveCount")
private func getRecursiveChildCount(_ type: Any.Type) -> Int

@_silgen_name("swift_reflectionMirror_recursiveChildMetadata")
private func getChildMetadata(
    _ type: Any.Type,
    index: Int,
    fieldMetadata: UnsafeMutablePointer<FieldReflectionMetadata>
) -> Any.Type

@_silgen_name("swift_reflectionMirror_recursiveChildOffset")
private func getChildOffset(
    _ type: Any.Type,
    index: Int
) -> Int

extension ObservableObject where ObjectWillChangePublisher == ObservableObjectPublisher {

    /// A publisher that emits before the object has changed.
    public var objectWillChange: ObservableObjectPublisher {
        var installedPublisher: ObservableObjectPublisher?
        let objectType: Any.Type = type(of: self)
        let count = getRecursiveChildCount(objectType)
        if count > 0 {
            withExtendedLifetime(self) {
                for index in 0 ..< count {
                    let offset = getChildOffset(objectType, index: index)
                    var metadata = FieldReflectionMetadata()
                    let fieldType = getChildMetadata(objectType,
                                                     index: index,
                                                     fieldMetadata: &metadata)
                    defer { metadata.freeFunc?(metadata.name) }
                    if !applyFields(&installedPublisher, offset, type: fieldType) {
                        break
                    }
                }
            }
        }
        return installedPublisher ?? ObservableObjectTable[self]
    }

    private func applyFields(
        _ publisher: inout ObservableObjectPublisher?,
        _ offset: Int,
        type: Any.Type
    ) -> Bool {
        guard let propertyType = type as? any _ObservableObjectProperty.Type else {
            return true
        }
        func project<Property: _ObservableObjectProperty>(type: Property.Type) -> Bool {
            let pointer = Unmanaged.passUnretained(self)
                .toOpaque()
                .advanced(by: offset)
                .assumingMemoryBound(to: Property.self)
            if let existing = publisher {
                pointer.pointee.objectWillChange = existing
                return true
            }
            if let alreadyInstalled = pointer.pointee.objectWillChange {
                publisher = alreadyInstalled
                return false
            }
            let newPublisher = ObservableObjectPublisher()
            publisher = newPublisher
            pointer.pointee.objectWillChange = newPublisher
            return true
        }
        return project(type: propertyType)
    }
}

/// A publisher that publishes changes from observable objects.
public final class ObservableObjectPublisher: Publisher {

    public typealias Output = Void

    public typealias Failure = Never

    private let lock = UnfairLock.allocate()

    private var connections = Set<Conduit>()

    // TODO: Combine needs this for some reason
    private var identifier: ObjectIdentifier?

    /// Creates an observable object publisher instance.
    public init() {}

    deinit {
        lock.deallocate()
    }

    public func receive<Downstream: Subscriber>(subscriber: Downstream)
        where Downstream.Input == Void, Downstream.Failure == Never
    {
        let inner = Inner(downstream: subscriber, parent: self)
        lock.lock()
        connections.insert(inner)
        lock.unlock()
        subscriber.receive(subscription: inner)
    }

    public func send() {
        lock.lock()
        let connections = self.connections
        lock.unlock()
        for connection in connections {
            connection.send()
        }
    }

    private func remove(_ conduit: Conduit) {
        lock.lock()
        connections.remove(conduit)
        lock.unlock()
    }
}

extension ObservableObjectPublisher {
    private class Conduit: Hashable {

        fileprivate func send() {
            abstractMethod()
        }

        fileprivate static func == (lhs: Conduit, rhs: Conduit) -> Bool {
            return lhs === rhs
        }

        fileprivate func hash(into hasher: inout Hasher) {
            hasher.combine(ObjectIdentifier(self))
        }
    }

    private final class Inner<Downstream: Subscriber>
        : Conduit,
          Subscription,
          CustomStringConvertible,
          CustomReflectable,
          CustomPlaygroundDisplayConvertible
        where Downstream.Input == Void, Downstream.Failure == Never
    {
        private enum State {
            case initialized
            case active
            case terminal
        }

        private weak var parent: ObservableObjectPublisher?
        private let downstream: Downstream
        private let downstreamLock = UnfairRecursiveLock.allocate()
        private let lock = UnfairLock.allocate()
        private var state = State.initialized

        init(downstream: Downstream, parent: ObservableObjectPublisher) {
            self.parent = parent
            self.downstream = downstream
        }

        deinit {
            downstreamLock.deallocate()
            lock.deallocate()
        }

        override func send() {
            lock.lock()
            let state = self.state
            lock.unlock()
            if state == .active {
                downstreamLock.lock()
                _ = downstream.receive()
                downstreamLock.unlock()
            }
        }

        func request(_ demand: Subscribers.Demand) {
            lock.lock()
            if state == .initialized {
                state = .active
            }
            lock.unlock()
        }

        func cancel() {
            lock.lock()
            state = .terminal
            lock.unlock()
            parent?.remove(self)
        }

        var description: String { return "ObservableObjectPublisher" }

        var customMirror: Mirror {
            let children = CollectionOfOne<Mirror.Child>(("downstream", downstream))
            return Mirror(self, children: children)
        }

        var playgroundDescription: Any {
            return description
        }
    }
}
