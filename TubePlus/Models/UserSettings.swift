import Foundation

/// Persisted user configuration for TubePlus playback and filtering features.
@MainActor
@Observable
final class UserSettings {
    private enum Keys {
        static let adBlockEnabled = "tubeplus.adBlockEnabled"
        static let backgroundPlayEnabled = "tubeplus.backgroundPlayEnabled"
        static let autoPiPEnabled = "tubeplus.autoPiPEnabled"
        static let sponsorBlockEnabled = "tubeplus.sponsorBlockEnabled"
        static let hideShortsEnabled = "tubeplus.hideShortsEnabled"
        static let hideCommentsEnabled = "tubeplus.hideCommentsEnabled"
        static let hideOpenAppBannerEnabled = "tubeplus.hideOpenAppBannerEnabled"
        static let sponsorCategories = "tubeplus.sponsorCategories"
    }

    private let defaults: UserDefaults

    var adBlockEnabled: Bool {
        didSet { defaults.set(adBlockEnabled, forKey: Keys.adBlockEnabled) }
    }

    var backgroundPlayEnabled: Bool {
        didSet { defaults.set(backgroundPlayEnabled, forKey: Keys.backgroundPlayEnabled) }
    }

    var autoPiPEnabled: Bool {
        didSet { defaults.set(autoPiPEnabled, forKey: Keys.autoPiPEnabled) }
    }

    var sponsorBlockEnabled: Bool {
        didSet { defaults.set(sponsorBlockEnabled, forKey: Keys.sponsorBlockEnabled) }
    }

    var hideShortsEnabled: Bool {
        didSet { defaults.set(hideShortsEnabled, forKey: Keys.hideShortsEnabled) }
    }

    var hideCommentsEnabled: Bool {
        didSet { defaults.set(hideCommentsEnabled, forKey: Keys.hideCommentsEnabled) }
    }

    var hideOpenAppBannerEnabled: Bool {
        didSet { defaults.set(hideOpenAppBannerEnabled, forKey: Keys.hideOpenAppBannerEnabled) }
    }

    var enabledSponsorCategories: Set<SponsorCategory> {
        didSet {
            let rawValues = enabledSponsorCategories.map(\.rawValue)
            defaults.set(rawValues, forKey: Keys.sponsorCategories)
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.adBlockEnabled = defaults.object(forKey: Keys.adBlockEnabled) as? Bool ?? true
        self.backgroundPlayEnabled = defaults.object(forKey: Keys.backgroundPlayEnabled) as? Bool ?? true
        self.autoPiPEnabled = defaults.object(forKey: Keys.autoPiPEnabled) as? Bool ?? false
        self.sponsorBlockEnabled = defaults.object(forKey: Keys.sponsorBlockEnabled) as? Bool ?? true
        self.hideShortsEnabled = defaults.object(forKey: Keys.hideShortsEnabled) as? Bool ?? true
        self.hideCommentsEnabled = defaults.object(forKey: Keys.hideCommentsEnabled) as? Bool ?? false
        self.hideOpenAppBannerEnabled = defaults.object(forKey: Keys.hideOpenAppBannerEnabled) as? Bool ?? true

        if let stored = defaults.stringArray(forKey: Keys.sponsorCategories) {
            self.enabledSponsorCategories = Set(stored.compactMap(SponsorCategory.init(rawValue:)))
        } else {
            self.enabledSponsorCategories = [.sponsor, .selfpromo, .interaction]
        }
    }

    func toggleCategory(_ category: SponsorCategory) {
        if enabledSponsorCategories.contains(category) {
            enabledSponsorCategories.remove(category)
        } else {
            enabledSponsorCategories.insert(category)
        }
    }
}
