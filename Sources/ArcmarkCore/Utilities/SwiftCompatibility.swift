import Foundation

#if compiler(<5.9)
extension MainActor {
    /// `MainActor.assumeIsolated` arrived in Swift 5.9; this does the same for older compilers.
    static func assumeIsolated<T>(_ operation: @MainActor () throws -> T) rethrows -> T {
        dispatchPrecondition(condition: .onQueue(.main))
        return try withoutActuallyEscaping(operation) {
            try unsafeBitCast($0, to: (() throws -> T).self)()
        }
    }
}
#endif
