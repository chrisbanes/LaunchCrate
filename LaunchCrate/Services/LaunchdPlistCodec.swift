import Foundation

struct LaunchdPlistCodec {
    private static let guidedKeys: Set<String> = [
        "Label", "Program", "ProgramArguments", "RunAtLoad", "KeepAlive", "WorkingDirectory",
        "EnvironmentVariables", "StandardOutPath", "StandardErrorPath", "StartInterval", "StartCalendarInterval"
    ]
    private static let calendarKeys = ["Minute", "Hour", "Weekday", "Day", "Month"]

    func decode(_ data: Data) throws -> LaunchdPlistDocument {
        guard let source = try PropertyListSerialization.propertyList(from: data, format: nil) as? NSDictionary,
              let root = source as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Plist root is not a dictionary"))
        }
        var document = try decode(properties: root)
        document.sourceProperties = source
        return document
    }

    /// Maps a parsed plist to guided fields. A known key whose plist type does not match its guided
    /// field is kept verbatim in `unmappedValues` instead of being dropped.
    private func decode(properties root: [String: Any]) throws -> LaunchdPlistDocument {
        guard let label = root["Label"] as? String, !label.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Missing or empty Label key"))
        }

        var unmapped = root.filter { !Self.guidedKeys.contains($0.key) }.compactMapValues { $0 as? AnyHashable }
        func guided<T>(_ key: String, _ value: T?) -> T? {
            if value == nil, let raw = root[key] as? AnyHashable { unmapped[key] = raw }
            return value
        }

        return LaunchdPlistDocument(
            label: label,
            program: guided("Program", root["Program"] as? String),
            programArguments: guided("ProgramArguments", root["ProgramArguments"] as? [String]) ?? [],
            runAtLoad: guided("RunAtLoad", Self.bool(root["RunAtLoad"])) ?? false,
            keepAlive: guided("KeepAlive", Self.bool(root["KeepAlive"])) ?? false,
            workingDirectory: guided("WorkingDirectory", root["WorkingDirectory"] as? String),
            environmentVariables: guided("EnvironmentVariables", root["EnvironmentVariables"] as? [String: String]) ?? [:],
            standardOutPath: guided("StandardOutPath", root["StandardOutPath"] as? String),
            standardErrorPath: guided("StandardErrorPath", root["StandardErrorPath"] as? String),
            startInterval: guided("StartInterval", Self.integer(root["StartInterval"])),
            startCalendarInterval: guided("StartCalendarInterval", Self.calendarInterval(root["StartCalendarInterval"])),
            unmappedValues: unmapped
        )
    }

    func encode(_ document: LaunchdPlistDocument) throws -> Data {
        let root: NSMutableDictionary
        if let source = document.sourceProperties {
            root = NSMutableDictionary(dictionary: source)
            guard let sourceRoot = source as? [String: Any] else {
                throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Source plist is not a dictionary"))
            }
            applyGuidedFields(of: document, to: root, baseline: try decode(properties: sourceRoot))
        } else {
            root = NSMutableDictionary()
            root["Label"] = document.label
            root["RunAtLoad"] = document.runAtLoad
            if document.unmappedValues["KeepAlive"] == nil { root["KeepAlive"] = document.keepAlive }
            writeOptionalFields(of: document, to: root)
        }

        for (key, value) in document.unmappedValues
        where (document.sourceProperties?[key] as? AnyHashable) != value {
            root[key] = value.base
        }
        return try PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)
    }

    /// Edited guided fields are written; unchanged ones keep the source key exactly as it was
    /// (original object, or absent), so a round trip adds, drops and retypes nothing.
    private func applyGuidedFields(
        of document: LaunchdPlistDocument,
        to root: NSMutableDictionary,
        baseline: LaunchdPlistDocument
    ) {
        func sync<T: Equatable>(_ key: String, _ value: T?, _ original: T?) {
            // An unchanged field keeps the source key; an edited one overwrites it, even a mistyped one.
            if value == original && (document.unmappedValues[key] != nil || baseline.unmappedValues[key] == nil) { return }
            if let value { root[key] = value } else { root.removeObject(forKey: key) }
        }
        func nonEmpty<C: Collection>(_ collection: C) -> C? { collection.isEmpty ? nil : collection }

        sync("Label", document.label, baseline.label)
        sync("Program", document.program, baseline.program)
        sync("ProgramArguments", nonEmpty(document.programArguments), nonEmpty(baseline.programArguments))
        sync("RunAtLoad", document.runAtLoad, baseline.runAtLoad)
        sync("KeepAlive", document.keepAlive, baseline.keepAlive)
        sync("WorkingDirectory", document.workingDirectory, baseline.workingDirectory)
        sync("EnvironmentVariables", nonEmpty(document.environmentVariables), nonEmpty(baseline.environmentVariables))
        sync("StandardOutPath", document.standardOutPath, baseline.standardOutPath)
        sync("StandardErrorPath", document.standardErrorPath, baseline.standardErrorPath)
        sync("StartInterval", document.startInterval, baseline.startInterval)
        sync("StartCalendarInterval", Self.plistValue(document.startCalendarInterval), Self.plistValue(baseline.startCalendarInterval))

        for key in root.allKeys.compactMap({ $0 as? String })
        where !Self.guidedKeys.contains(key) && document.unmappedValues[key] == nil {
            root.removeObject(forKey: key)
        }
    }

    private func writeOptionalFields(of document: LaunchdPlistDocument, to root: NSMutableDictionary) {
        if let program = document.program { root["Program"] = program }
        if !document.programArguments.isEmpty { root["ProgramArguments"] = document.programArguments }
        if let workingDirectory = document.workingDirectory { root["WorkingDirectory"] = workingDirectory }
        if !document.environmentVariables.isEmpty { root["EnvironmentVariables"] = document.environmentVariables }
        if let standardOutPath = document.standardOutPath { root["StandardOutPath"] = standardOutPath }
        if let standardErrorPath = document.standardErrorPath { root["StandardErrorPath"] = standardErrorPath }
        if let startInterval = document.startInterval { root["StartInterval"] = startInterval }
        if let calendar = Self.plistValue(document.startCalendarInterval) { root["StartCalendarInterval"] = calendar }
    }

    // `as? Bool` / `as? Int` bridge any NSNumber (so `<integer>1</integer>` reads as true); check the CF type.
    private static func bool(_ value: Any?) -> Bool? {
        guard let object = value as AnyObject?, CFGetTypeID(object) == CFBooleanGetTypeID() else { return nil }
        return (object as? NSNumber)?.boolValue
    }

    /// Guided only for a single dictionary of the five calendar keys with strict integer values;
    /// arrays and any other form stay unmapped.
    private static func calendarInterval(_ value: Any?) -> LaunchdCalendarInterval? {
        guard let dictionary = value as? [String: Any],
              dictionary.keys.allSatisfy(calendarKeys.contains) else { return nil }
        var components: [String: Int] = [:]
        for (key, raw) in dictionary {
            guard let number = integer(raw) else { return nil }
            components[key] = number
        }
        return LaunchdCalendarInterval(
            minute: components["Minute"], hour: components["Hour"], weekday: components["Weekday"],
            day: components["Day"], month: components["Month"]
        )
    }

    private static func plistValue(_ interval: LaunchdCalendarInterval?) -> [String: Int]? {
        guard let interval else { return nil }
        let values = [interval.minute, interval.hour, interval.weekday, interval.day, interval.month]
        return Dictionary(uniqueKeysWithValues: zip(calendarKeys, values).compactMap { key, value in value.map { (key, $0) } })
    }

    private static func integer(_ value: Any?) -> Int? {
        guard let object = value as AnyObject?, CFGetTypeID(object) == CFNumberGetTypeID(),
              !CFNumberIsFloatType(object as! CFNumber) else { return nil }
        return (object as? NSNumber)?.intValue
    }
}
