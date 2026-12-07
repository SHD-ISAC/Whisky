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
    public enum RuntimeState: Equatable {
        case missing
        case unverified
        case ready
    }

    public static var runtimeState: RuntimeState {
        let unix = WhiskyWineInstaller.libraryFolder.appending(path: "Wine/lib/wine/x86_64-unix")
        return state(in: unix)
    }

    /// Check exactly the files saved by runtime.sh. Never accept paths from a receipt.
    static func state(in directory: URL) -> RuntimeState {
        let files = [
            "winemac.so",
            "whisky-bridgeplay-0.7.74.dylib",
            ".whisky-bridgeplay-stock.so",
            ".whisky-bridgeplay-runtime.sh"
        ]
        let receipt = directory.appending(path: ".whisky-bridgeplay-driver.sha256")
        let manager = FileManager.default
        if (try? manager.attributesOfItem(atPath: receipt.path)) == nil {
            let partial = files.dropFirst().contains { name in
                (try? manager.attributesOfItem(atPath: directory.appending(path: name).path)) != nil
            }
            return partial ? .unverified : .missing
        }
        guard regularFile(receipt, limit: 512),
              let expected = try? Data(contentsOf: receipt)
        else { return .unverified }
        var actual = ""
        for name in files {
            let file = directory.appending(path: name)
            guard regularFile(file, limit: 16 << 20),
                  let digest = WhiskyWineInstaller.sha256(ofFileAt: file)
            else { return .unverified }
            actual += "\(digest)  \(name)\n"
        }
        return Data(actual.utf8) == expected ? .ready : .unverified
    }

    private static func regularFile(_ url: URL, limit: Int) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? NSNumber
        else { return false }
        return size.intValue > 0 && size.intValue <= limit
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
