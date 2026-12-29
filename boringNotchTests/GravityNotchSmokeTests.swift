//
//  GravityNotchSmokeTests.swift
//  boringNotchTests
//
//  Fast, headless XCTest smoke suite verifying the synchronized test target
//  and pure-Swift feature namespace compilation.
//

import XCTest

// TODO(integration): If future Wave 2 suites need hosted `@testable import Boring_Notch`
// tests, guard `GravityNotchEntrypoint.main()` in `boringNotch/boringNotchApp.swift` on
// `ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil` before
// setting `TEST_HOST`, so test runs never launch Sparkle, TCC probes, or live notch windows.

final class GravityNotchSmokeTests: XCTestCase {
    func testFeaturesNamespaceIsCompiled() {
        XCTAssertEqual(GravityNotchFeatures.rootGroupName, "Features")
        XCTAssertEqual(
            GravityNotchFeatures.namespaceIdentifier,
            "theboringteam.boringnotch.features"
        )
    }

    func testTestBundleLoadsOnMacOS() {
        let bundle = Bundle(for: Self.self)
        XCTAssertNotNil(bundle.bundleIdentifier)
        XCTAssertTrue(ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 14)
    }
}
