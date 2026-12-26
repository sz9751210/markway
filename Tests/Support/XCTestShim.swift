// A small stand-in for XCTest, which only ships with full Xcode. Used by scripts/test.sh.
@_exported import Foundation

open class XCTestCase { public init() {} }

public enum TestLog {
    public static var failures: [String] = []
}
public struct UnwrapError: Error {}

public func XCTFail(_ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
    TestLog.failures.append("\(file):\(line): \(message.isEmpty ? "failed" : message)")
}
private func check(_ ok: Bool, _ what: String, _ message: String, _ file: StaticString, _ line: UInt) {
    if !ok { XCTFail("\(what) \(message)", file: file, line: line) }
}
/// Runs an assertion body; an error thrown inside counts as a failure, as in XCTest.
private func guarded(_ file: StaticString, _ line: UInt, _ body: () throws -> Void) {
    do { try body() } catch { XCTFail("threw \(error)", file: file, line: line) }
}
public func XCTAssertTrue(_ v: @autoclosure () throws -> Bool, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    guarded(file, line) { check(try v(), "expected true", m(), file, line) }
}
public func XCTAssertFalse(_ v: @autoclosure () throws -> Bool, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    guarded(file, line) { check(!(try v()), "expected false", m(), file, line) }
}
public func XCTAssertNil(_ v: @autoclosure () throws -> Any?, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    guarded(file, line) { check(try v() == nil, "expected nil", m(), file, line) }
}
public func XCTAssertNotNil(_ v: @autoclosure () throws -> Any?, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    guarded(file, line) { check(try v() != nil, "expected a value", m(), file, line) }
}
public func XCTAssertEqual<T: Equatable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    guarded(file, line) { let (x, y) = (try a(), try b()); check(x == y, "\(x) != \(y)", m(), file, line) }
}
public func XCTAssertEqual<T: FloatingPoint>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, accuracy: T, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    guarded(file, line) { let (x, y) = (try a(), try b()); check(abs(x - y) <= accuracy, "\(x) != \(y)", m(), file, line) }
}
public func XCTAssertGreaterThan<T: Comparable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    guarded(file, line) { check(try a() > b(), "not greater", m(), file, line) }
}
public func XCTAssertGreaterThanOrEqual<T: Comparable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    guarded(file, line) { check(try a() >= b(), "less than", m(), file, line) }
}
public func XCTAssertLessThan<T: Comparable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    guarded(file, line) { check(try a() < b(), "not less", m(), file, line) }
}
public func XCTAssertLessThanOrEqual<T: Comparable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    guarded(file, line) { check(try a() <= b(), "greater than", m(), file, line) }
}
public func XCTUnwrap<T>(_ v: @autoclosure () throws -> T?, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) throws -> T {
    if let value = try v() { return value }
    XCTFail("unexpected nil \(m())", file: file, line: line)
    throw UnwrapError()
}

public func XCTAssertThrowsError<T>(_ expression: @autoclosure () throws -> T, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
    let threw: Bool
    do { _ = try expression(); threw = false } catch { threw = true }
    XCTAssertTrue(threw, message.isEmpty ? "expected an error" : message, file: file, line: line)
}
