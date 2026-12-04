import Foundation

struct AnyEquatable: Equatable {
    let base: AnyHashable

    init(_ value: some Hashable) {
        self.base = AnyHashable(value)
    }

    static func == (lhs: AnyEquatable, rhs: AnyEquatable) -> Bool {
        lhs.base == rhs.base
    }
}
