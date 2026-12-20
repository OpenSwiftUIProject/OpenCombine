//
//  ObservableObjectTests.swift
//
//
//  Created by kateinoigakukun on 2020/12/22.
//

import XCTest

#if OPENCOMBINE_COMPATIBILITY_TEST
import Combine

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private typealias Published = Combine.Published

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private typealias ObservableObject = Combine.ObservableObject
#else
@_spi(ObservableObject)
import OpenCombine

private typealias Published = OpenCombine.Published

private typealias ObservableObject = OpenCombine.ObservableObject
#endif

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
final class ObservableObjectTests: XCTestCase {
    var disposeBag = [AnyCancellable]()

    override func tearDown() {
        disposeBag = []
        super.tearDown()
    }

    func testBasicBehavior() {
        let testObject = TestObject()
        var downstreamSubscription1: Subscription?
        let tracking1 = TrackingSubscriberBase<Void, Never>(
            receiveSubscription: { downstreamSubscription1 = $0 }
        )

        testObject.objectWillChange.subscribe(tracking1)
        tracking1.assertHistoryEqual([.subscription("ObservableObjectPublisher")])
        downstreamSubscription1?.request(.max(2))
        tracking1.assertHistoryEqual([.subscription("ObservableObjectPublisher")])
        testObject.state1 += 1
        testObject.state1 += 2
        testObject.state1 += 3
        tracking1.assertHistoryEqual([.subscription("ObservableObjectPublisher"),
                                      .signal,
                                      .signal,
                                      .signal])
        testObject.state2 += 1
        tracking1.assertHistoryEqual([.subscription("ObservableObjectPublisher"),
                                      .signal,
                                      .signal,
                                      .signal,
                                      .signal])
        downstreamSubscription1?.request(.max(10))
        tracking1.assertHistoryEqual([.subscription("ObservableObjectPublisher"),
                                      .signal,
                                      .signal,
                                      .signal,
                                      .signal])

        let tracking2 = TrackingSubscriberBase<Void, Never>(
            receiveSubscription: { $0.request(.unlimited) }
        )
        testObject.objectWillChange.subscribe(tracking2)
        tracking2.assertHistoryEqual([.subscription("ObservableObjectPublisher")])

        testObject.state1 = 42
        tracking1.assertHistoryEqual([.subscription("ObservableObjectPublisher"),
                                      .signal,
                                      .signal,
                                      .signal,
                                      .signal,
                                      .signal])
        tracking2.assertHistoryEqual([.subscription("ObservableObjectPublisher"),
                                      .signal])

        downstreamSubscription1?.cancel()
        testObject.state1 = -1

        tracking1.assertHistoryEqual([.subscription("ObservableObjectPublisher"),
                                      .signal,
                                      .signal,
                                      .signal,
                                      .signal,
                                      .signal])
        tracking2.assertHistoryEqual([.subscription("ObservableObjectPublisher"),
                                      .value(()),
                                      .value(())])
    }

    func testNoFields() {
        let observableObject = NoFields()
        let publisher1 = observableObject.objectWillChange
        let publisher2 = observableObject.objectWillChange
        XCTAssert(publisher1 === publisher2)

        var counter = 0
        publisher1.sink { counter += 1 }.store(in: &disposeBag)
        observableObject.objectWillChange.send()
        XCTAssertEqual(counter, 1)
    }

    func testNoPublishedFields() {
        let observableObject = NoPublishedFields()
        let publisher1 = observableObject.objectWillChange
        let publisher2 = observableObject.objectWillChange
        XCTAssert(publisher1 === publisher2)
    }

    func testNoFieldsWeakReferenceAndCleanup() {
        weak var weakObject: NoFields?
        weak var weakPublisher: ObservableObjectPublisher?
        do {
            let observableObject = NoFields()
            weakObject = observableObject
            let publisher = observableObject.objectWillChange
            weakPublisher = publisher
            XCTAssert(observableObject.objectWillChange === publisher)
        }
        XCTAssertNil(weakObject)

        let anotherObject = NoFields()
        _ = anotherObject.objectWillChange
        XCTAssertNil(weakPublisher)
    }

    func testPublishedFieldIsConstant() {
        let observableObject = PublishedFieldIsConstant()

        let publisher1 = observableObject.objectWillChange
        let publisher2 = observableObject.objectWillChange

        XCTAssert(publisher1 === publisher2,
                  """
                  Even if the Published field is a constant, a publisher \
                  should be installed there.
                  """)
    }

    func testDerivedClassWithPublishedField() {
        let observableObject = ObservedDerivedWithObservedBase()

        var counter = 0

        observableObject.objectWillChange.sink {
            counter += 1
        }.store(in: &disposeBag)

        XCTAssertEqual(observableObject.publishedValue0, 0)
        XCTAssertEqual(observableObject.simpleValue, "what")
        XCTAssertEqual(observableObject.subclassPublished0, 0)
        XCTAssertEqual(observableObject.subclassPublished1, 1)
        XCTAssertEqual(observableObject.subclassPublished2, 2)

        observableObject.publishedValue0 += 5

        XCTAssertEqual(counter, 1)
        XCTAssertEqual(observableObject.publishedValue0, 5)

        Published<String>[_enclosingInstance: observableObject,
                          wrapped: \.simpleValue,
                          storage: \.publishedValue1] += "???"

        XCTAssertEqual(counter, 2)
        XCTAssertEqual(observableObject.simpleValue, "what")

        observableObject.subclassPublished0 += 3

        XCTAssertEqual(counter, 3)
        XCTAssertEqual(observableObject.subclassPublished0, 3)

        observableObject.subclassPublished1 += 3

        XCTAssertEqual(counter, 4)
        XCTAssertEqual(observableObject.subclassPublished1, 4)

        observableObject.subclassPublished2 += 3

        XCTAssertEqual(counter, 5)
        XCTAssertEqual(observableObject.subclassPublished1, 4)
    }

    func testObjCClassSubclass() {
        let observableObject = ObjCClassSubclass()
        let publisher1 = observableObject.objectWillChange
        let publisher2 = observableObject.objectWillChange
        XCTAssert(publisher1 === publisher2)
    }

    func testResilientClassSubclass() {
        let observableObject = ResilientClassSubclass()
        let publisher1 = observableObject.objectWillChange
        let publisher2 = observableObject.objectWillChange

        XCTAssert(publisher1 === publisher2)
    }

    func testResilientClassSubclass2() {
        let observableObject = ResilientClassSubclass2()
        let publisher1 = observableObject.objectWillChange
        let publisher2 = observableObject.objectWillChange

        XCTAssert(publisher1 === publisher2)
    }

    func testGenericClass() {
        let observableObject = GenericClass(123, true)

        var counter = 0

        observableObject.objectWillChange.sink { counter += 1 }.store(in: &disposeBag)
        XCTAssertEqual(counter, 0)
        XCTAssertEqual(observableObject.value1, 123)
        XCTAssertEqual(observableObject.value2, true)

        observableObject.value1 += 1

        XCTAssertEqual(counter, 1)
        XCTAssertEqual(observableObject.value1, 124)

        observableObject.value2.toggle()

        XCTAssertEqual(counter, 2)
        XCTAssertEqual(observableObject.value2, false)
    }

    func testGenericSubclassOfResilientClass() {
        let observableObject = ResilientClassGenericSubclass("hello", true)

        var counter = 0

        observableObject.objectWillChange.sink { counter += 1 }.store(in: &disposeBag)
        XCTAssertEqual(counter, 0)
        XCTAssertEqual(observableObject.value1, "hello")
        XCTAssertEqual(observableObject.value2, true)

        observableObject.value1 += "!"

        XCTAssertEqual(counter, 1)
        XCTAssertEqual(observableObject.value1, "hello!")

        observableObject.value2.toggle()

        XCTAssertEqual(counter, 2)
        XCTAssertEqual(observableObject.value2, false)
    }

    func testGenericSubclassOfResilientClass2() {
        let observableObject = ResilientClassGenericSubclass2("hello", true)

        var counter = 0

        observableObject.objectWillChange.sink { counter += 1 }.store(in: &disposeBag)
        XCTAssertEqual(counter, 0)
        XCTAssertEqual(observableObject.value1, "hello")
        XCTAssertEqual(observableObject.value2, true)

        observableObject.value1 += "!"

        XCTAssertEqual(counter, 1)
        XCTAssertEqual(observableObject.value1, "hello!")

        observableObject.value2.toggle()

        XCTAssertEqual(counter, 2)
        XCTAssertEqual(observableObject.value2, false)

        observableObject.value3.toggle()

        XCTAssertEqual(counter, 3)
        XCTAssertEqual(observableObject.value3, true)
    }

    func testObservableDerivedWithNonObservableBase() {
        let observableObject = ObservedDerivedWithNonObservedBase()
        var counter = 0
        observableObject.objectWillChange.sink { counter += 1 }.store(in: &disposeBag)

        XCTAssertEqual(counter, 0)
        XCTAssertEqual(observableObject.nonObservedBaseValue0, 10)
        XCTAssertEqual(observableObject.nonObservedBaseValue1, .pi)
        XCTAssertEqual(observableObject.observedDerivedValue2,
                       "Asuka is obviously the best girl.")
        XCTAssertEqual(observableObject.observedDerivedValue3, 255)

        observableObject.nonObservedBaseValue0 -= 1
        XCTAssertEqual(counter, 1)
        XCTAssertEqual(observableObject.nonObservedBaseValue0, 9)

        observableObject.nonObservedBaseValue1 *= 2
        XCTAssertEqual(counter, 2)
        XCTAssertEqual(observableObject.nonObservedBaseValue1, 2 * .pi)

        observableObject.observedDerivedValue2 = "Nevermind."
        XCTAssertEqual(counter, 3)
        XCTAssertEqual(observableObject.observedDerivedValue2, "Nevermind.")

        observableObject.observedDerivedValue3 &+= 1
        XCTAssertEqual(counter, 4)
        XCTAssertEqual(observableObject.observedDerivedValue3, 0)
    }

    func testNSObjectSubclass() {
        let observableObject = NSObjectSubclass()
        var counter = 0
        observableObject.objectWillChange.sink { counter += 1 }.store(in: &disposeBag)

        XCTAssertEqual(counter, 0)
        XCTAssertEqual(observableObject.value0, 0)
        XCTAssertEqual(observableObject.value1, 42)

        observableObject.value0 += 1
        XCTAssertEqual(counter, 1)
        XCTAssertEqual(observableObject.value0, 1)

        observableObject.value1 += 1
        XCTAssertEqual(counter, 2)
        XCTAssertEqual(observableObject.value1, 43)
    }

    func testCustomReflectableDoesNotHidePublishedFields() {
        let observableObject = CustomReflectableObject()
        var counter = 0
        let publisher1 = observableObject.objectWillChange
        let publisher2 = observableObject.objectWillChange
        XCTAssert(publisher1 === publisher2)

        publisher1.sink { counter += 1 }.store(in: &disposeBag)
        observableObject.value = 1
        XCTAssertEqual(counter, 1)
        XCTAssertEqual(observableObject.value, 1)
    }

    func testObjCAndResilientTypesWithoutPublishedFields() {
        let number = NSNumber(value: 42)
        let numberPublisher1 = number.objectWillChange
        let numberPublisher2 = number.objectWillChange
        XCTAssert(numberPublisher1 === numberPublisher2)

        let encoder = JSONEncoder()
        let encoderPublisher1 = encoder.objectWillChange
        let encoderPublisher2 = encoder.objectWillChange
        XCTAssert(encoderPublisher1 === encoderPublisher2)
    }

    func testNestedStructPublishedFieldIsIgnored() {
        let observableObject = NestedStructPublishedObject()
        var counter = 0
        let publisher1 = observableObject.objectWillChange
        let publisher2 = observableObject.objectWillChange
        XCTAssert(publisher1 === publisher2)

        publisher1.sink { counter += 1 }.store(in: &disposeBag)
        Just(1).assign(to: &observableObject.nested.published.projectedValue)
        XCTAssertEqual(counter, 0)
    }

    #if !OPENCOMBINE_COMPATIBILITY_TEST
    func testCustomObservableObjectProperty() {
        let observableObject = CustomPropertyObject()
        var counter = 0
        observableObject.objectWillChange.sink { counter += 1 }.store(in: &disposeBag)

        let publisher1 = observableObject.objectWillChange
        let publisher2 = observableObject.objectWillChange
        XCTAssert(publisher1 === publisher2)
        XCTAssert(observableObject.mutatingPublisher === publisher1)
        XCTAssert(observableObject.referencePublisher === publisher1)
        XCTAssert(observableObject.classProperty.objectWillChange === publisher1)

        observableObject.mutatingProperty = 1
        XCTAssertEqual(counter, 1)
        XCTAssertEqual(observableObject.mutatingProperty, 1)

        observableObject.referenceProperty = "updated"
        XCTAssertEqual(counter, 2)
        XCTAssertEqual(observableObject.referenceProperty, "updated")

        observableObject.classProperty.notifyChange()
        XCTAssertEqual(counter, 3)

        observableObject.publishedValue = 99
        XCTAssertEqual(counter, 4)
        XCTAssertEqual(observableObject.publishedValue, 99)
    }

    func testDerivedCustomObservableObjectProperty() {
        let observableObject = DerivedCustomPropertyObject()
        var counter = 0
        observableObject.objectWillChange.sink { counter += 1 }.store(in: &disposeBag)

        let publisher = observableObject.objectWillChange
        XCTAssert(observableObject.basePublisher === publisher)
        XCTAssert(observableObject.derivedPublisher === publisher)

        observableObject.baseProperty = 10
        XCTAssertEqual(counter, 1)
        XCTAssertEqual(observableObject.baseProperty, 10)

        observableObject.derivedProperty = "changed"
        XCTAssertEqual(counter, 2)
        XCTAssertEqual(observableObject.derivedProperty, "changed")

        observableObject.derivedPublished = true
        XCTAssertEqual(counter, 3)
        XCTAssertEqual(observableObject.derivedPublished, true)
    }

    func testCustomObservableObjectPropertyInstallationAndEarlyStop() {
        let observableObject = TrackingPropertyObject()
        let publisher1 = observableObject.objectWillChange
        XCTAssertEqual(observableObject.first.getCount, 1)
        XCTAssertEqual(observableObject.first.setCount, 1)
        XCTAssertEqual(observableObject.second.getCount, 0)
        XCTAssertEqual(observableObject.second.setCount, 1)
        XCTAssert(observableObject.first.storedPublisher === publisher1)
        XCTAssert(observableObject.second.storedPublisher === publisher1)

        let publisher2 = observableObject.objectWillChange
        XCTAssert(publisher1 === publisher2)
        XCTAssertEqual(observableObject.first.getCount, 2)
        XCTAssertEqual(observableObject.first.setCount, 1)
        XCTAssertEqual(observableObject.second.getCount, 0)
        XCTAssertEqual(observableObject.second.setCount, 1)

        let preinstalledObject = TrackingPropertyObject()
        let customPublisher = ObservableObjectPublisher()
        preinstalledObject.first.storedPublisher = customPublisher
        XCTAssert(preinstalledObject.objectWillChange === customPublisher)
        XCTAssertEqual(preinstalledObject.first.getCount, 1)
        XCTAssertEqual(preinstalledObject.first.setCount, 0)
        XCTAssertEqual(preinstalledObject.second.getCount, 0)
        XCTAssertEqual(preinstalledObject.second.setCount, 0)
        XCTAssertNil(preinstalledObject.second.storedPublisher)
    }
    #endif
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private final class NoFields: ObservableObject {}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private final class NoPublishedFields: ObservableObject {
    var field = NoFields()
    var int = 0
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private final class PublishedFieldIsConstant: ObservableObject {
    let publishedValue = Published(initialValue: 42)
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private class ObservedBase: ObservableObject {
    @Published var publishedValue0 = 0
    var publishedValue1 = Published(initialValue: "Hello!")
    let publishedValue2 = Published(initialValue: 42)
    var simpleValue = "what"
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private final class ObservedDerivedWithObservedBase: ObservedBase {
    @Published var subclassPublished0 = 0
    @Published var subclassPublished1 = 1
    @Published var subclassPublished2 = 2
}

#if OPENCOMBINE_COMPATIBILITY_TEST
@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
extension NSNumber: @retroactive ObservableObject {}
#else
extension NSNumber: ObservableObject {}
#endif

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private final class ObjCClassSubclass: NSObject, ObservableObject {
    @Published var published = 10
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private class ResilientClassSubclass: JSONDecoder, ObservableObject, @unchecked Sendable {
    @Published var published0 = 10
    @Published var published1 = "hello!"
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private final class ResilientClassSubclass2: ResilientClassSubclass, @unchecked Sendable {
    @Published var published3 = true
}

#if OPENCOMBINE_COMPATIBILITY_TEST
@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
extension JSONEncoder: @retroactive ObservableObject {}
#else
extension JSONEncoder: ObservableObject {}
#endif

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private final class GenericClass<Value1, Value2>: ObservableObject {
    @Published var value1: Value1
    @Published var value2: Value2

    init(_ value1: Value1, _ value2: Value2) {
        self.value1 = value1
        self.value2 = value2
    }
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private class NonObservedBase {
    @Published var nonObservedBaseValue0 = 10
    @Published var nonObservedBaseValue1 = Double.pi
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private class ObservedDerivedWithNonObservedBase: NonObservedBase, ObservableObject {
    @Published var observedDerivedValue2 = "Asuka is obviously the best girl."
    @Published var observedDerivedValue3: UInt8 = 255
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private class NSObjectSubclass: NSObject, ObservableObject {
    @Published var value0 = 0
    @Published var value1: UInt8 = 42
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private class ResilientClassGenericSubclass<Value1, Value2>
    : JSONDecoder,
      ObservableObject,
      @unchecked Sendable
{
    @Published var value1: Value1
    @Published var value2: Value2

    init(_ value1: Value1, _ value2: Value2) {
        self.value1 = value1
        self.value2 = value2
    }
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private final class ResilientClassGenericSubclass2<Value1, Value2>
    : ResilientClassGenericSubclass<Value1, Value2>, @unchecked Sendable
{
    @Published var value3 = false
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private final class TestObject: ObservableObject {
    @Published var state1: Int
    @Published var state2: Int
    var nonPublished: Int

    init(_ initialValue: Int = 0) {
        _state1 = Published(initialValue: initialValue)
        _state2 = Published(initialValue: initialValue)
        nonPublished = initialValue
    }
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private final class CustomReflectableObject: ObservableObject, CustomReflectable {
    @Published var value = 0

    var customMirror: Mirror {
        Mirror(self, children: EmptyCollection())
    }
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private struct NestedPublishedStruct {
    var published = Published(initialValue: 0)
}

@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 6.0, *)
private final class NestedStructPublishedObject: ObservableObject {
    var nested = NestedPublishedStruct()
}

#if !OPENCOMBINE_COMPATIBILITY_TEST
@propertyWrapper
private struct MutatingObservableProperty<Value>: _ObservableObjectProperty {
    var wrappedValue: Value {
        willSet {
            objectWillChange?.send()
        }
    }

    var objectWillChange: ObservableObjectPublisher?
}

@propertyWrapper
private struct ReferenceObservableProperty<Value>: _ObservableObjectProperty {
    private final class Box {
        var value: Value
        var publisher: ObservableObjectPublisher?

        init(_ value: Value) {
            self.value = value
        }
    }

    private let box: Box

    init(wrappedValue: Value) {
        box = Box(wrappedValue)
    }

    var wrappedValue: Value {
        get { box.value }
        nonmutating set {
            box.publisher?.send()
            box.value = newValue
        }
    }

    var objectWillChange: ObservableObjectPublisher? {
        get { box.publisher }
        set { box.publisher = newValue }
    }
}

private final class ClassObservableProperty: _ObservableObjectProperty {
    var objectWillChange: ObservableObjectPublisher?

    func notifyChange() {
        objectWillChange?.send()
    }
}

private final class CustomPropertyObject: ObservableObject {
    @MutatingObservableProperty var mutatingProperty = 0
    @ReferenceObservableProperty var referenceProperty = "initial"
    let classProperty = ClassObservableProperty()
    @Published var publishedValue = 0

    var mutatingPublisher: ObservableObjectPublisher? {
        _mutatingProperty.objectWillChange
    }

    var referencePublisher: ObservableObjectPublisher? {
        _referenceProperty.objectWillChange
    }
}

private class BaseCustomPropertyObject: ObservableObject {
    @MutatingObservableProperty var baseProperty = 0

    var basePublisher: ObservableObjectPublisher? {
        _baseProperty.objectWillChange
    }
}

private final class DerivedCustomPropertyObject: BaseCustomPropertyObject {
    @MutatingObservableProperty var derivedProperty = "initial"
    @Published var derivedPublished = false

    var derivedPublisher: ObservableObjectPublisher? {
        _derivedProperty.objectWillChange
    }
}

private final class TrackingObservableProperty: _ObservableObjectProperty {
    var storedPublisher: ObservableObjectPublisher?
    var getCount = 0
    var setCount = 0

    var objectWillChange: ObservableObjectPublisher? {
        get {
            getCount += 1
            return storedPublisher
        }
        set {
            setCount += 1
            storedPublisher = newValue
        }
    }
}

private final class TrackingPropertyObject: ObservableObject {
    let first = TrackingObservableProperty()
    let second = TrackingObservableProperty()
}
#endif
