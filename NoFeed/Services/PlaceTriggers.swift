//
//  PlaceTriggers.swift
//  NoFeed
//
//  Saved places: arriving at one blocks a profile's apps, leaving ends it.
//
//  ## Opt-in, and on the phone only
//
//  Nothing here runs, and location is never asked for, until someone saves a
//  place. The places live in the App Group; where you are is read by iOS's own
//  region monitoring and never stored or sent anywhere. Each place keeps only
//  its centre, a radius and the profile it starts.
//
//  ## How arrival reaches a closed app
//
//  `CLMonitor` watches a circle round each place. With "Always" location, iOS
//  relaunches the app in the background when one is entered or left, and the
//  app has to be listening again straight away: `start()` runs at launch,
//  recreates the monitor under the same name and reads its events.
//
//  ## Easy to stop
//
//  One switch turns Places off: every place's block ends and the monitor stops
//  watching, until it is turned back on. And any single arrival can be waved
//  off with "Not this time", from the arrival notification or the app: that
//  place stays quiet until you leave, then works as usual on the next visit.
//
//  ## The block
//
//  Arriving starts a `ProfileEnforcer` under the place's own name, capped at
//  twelve hours: leaving is one more event iOS does not promise, and a missed
//  one must not keep apps blocked for good. Leaving ends it at once.
//

import CoreLocation
import DeviceActivity
import Foundation
import Observation

struct SavedPlace: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var latitude: Double
    var longitude: Double
    /// Metres. iOS will not reliably notice anything much smaller than 100.
    var radius: Double = 150
    var profileID: UUID
    var isEnabled = true

    var center: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// The enforcer this place registers while you are there.
    var activity: DeviceActivityName { DeviceActivityName("zenly.place.\(id.uuidString)") }
}

@Observable
@MainActor
final class PlaceTriggers: NSObject {
    static let shared = PlaceTriggers()

    /// CLMonitor watches at most 20 conditions per app; ten leaves room.
    static let maximumPlaces = 10
    static let capHours = 12
    static let radii: [Double] = [100, 150, 250, 400]

    private static let storeKey = "savedPlaces"
    private static let onKey = "placesOn"
    private static let skippedKey = "placesSkippedVisit"
    /// Letters only. CLMonitor throws "Monitor name is not valid" for a name
    /// with a dot in it, and it throws from the launch path, so a bad name
    /// would crash every launch once a place exists. Never rename it either:
    /// the monitor's conditions are stored by iOS under this name.
    nonisolated static let monitorName = "NoFeedPlaces"

    private(set) var places: [SavedPlace] = []
    /// The one switch for all of Places. On unless turned off.
    private(set) var isOn: Bool
    /// Places waved off for the current visit. Cleared on leaving.
    private(set) var skipped: Set<UUID>
    /// Bumped whenever a place's block starts or ends. The block itself lives
    /// in `ActivityShieldStore`, which SwiftUI cannot watch, so `isBlocking`
    /// reads this to redraw when it changes.
    private var blockRevision = 0
    private(set) var authorization: CLAuthorizationStatus

    private let manager = CLLocationManager()
    private var monitor: CLMonitor?
    private var listening: Task<Void, Never>?

    private override init() {
        authorization = manager.authorizationStatus
        isOn = AppGroup.defaults.object(forKey: Self.onKey) as? Bool ?? true
        skipped = Set((AppGroup.defaults.stringArray(forKey: Self.skippedKey) ?? []).compactMap(UUID.init))
        super.init()
        manager.delegate = self
        places = Self.load()
    }

    /// "Always": arrivals are noticed with the app closed.
    var canNoticeArrivals: Bool { authorization == .authorizedAlways }

    // MARK: - Starting

    /// Call at launch, including a background launch for a region event.
    /// Does nothing until a place has been saved.
    func start() {
        guard !places.isEmpty, listening == nil else { return }
        print("[NoFeed] PlaceTriggers.start: \(places.count) places")
        listening = Task { [weak self] in
            guard let self else { return }
            let monitor = await CLMonitor(Self.monitorName)
            self.monitor = monitor
            await self.syncConditions()
            do {
                for try await event in await monitor.events {
                    self.handle(identifier: event.identifier, state: event.state)
                }
            } catch {
                print("[NoFeed] PlaceTriggers events ended: \(error)")
            }
            self.listening = nil
        }
    }

    // MARK: - Places

    func add(_ place: SavedPlace) {
        guard places.count < Self.maximumPlaces else { return }
        places.append(place)
        changed()
    }

    func update(_ place: SavedPlace) {
        guard let index = places.firstIndex(where: { $0.id == place.id }) else { return }
        places[index] = place
        // A changed place starts over: the old circle's "you are here" may no
        // longer be true, and the next event will say again if it is.
        endBlock(place)
        changed()
    }

    func remove(_ place: SavedPlace) {
        places.removeAll { $0.id == place.id }
        endBlock(place)
        setSkipped(skipped.subtracting([place.id]))
        changed()
    }

    func setEnabled(_ on: Bool, for id: UUID) {
        guard let index = places.firstIndex(where: { $0.id == id }) else { return }
        places[index].isEnabled = on
        if !on { endBlock(places[index]) }
        changed()
    }

    /// Turn all of Places on or off. Off ends every place's block now and
    /// stops the watching; on starts it again, and iOS reports at once if you
    /// are already at a place.
    func setOn(_ on: Bool) {
        isOn = on
        AppGroup.defaults.set(on, forKey: Self.onKey)
        print("[NoFeed] PlaceTriggers.setOn \(on)")
        if !on {
            for place in places { endBlock(place) }
            setSkipped([])
        }
        changed()
    }

    /// "Not this time": end this place's block now and leave it quiet until
    /// the next time you arrive.
    func skipThisVisit(_ id: UUID) {
        guard let place = places.first(where: { $0.id == id }) else { return }
        print("[NoFeed] PlaceTriggers.skipThisVisit \(place.name)")
        setSkipped(skipped.union([id]))
        endBlock(place)
    }

    func isBlocking(_ place: SavedPlace) -> Bool {
        _ = blockRevision
        return ProfileEnforcer.isBlocking(activity: place.activity)
    }

    // MARK: - Location permission

    /// While-in-use first, then Always: iOS only offers Always to an app that
    /// already has while-in-use, and asking in that order is what it expects.
    func requestPermission() {
        switch authorization {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse: manager.requestAlwaysAuthorization()
        default: break
        }
    }

    /// One fix of where the phone is now, for "Save this place".
    func currentLocation() async -> CLLocation? {
        do {
            for try await update in CLLocationUpdate.liveUpdates() {
                if let location = update.location, location.horizontalAccuracy <= 100 {
                    return location
                }
            }
        } catch {
            print("[NoFeed] PlaceTriggers.currentLocation failed: \(error)")
        }
        return nil
    }

    // MARK: - Private

    private func changed() {
        save()
        if listening == nil {
            start()
        } else {
            Task { await syncConditions() }
        }
    }

    /// Make the monitor watch exactly the enabled places.
    private func syncConditions() async {
        guard let monitor else { return }
        let watched = isOn ? places.filter(\.isEnabled) : []
        let wanted = Dictionary(uniqueKeysWithValues: watched.map { ($0.id.uuidString, $0) })
        for identifier in await monitor.identifiers where wanted[identifier] == nil {
            await monitor.remove(identifier)
        }
        for (identifier, place) in wanted {
            // Re-adding replaces, so a moved centre or new radius takes effect.
            let condition = CLMonitor.CircularGeographicCondition(center: place.center, radius: place.radius)
            await monitor.add(condition, identifier: identifier, assuming: .unsatisfied)
        }
        print("[NoFeed] PlaceTriggers.syncConditions: watching \(wanted.count)")
    }

    /// What a region event means for the places saved.
    enum Response: Equatable {
        case start(profileID: UUID, activity: DeviceActivityName)
        case stop(activity: DeviceActivityName)
        case ignore
    }

    /// Pure, so it can be tested without a monitor. A disabled or forgotten
    /// place ignores its events; its block was already ended when it was
    /// turned off or deleted.
    /// Places switched off, a place turned off, and a visit waved off with
    /// "Not this time" all ignore arrivals; leaving always ends a block.
    nonisolated static func response(to identifier: String,
                                      state: CLMonitor.Event.State,
                                      places: [SavedPlace],
                                      isOn: Bool = true,
                                      skipped: Set<UUID> = []) -> Response {
        guard isOn,
              let place = places.first(where: { $0.id.uuidString == identifier }),
              place.isEnabled else { return .ignore }
        switch state {
        case .satisfied:
            return skipped.contains(place.id) ? .ignore
                : .start(profileID: place.profileID, activity: place.activity)
        case .unsatisfied: return .stop(activity: place.activity)
        default: return .ignore
        }
    }

    func handle(identifier: String, state: CLMonitor.Event.State) {
        let response = Self.response(to: identifier, state: state, places: places,
                                     isOn: isOn, skipped: skipped)
        print("[NoFeed] PlaceTriggers.handle \(identifier): \(response)")
        guard let place = places.first(where: { $0.id.uuidString == identifier }) else { return }
        switch response {
        case .start(let profileID, let activity):
            let started = ProfileEnforcer.start(profileID: profileID, activity: activity,
                                                capHours: Self.capHours)
            blockRevision += 1
            guard let profileName = started else { return }
            // Says what just happened, and offers the way out of it.
            NotificationService.shared.notifyPlaceArrival(placeID: place.id,
                                                          placeName: place.name,
                                                          profileName: profileName)
        case .stop:
            // Leaving also ends a "Not this time": next visit works as usual.
            setSkipped(skipped.subtracting([place.id]))
            endBlock(place)
        case .ignore:
            break
        }
    }

    private func endBlock(_ place: SavedPlace) {
        ProfileEnforcer.stop(activity: place.activity)
        blockRevision += 1
        NotificationService.shared.clearPlaceArrival(placeID: place.id)
    }

    private func setSkipped(_ ids: Set<UUID>) {
        skipped = ids
        AppGroup.defaults.set(ids.map(\.uuidString), forKey: Self.skippedKey)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(places) {
            AppGroup.defaults.set(data, forKey: Self.storeKey)
        }
    }

    private static func load() -> [SavedPlace] {
        guard let data = AppGroup.defaults.data(forKey: storeKey),
              let list = try? JSONDecoder().decode([SavedPlace].self, from: data) else { return [] }
        return list
    }
}

extension PlaceTriggers: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorization = status
            print("[NoFeed] PlaceTriggers authorization: \(status.rawValue)")
            // Straight on to Always once while-in-use is granted, so the
            // person sees both prompts in one go rather than one per visit.
            if status == .authorizedWhenInUse { self.manager.requestAlwaysAuthorization() }
        }
    }
}
