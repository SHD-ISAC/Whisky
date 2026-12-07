//
//  BridgeplayFrameGenerationTests.swift
//  WhiskyKitTests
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

import Foundation
@testable import WhiskyKit
import XCTest

final class BridgeplayFrameGenerationTests: XCTestCase {
    func testOnlyAnIntactInstallationCanBeEnabled() throws {
        let manager = FileManager.default
        let dir = manager.temporaryDirectory.appending(path: UUID().uuidString)
        try manager.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: dir) }

        let names = [
            "winemac.so",
            "whisky-bridgeplay-0.7.74.dylib",
            ".whisky-bridgeplay-stock.so",
            ".whisky-bridgeplay-runtime.sh"
        ]
        let receipt = dir.appending(path: ".whisky-bridgeplay-driver.sha256")
        XCTAssertEqual(BridgeplayFrameGeneration.state(in: dir), .missing)
        var manifest = ""
        for name in names {
            let file = dir.appending(path: name)
            try Data(name.utf8).write(to: file)
            let digest = try XCTUnwrap(WhiskyWineInstaller.sha256(ofFileAt: file))
            manifest += "\(digest)  \(name)\n"
        }
        XCTAssertEqual(BridgeplayFrameGeneration.state(in: dir), .unverified)
        try Data("\(manifest.prefix(64))\n".utf8).write(to: receipt)
        XCTAssertEqual(BridgeplayFrameGeneration.state(in: dir), .unverified)
        try Data(manifest.utf8).write(to: receipt)
        XCTAssertEqual(BridgeplayFrameGeneration.state(in: dir), .ready)

        for name in names {
            let file = dir.appending(path: name)
            try Data(repeating: 0, count: name.utf8.count).write(to: file)
            XCTAssertEqual(BridgeplayFrameGeneration.state(in: dir), .unverified)
            try manager.removeItem(at: file)
            XCTAssertEqual(BridgeplayFrameGeneration.state(in: dir), .unverified)
            try Data(name.utf8).write(to: file)
        }
        XCTAssertEqual(BridgeplayFrameGeneration.state(in: dir), .ready)
        let module = dir.appending(path: names[1])
        let copy = dir.appending(path: "other")
        try manager.moveItem(at: module, to: copy)
        try manager.createSymbolicLink(at: module, withDestinationURL: copy)
        XCTAssertEqual(BridgeplayFrameGeneration.state(in: dir), .unverified)
    }
}
