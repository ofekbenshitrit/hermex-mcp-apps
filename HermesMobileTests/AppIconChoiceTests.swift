import XCTest
@testable import HermesMobile

final class AppIconChoiceTests: XCTestCase {
    func testResolvedRoundTripsEveryChoiceAndFallsBackToKuro() {
        for choice in AppIconChoice.allCases {
            XCTAssertEqual(AppIconChoice.resolved(from: choice.alternateIconName), choice)
        }
        XCTAssertEqual(AppIconChoice.resolved(from: "UnknownIcon"), .kuro)
        XCTAssertEqual(AppIconChoice.resolved(from: nil), .kuro)
    }
}
