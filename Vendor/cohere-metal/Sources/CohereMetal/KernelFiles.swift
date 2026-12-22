import Foundation

/// DictateLocal addition: finds the shaders in an app's Resources, where `Bundle.module` does not look.
enum KernelFiles {
    static func url(_ name: String) -> URL? {
        let inApp = Bundle.main.resourceURL?.appendingPathComponent("cohere-metal_CohereMetal.bundle/\(name).metal")
        if let inApp, FileManager.default.fileExists(atPath: inApp.path) { return inApp }
        return Bundle.module.url(forResource: name, withExtension: "metal")
    }
}
