import Foundation

/// Core logic for What AI Knows: parsing, the vault, scoring, requests and map geometry.
/// (Not named after the module, so `RMCCore.Category` stays unambiguous in the app.)
public enum CoreInfo {
    public static let formatVersion = "0.1"
}

/// The fact category under a name that doesn't collide with `ObjectiveC.Category` in app code.
public typealias FactCategory = Category
