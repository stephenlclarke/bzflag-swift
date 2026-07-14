import BZFlagCore
import SwiftUI

@main
struct BZFlagSwiftApp: App {
  @State private var store = GameStore()

  var body: some Scene {
    WindowGroup("BZFlag Swift", id: "bzflag-swift") {
      GameView(store: store)
        .onAppear { store.startKeyboardMonitoring() }
        .onDisappear { store.stopKeyboardMonitoring() }
    }
    .commands {
      CommandMenu("BZFlag") {
        Button("Drive Forward") { store.perform(.moveForward) }
        Button("Drive Backward") { store.perform(.moveBackward) }
        Button("Turn Left") { store.perform(.turnLeft) }
        Button("Turn Right") { store.perform(.turnRight) }
        Divider()
        Button("Fire") { store.perform(.fire) }
        Button("Jump") { store.perform(.jump) }
        Button("Drop Flag") { store.perform(.dropFlag) }
        Divider()
        Button("Reset Local Arena") { store.reset() }
      }
    }

    Settings {
      Form {
        LabeledContent("Network protocol", value: "BZFS0221")
        Text("The client validates the server version before it sends a join request.")
          .foregroundStyle(.secondary)
      }
      .padding()
      .frame(width: 420)
    }
  }
}
