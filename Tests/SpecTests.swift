//
//  SpecTests.swift
//  LeeoKit's release check: policy links, shortcuts and their translations,
//  translation format mismatches — what a type can't catch.
//

import LeeoKit
import XCTest
@testable import TrackpadRemote

final class SpecTests: XCTestCase {
    func testSpecIsReleasable() {
        let report = LeeoPreflight.audit(TrackpadRemoteSpec.self)
        XCTAssertTrue(report.isReleasable, "\(report)")
    }
}
