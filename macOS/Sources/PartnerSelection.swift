import Foundation

/// Only committed choices reach this store. Preserve both classic coat keys
/// and the last classic species so switching back to 0.16 keeps working.
struct PartnerSelection {
    private static let profiles = ["calico","bichon","red-panda","lop","arctic-fox","giant-panda"]
    private static let key = "partner.model"
    let defaults: UserDefaults

    private func tone(_ key: String) -> Int {
        min(3,max(0,defaults.integer(forKey:key)))
    }
    var catTone: Int { tone("partner.cat.tone") }
    var dogTone: Int { tone("partner.dog.tone") }
    var classic: PartnerLook {
        defaults.bool(forKey:"partner.isDog") ? PartnerLook(10+dogTone) : PartnerLook(6+catTone)
    }
    var saved: PartnerLook {
        guard let value = defaults.string(forKey:Self.key),
              let index = Self.profiles.firstIndex(of:value) else { return classic }
        return PartnerLook(index)
    }
    func commit(_ look: PartnerLook) {
        if look.usesNewModel {
            defaults.set(Self.profiles[look.id], forKey:Self.key)
        } else {
            defaults.set(look.tone, forKey:look.dogRig ? "partner.dog.tone" : "partner.cat.tone")
            defaults.set(look.dogRig, forKey:"partner.isDog")
            defaults.removeObject(forKey:Self.key)
        }
    }
}
