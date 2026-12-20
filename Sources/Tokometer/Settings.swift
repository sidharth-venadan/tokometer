/// `UserDefaults` keys. Changing one resets that setting for everyone.
enum Settings {
    static let showPercent = "showPercentInMenuBar"
    /// Not in the panel. Turned on with `defaults write <bundle ID> liveUpdates -bool true`.
    static let liveUpdates = "liveUpdates"
    static let notifyWhenWaiting = "notifyWhenWaiting"
}
