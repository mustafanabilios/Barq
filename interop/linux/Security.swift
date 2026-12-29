import Glibc
public let kSecRandomDefault: Int? = nil
@discardableResult public func SecRandomCopyBytes(_ r: Int?, _ n: Int, _ p: UnsafeMutableRawPointer) -> Int32 { getentropy(p, n) }
