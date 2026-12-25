import Foundation

/// A value that decodes to `nil` instead of failing, so one odd or missing field, or one
/// odd entry in a list, doesn't drop the rest.
@propertyWrapper
struct Lenient<Value: Decodable>: Decodable {
    let wrappedValue: Value?

    init(wrappedValue: Value?) { self.wrappedValue = wrappedValue }
    init(from decoder: any Decoder) throws { wrappedValue = try? Value(from: decoder) }
}

extension KeyedDecodingContainer {
    func decode<T>(_ type: Lenient<T>.Type, forKey key: Key) throws -> Lenient<T> {
        try decodeIfPresent(type, forKey: key) ?? Lenient(wrappedValue: nil)
    }
}
