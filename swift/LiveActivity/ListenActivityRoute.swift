/// The extension never runs the activity's intents: `LiveActivityIntent` performs them in the app.
enum ListenActivityRoute {
    static func pauseOrResume() async {}
    static func stop() async {}
}
