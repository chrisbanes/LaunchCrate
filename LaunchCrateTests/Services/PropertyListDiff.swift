import Foundation

/// Strict, type-aware property-list diff. `NSObject.isEqual` is not used for containers or numbers,
/// because it treats `true == 1` and `1 == 1.0`. Dictionary key order is ignored.
func propertyListDifferences(_ original: Any, _ roundTripped: Any, path: String = "") -> [String] {
    let location = path.isEmpty ? "<root>" : path
    let originalKind = propertyListKind(original)
    let roundTrippedKind = propertyListKind(roundTripped)
    guard originalKind == roundTrippedKind else {
        return ["\(location): \(originalKind) -> \(roundTrippedKind)"]
    }

    switch originalKind {
    case "dict":
        let lhs = original as? [String: Any] ?? [:]
        let rhs = roundTripped as? [String: Any] ?? [:]
        var differences: [String] = []
        for key in Set(lhs.keys).union(rhs.keys).sorted() {
            let child = path.isEmpty ? key : "\(path).\(key)"
            switch (lhs[key], rhs[key]) {
            case let (before?, after?): differences += propertyListDifferences(before, after, path: child)
            case (_?, nil): differences.append("\(child): dropped")
            case (nil, _?): differences.append("\(child): added")
            case (nil, nil): break
            }
        }
        return differences
    case "array":
        let lhs = original as? [Any] ?? []
        let rhs = roundTripped as? [Any] ?? []
        var differences = lhs.count == rhs.count ? [] : ["\(location): count \(lhs.count) -> \(rhs.count)"]
        for index in 0..<min(lhs.count, rhs.count) {
            differences += propertyListDifferences(lhs[index], rhs[index], path: "\(path)[\(index)]")
        }
        return differences
    default:
        return scalarDescription(original) == scalarDescription(roundTripped)
            ? [] : ["\(location): value changed \(scalarDescription(original)) -> \(scalarDescription(roundTripped))"]
    }
}

private func propertyListKind(_ value: Any) -> String {
    let object = value as AnyObject
    let typeID = CFGetTypeID(object)
    if typeID == CFBooleanGetTypeID() { return "bool" }
    if typeID == CFNumberGetTypeID() {
        return CFNumberIsFloatType(object as! CFNumber) ? "real" : "int"
    }
    if value is String { return "string" }
    if value is Date { return "date" }
    if value is Data { return "data" }
    if value is [Any] { return "array" }
    if value is [String: Any] { return "dict" }
    return "other(\(type(of: value)))"
}

private func scalarDescription(_ value: Any) -> String {
    "\(value)"
}
