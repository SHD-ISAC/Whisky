// SPDX-License-Identifier: GPL-3.0-or-later
import BridgeplaySettings
import Foundation

/// Per-executable optical-flow interpolation, consumed by the optional Wine Mac driver.
public enum BridgeplayFrameGeneration {
    public static var runtimeInstalled: Bool {
        let unix = WhiskyWineInstaller.libraryFolder.appending(path: "Wine/lib/wine/x86_64-unix")
        let receipt = unix.appending(path: ".whisky-bridgeplay-driver.sha256")
        guard let expected = try? String(contentsOf: receipt, encoding: .utf8),
              expected.count == 65,
              FileManager.default.fileExists(atPath: unix.appending(path: "whisky-bridgeplay-0.7.74.dylib").path)
        else { return false }
        let actual = WhiskyWineInstaller.sha256(ofFileAt: unix.appending(path: "winemac.so"))
        return actual == expected.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func isEnabled(for executable: URL, in bottle: URL) -> Bool {
        whisky_fg_enabled(bottle.path(percentEncoded: false), executable.path(percentEncoded: false))
    }

    public static func setEnabled(_ enabled: Bool, for executable: URL, in bottle: URL) throws {
        let error = whisky_fg_set_enabled(
            bottle.path(percentEncoded: false),
            executable.path(percentEncoded: false),
            enabled
        )
        if error != 0 {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(error))
        }
    }
}
