//
//  BridgeplayFrameGeneration.swift
//  WhiskyKit
//
//  This file is part of Whisky.
//
//  Whisky is free software: you can redistribute it and/or modify it under the terms
//  of the GNU General Public License as published by the Free Software Foundation,
//  either version 3 of the License, or (at your option) any later version.
//
//  Whisky is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
//  without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
//  See the GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License along with Whisky.
//  If not, see https://www.gnu.org/licenses/.
//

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
