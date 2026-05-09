//
//  Instant_Run_Off_Ballot_CounterUITestsLaunchTests.swift
//  Instant Run-Off Ballot CounterUITests
//
//  Created by macminim4 on 2025-09-27.
//

import XCTest

final class Instant_Run_Off_Ballot_CounterUITestsLaunchTests: XCTestCase {

    override class var runsForEachTargetApplicationUIConfiguration: Bool {
        true
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunch() throws {
        let app = XCUIApplication()
        app.launch()

        // Insert steps here to perform after app launch but before taking a screenshot,
        // such as logging into a test account or navigating somewhere in the app

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Launch Screen"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
