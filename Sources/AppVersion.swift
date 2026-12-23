import Foundation

enum AppVersion {
    static let current = label(from: Bundle.main.infoDictionary ?? [:])

    static func label(from info: [String: Any]) -> String {
        func value(_ key: String) -> String? {
            guard let text = (info[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else { return nil }
            return text
        }

        switch (value("CFBundleShortVersionString"), value("CFBundleVersion")) {
        case let (version?, build?): return "\(version) (build \(build))"
        case let (version?, nil): return version
        case let (nil, build?): return "Build \(build)"
        case (nil, nil): return "Version unavailable"
        }
    }
}
