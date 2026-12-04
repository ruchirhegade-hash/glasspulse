import Foundation

/// Shared coercion helpers for raw IOKit property dictionary values.
enum IORegistryValue {
    static func doubleValue(_ raw: Any?) -> Double? {
        guard let number = raw as? NSNumber else { return nil }
        let value = number.doubleValue
        return value.isFinite ? value : nil
    }

    static func uint64Value(_ raw: Any?) -> UInt64? {
        guard let number = raw as? NSNumber else { return nil }
        let signed = number.int64Value
        guard signed >= 0 else { return nil }
        return number.uint64Value
    }

    static func boolValue(_ raw: Any?) -> Bool? {
        if let bool = raw as? Bool {
            return bool
        }
        if let number = raw as? NSNumber {
            return number.boolValue
        }
        return nil
    }
}
