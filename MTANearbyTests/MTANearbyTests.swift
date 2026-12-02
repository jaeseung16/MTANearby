//
//  MTANearbyTests.swift
//  MTANearbyTests
//
//  Created by Jae Seung Lee on 12/25/22.
//

import XCTest
@testable import MTANearby

@MainActor
final class MTANearbyTests: XCTestCase {

    func testBundledStopsDecode() throws {
        let stops = ViewModel.mtaStops
        XCTAssertFalse(stops.isEmpty)

        let stations = stops.filter { $0.locationType == 1 }
        let platforms = stops.filter { $0.locationType == 0 }
        XCTAssertFalse(stations.isEmpty)
        XCTAssertEqual(platforms.count, stations.count * 2)

        // Every platform points to a parent station, and its ID is the station ID plus N or S.
        for platform in platforms {
            XCTAssertNotNil(ViewModel.stopsById[platform.parentStation], platform.id)
            XCTAssertEqual(String(platform.id.dropLast()), platform.parentStation)
            XCTAssertTrue(platform.id.hasSuffix("N") || platform.id.hasSuffix("S"), platform.id)
        }

        let station = try XCTUnwrap(ViewModel.stopsById["101"])
        XCTAssertEqual(station.name, "Van Cortlandt Park-242 St")
    }

    func testBundledRoutesDecode() {
        XCTAssertFalse(ViewModel.mtaRoutes.isEmpty)
    }

}
