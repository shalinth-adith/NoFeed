//
//  PlacesView.swift
//  NoFeed
//
//  Saved places: "when I get to the office, block Work". Flat rows in the
//  Quiet style, like Daily limits, with the editor one tap away. A place is
//  saved where the phone is now; there is no map to pick from.
//

import CoreLocation
import SwiftUI
import UIKit

struct PlacesView: View {
    @Environment(PlaceTriggers.self) private var places
    @Environment(ProfileStore.self) private var profiles
    @Environment(\.dismiss) private var dismiss

    @State private var editing: SavedPlace?
    @State private var addingNew = false

    private var tone: Color { ZTheme.tone(forHex: profiles.activeProfile?.accentHex) }

    var body: some View {
        NavigationStack {
            ZStack {
                NoFeedBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text("Places")
                                .font(ZTheme.Font.display(24, weight: .semibold))
                                .foregroundStyle(ZTheme.Palette.textPrimary)
                            Spacer()
                            Button("Done") { dismiss() }
                                .font(ZTheme.Font.body(15))
                                .foregroundStyle(ZTheme.Palette.text(0.55))
                                .frame(minHeight: 44)
                                .accessibilityIdentifier("places-done")
                        }
                        .padding(.bottom, 8)

                        Text("Arrive at a place you saved and its profile\u{2019}s apps are blocked until you leave. Your location stays on your iPhone.")
                            .font(ZTheme.Font.body(14))
                            .foregroundStyle(ZTheme.Palette.text(0.55))
                            .padding(.bottom, 20)

                        if !places.places.isEmpty {
                            masterSwitch
                            QuietHairline(color: ZTheme.Palette.glassFill)
                                .padding(.bottom, 8)
                        }

                        if places.isOn { permissionNotice }

                        ForEach(places.places) { place in
                            row(place)
                                .opacity(places.isOn ? 1 : 0.45)
                            QuietHairline(color: ZTheme.Palette.glassFill)
                        }

                        if places.places.count < PlaceTriggers.maximumPlaces {
                            Button {
                                Haptics.light()
                                places.requestPermission()
                                addingNew = true
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "location")
                                        .font(.system(size: 15, weight: .semibold))
                                    Text("Save where you are now")
                                        .font(ZTheme.Font.display(15, weight: .semibold))
                                }
                                .foregroundStyle(tone.readable)
                                .frame(minHeight: 44)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("places-new")
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 24)
                    .padding(.bottom, 30)
                }
                .scrollIndicators(.hidden)
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $addingNew) { PlaceEditView(place: nil) }
            .sheet(item: $editing) { place in PlaceEditView(place: place) }
        }
    }

    // MARK: - On / off

    /// One switch for all of Places, so stopping it never means deleting
    /// places or turning each one off.
    private var masterSwitch: some View {
        QuietToggleRow(title: "Use places",
                       subtitle: masterSubtitle,
                       isOn: Binding(get: { places.isOn }, set: { places.setOn($0) }),
                       tone: tone)
            .accessibilityIdentifier("places-on")
    }

    /// Kept out of a `?:`: the string extractor skips the second branch of
    /// one, which left the "off" line untranslated.
    private var masterSubtitle: LocalizedStringResource {
        if places.isOn {
            return "Turn off and no place blocks anything until you turn it back on"
        }
        return "Places are off. Nothing blocks on arrival, and arrivals aren\u{2019}t watched"
    }

    // MARK: - Permission

    /// Shown once there is a place to watch and iOS will not let NoFeed watch
    /// it with the app closed.
    @ViewBuilder
    private var permissionNotice: some View {
        if !places.places.isEmpty, !places.canNoticeArrivals {
            let denied = places.authorization == .denied || places.authorization == .restricted
            QuietHelperRow(text: denied
                           ? "Location is off for NoFeed, so arrivals can\u{2019}t be noticed. Turn it on in Settings."
                           : "Choose \u{201C}Always\u{201D} so arrivals are noticed with NoFeed closed.",
                           color: ZTheme.Palette.alert,
                           actionTitle: denied ? "Open Settings" : "Allow",
                           tone: tone) {
                if denied || places.authorization == .authorizedWhenInUse {
                    // iOS shows the Always prompt only once; after that the
                    // choice is in Settings.
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } else {
                    places.requestPermission()
                }
            }
            .padding(.bottom, 16)
            .accessibilityIdentifier("places-permission")
        }
    }

    // MARK: - Rows

    private func row(_ place: SavedPlace) -> some View {
        HStack(spacing: 14) {
            Button {
                Haptics.light()
                editing = place
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: place.name)
                        .font(ZTheme.Font.body(15))
                        .foregroundStyle(ZTheme.Palette.textPrimary)
                    Text(verbatim: subtitle(place))
                        .font(ZTheme.Font.body(12.5))
                        .foregroundStyle(ZTheme.Palette.text(0.55))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("place-row-\(place.name)")

            // The way out of a block that has just started, for when today is
            // not the day. Lasts until you leave.
            if places.isOn, places.isBlocking(place) {
                Button {
                    Haptics.light()
                    places.skipThisVisit(place.id)
                } label: {
                    Text("Not this time")
                        .font(ZTheme.Font.body(13, weight: .medium))
                        .foregroundStyle(tone.readable)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("place-skip-\(place.name)")
            }

            Toggle("", isOn: Binding(get: { place.isEnabled },
                                     set: { places.setEnabled($0, for: place.id) }))
                .labelsHidden()
                .tint(tone)
                .disabled(!places.isOn)
                .accessibilityLabel(Text(verbatim: place.name))
        }
        .padding(.vertical, 14)
    }

    private func subtitle(_ place: SavedPlace) -> String {
        let profile = profiles.profiles.first { $0.id == place.profileID }?.name
            ?? String(localized: "No profile")
        let radius = String(localized: "\(Int(place.radius)) m")
        if places.isOn, places.isBlocking(place) {
            return "\(profile) · \(String(localized: "Blocking now"))"
        }
        if places.isOn, places.skipped.contains(place.id) {
            return "\(profile) · \(String(localized: "Off until you leave"))"
        }
        return "\(profile) · \(radius)"
    }
}

// MARK: - Editor

struct PlaceEditView: View {
    @Environment(PlaceTriggers.self) private var places
    @Environment(ProfileStore.self) private var profiles
    @Environment(\.dismiss) private var dismiss

    private let existing: SavedPlace?
    @State private var name: String
    @State private var profileID: UUID?
    @State private var radius: Double
    @State private var location: CLLocation?
    @State private var locating = false
    @State private var confirmDelete = false

    init(place: SavedPlace?) {
        existing = place
        _name = State(initialValue: place?.name ?? "")
        _profileID = State(initialValue: place?.profileID)
        _radius = State(initialValue: place?.radius ?? 150)
        _location = State(initialValue: place.map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) })
    }

    private var isNew: Bool { existing == nil }
    private var tone: Color {
        ZTheme.tone(forHex: profiles.profiles.first { $0.id == profileID }?.accentHex
                    ?? profiles.activeProfile?.accentHex)
    }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isReady: Bool { location != nil && profileID != nil && !trimmedName.isEmpty }

    private var status: LocalizedStringResource {
        if location == nil { return locating ? "Finding where you are\u{2026}" : "Location isn\u{2019}t available" }
        if trimmedName.isEmpty { return "Give this place a name" }
        if profileID == nil { return "Choose a profile to block here" }
        return "Ready when you are"
    }

    var body: some View {
        NavigationStack {
            QuietEditorScaffold(
                title: isNew ? "New place" : "Edit place",
                cancelTitle: "Cancel",
                status: status,
                statusIsAlert: false,
                ctaTitle: isNew ? "Save place" : "Save changes",
                ctaIdentifier: "place-save",
                isReady: isReady,
                tone: tone,
                onCancel: { dismiss() },
                onSubmit: save
            ) {
                VStack(alignment: .leading, spacing: 0) {
                    QuietFieldLabel(text: "Name")
                    QuietTextField(placeholder: "Office, gym, library", text: $name)
                        .submitLabel(.done)
                        .accessibilityIdentifier("place-name")

                    QuietFieldLabel(text: "Where", topPadding: QuietMetrics.sectionGap)
                    Text(verbatim: whereLine)
                        .font(ZTheme.Font.body(15))
                        .foregroundStyle(ZTheme.Palette.textPrimary)
                        .padding(.vertical, 10)
                    QuietFlowLayout(spacing: 8) {
                        ForEach(PlaceTriggers.radii, id: \.self) { value in
                            QuietChip(title: "\(Int(value)) m", isSelected: radius == value, tone: tone) {
                                radius = value
                            }
                        }
                    }
                    .accessibilityIdentifier("place-radius")

                    QuietFieldLabel(text: "Block", topPadding: QuietMetrics.sectionGap)
                    QuietFlowLayout(spacing: 8) {
                        ForEach(profiles.profiles, id: \.objectID) { profile in
                            QuietChip(title: LocalizedStringResource(stringLiteral: profile.name ?? ""),
                                      isSelected: profileID == profile.id,
                                      tone: ZTheme.tone(forHex: profile.accentHex)) {
                                profileID = profile.id
                            }
                        }
                    }
                    .accessibilityIdentifier("place-profile")
                    QuietHelper(text: "Its apps are blocked while you\u{2019}re here, for twelve hours at most.")
                        .padding(.top, 10)

                    if !isNew {
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            Text("Delete place")
                                .font(ZTheme.Font.body(15))
                                .foregroundStyle(ZTheme.Palette.alert)
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, QuietMetrics.sectionGap)
                        .accessibilityIdentifier("place-delete")
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .task { await locateIfNeeded() }
            .confirmationDialog("Delete this place?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let existing { places.remove(existing) }
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private var whereLine: String {
        if location == nil {
            return locating ? String(localized: "Finding where you are\u{2026}")
                            : String(localized: "Location isn\u{2019}t available. Check Settings › Privacy › Location Services.")
        }
        return isNew
            ? String(localized: "Here, within \(Int(radius)) m")
            : String(localized: "Saved spot, within \(Int(radius)) m")
    }

    private func locateIfNeeded() async {
        guard location == nil else { return }
        if profileID == nil { profileID = profiles.activeProfile?.id }
        locating = true
        location = await places.currentLocation()
        locating = false
    }

    private func save() {
        guard isReady, let location, let profileID else { return }
        var place = existing ?? SavedPlace(name: trimmedName,
                                           latitude: location.coordinate.latitude,
                                           longitude: location.coordinate.longitude,
                                           profileID: profileID)
        place.name = trimmedName
        place.radius = radius
        place.profileID = profileID
        if isNew { places.add(place) } else { places.update(place) }
        dismiss()
    }
}
