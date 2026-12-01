//
//  PlaceTriggersTests.swift
//  NoFeedTests
//
//  Saved places: what an arrival or a departure does. The block itself is a
//  `ProfileEnforcer`, covered with the Focus link in `FocusModeLinkTests`.
//

import Testing
import CoreLocation
import DeviceActivity
import Foundation
@testable import NoFeed

struct PlaceTriggersTests {

    private let profile = UUID()

    private func place(enabled: Bool = true) -> SavedPlace {
        SavedPlace(name: "Office", latitude: 12.97, longitude: 77.59,
                   radius: 150, profileID: profile, isEnabled: enabled)
    }

    @Test func arrivingStartsThePlacesProfile() {
        let office = place()
        let response = PlaceTriggers.response(to: office.id.uuidString, state: .satisfied, places: [office])
        #expect(response == .start(profileID: profile, activity: office.activity))
    }

    @Test func leavingEndsIt() {
        let office = place()
        let response = PlaceTriggers.response(to: office.id.uuidString, state: .unsatisfied, places: [office])
        #expect(response == .stop(activity: office.activity))
    }

    @Test func aTurnedOffPlaceIgnoresItsEvents() {
        let office = place(enabled: false)
        #expect(PlaceTriggers.response(to: office.id.uuidString, state: .satisfied, places: [office]) == .ignore)
    }

    @Test func anUnknownPlaceIsIgnored() {
        #expect(PlaceTriggers.response(to: UUID().uuidString, state: .satisfied, places: [place()]) == .ignore)
    }

    /// Each place blocks under its own name, so leaving one never lifts
    /// another's block, and none of them collide with sessions or the Focus.
    @Test func everyPlaceHasItsOwnEnforcer() {
        let a = place(), b = place()
        #expect(a.activity != b.activity)
        #expect(a.activity != .focusModeLink)
        #expect(a.activity.rawValue.hasPrefix("zenly.place."))
    }

    @Test func placesSurviveARoundTrip() throws {
        let office = place()
        let data = try JSONEncoder().encode([office])
        #expect(try JSONDecoder().decode([SavedPlace].self, from: data) == [office])
    }

    /// CLMonitor rejects a name with anything but letters and digits, and the
    /// rejection is a crash at launch (it was: "nofeed.places").
    @Test func theMonitorNameIsLettersAndDigitsOnly() {
        #expect(PlaceTriggers.monitorName.allSatisfy { $0.isLetter || $0.isNumber })
    }

    // MARK: - Easy to stop

    @Test func placesSwitchedOffIgnoreArrivals() {
        let office = place()
        #expect(PlaceTriggers.response(to: office.id.uuidString, state: .satisfied,
                                       places: [office], isOn: false) == .ignore)
    }

    /// "Not this time" holds for the rest of the visit, and leaving still ends
    /// the block and lets the next visit work.
    @Test func aWavedOffVisitStaysQuietUntilYouLeave() {
        let office = place()
        #expect(PlaceTriggers.response(to: office.id.uuidString, state: .satisfied,
                                       places: [office], skipped: [office.id]) == .ignore)
        #expect(PlaceTriggers.response(to: office.id.uuidString, state: .unsatisfied,
                                       places: [office], skipped: [office.id]) == .stop(activity: office.activity))
    }
}
