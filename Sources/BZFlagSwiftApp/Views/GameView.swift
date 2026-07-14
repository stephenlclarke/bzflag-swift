import BZFlagCore
import SwiftUI

struct GameView: View {
  @Bindable var store: GameStore

  var body: some View {
    NavigationSplitView {
      List {
        Section("Match") {
          LabeledContent("Mode", value: store.match.mode.title)
          LabeledContent("Time", value: store.match.elapsed, format: .number.precision(.fractionLength(1)))
          LabeledContent("Status", value: store.connectionStatus)
        }
        Section("Scoreboard") {
          ForEach(store.match.orderedTanks) { tank in
            VStack(alignment: .leading, spacing: 2) {
              Text("\(tank.callsign)\(tank.id == store.match.localPlayerID ? " (you)" : "")")
              Text("\(tank.team.title) · \(tank.wins) wins / \(tank.losses) losses")
                .font(.caption).foregroundStyle(.secondary)
            }
          }
        }
        Section("Team flags") {
          ForEach(store.match.flags) { flag in
            HStack {
              Text(flag.kind.abbreviation).font(.system(.caption, design: .monospaced).weight(.bold))
              Text(flag.kind.title)
              Spacer()
              Text(flag.isCarried ? "carried" : "field").foregroundStyle(.secondary)
            }
          }
        }
      }
      .listStyle(.sidebar)
      .navigationSplitViewColumnWidth(min: 230, ideal: 270)
    } detail: {
      VStack(spacing: 12) {
        FirstPersonView(match: store.match)
          .frame(minWidth: 700, idealWidth: 960, minHeight: 320, idealHeight: 420)
        HStack(alignment: .top, spacing: 16) {
          RadarView(match: store.match)
            .frame(width: 300, height: 260)
          controls
          connection
        }
        Text(store.statusMessage)
          .frame(maxWidth: .infinity, alignment: .leading)
          .foregroundStyle(.secondary)
      }
      .padding()
      .toolbar {
        ToolbarItemGroup(placement: .primaryAction) {
          Button("Fire") { store.perform(.fire) }
          Button("Jump") { store.perform(.jump) }
          Button("Reset") { store.reset() }
        }
      }
    }
    .navigationTitle("BZFlag Swift")
  }

  private var controls: some View {
    GroupBox("Tank controls") {
      Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
        control("W", "Drive forward", .moveForward)
        control("S", "Drive backward", .moveBackward)
        control("A", "Turn left", .turnLeft)
        control("D", "Turn right", .turnRight)
        control("Space", "Fire", .fire)
        control("Tab", "Jump", .jump)
        control("E", "Drop flag", .dropFlag)
      }
      Divider().padding(.vertical, 4)
      Text("The visible controls and the active-window keyboard drive the same local simulation. Server replication is tracked separately in COMPATIBILITY.md.")
        .font(.caption).foregroundStyle(.secondary)
    }
    .frame(minWidth: 250)
  }

  private var connection: some View {
    GroupBox("BZFlag server") {
      TextField("Host", text: $store.serverHost)
        .textFieldStyle(.roundedBorder)
      HStack {
        Button("Connect") { store.connect() }
        Button("Disconnect") { store.disconnect() }
      }
      Text(store.connectionStatus).font(.caption).foregroundStyle(.secondary)
      Text(store.latestNetworkMessage).font(.caption).foregroundStyle(.secondary)
    }
    .frame(minWidth: 230)
  }

  @ViewBuilder
  private func control(_ key: String, _ title: String, _ command: GameCommand) -> some View {
    GridRow {
      Text(key).font(.system(.body, design: .monospaced).weight(.semibold))
      Button(title) { store.perform(command) }
    }
  }
}
