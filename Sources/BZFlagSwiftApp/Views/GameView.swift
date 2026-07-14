import BZFlagCore
import SwiftUI

struct GameView: View {
  @Bindable var store: GameStore
  @State private var connectionPanelIsPresented = false
  @State private var controlsArePresented = false

  var body: some View {
    ZStack {
      BZSceneView(match: store.match)
        .ignoresSafeArea()
        .accessibilityLabel("BZFlag 3D arena")

      headsUpDisplay
      crosshair
    }
    .frame(minWidth: 960, minHeight: 640)
    .background(.black)
    .navigationTitle("BZFlag Swift")
    .toolbar {
      ToolbarItemGroup(placement: .primaryAction) {
        Button("Connect") { connectionPanelIsPresented = true }
        Button("Controls") { controlsArePresented = true }
        Button("Fire") { store.perform(.fire) }
        Button("Jump") { store.perform(.jump) }
      }
    }
    .sheet(isPresented: $connectionPanelIsPresented) { connectionPanel }
    .sheet(isPresented: $controlsArePresented) { controlsPanel }
  }

  private var headsUpDisplay: some View {
    VStack(spacing: 0) {
      HStack(alignment: .top) {
        hudCard {
          VStack(alignment: .leading, spacing: 3) {
            Text("BZFLAG")
              .font(.system(.title3, design: .monospaced).weight(.black))
              .foregroundStyle(.white)
            Text(store.match.mode.title.uppercased())
              .font(.caption.weight(.bold))
              .foregroundStyle(.mint)
            Text(store.connectionStatus)
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
        Spacer()
        hudCard {
          VStack(spacing: 2) {
            Text("HEADING \(heading, format: .number.precision(.fractionLength(0)))°")
              .font(.system(.caption, design: .monospaced).weight(.bold))
            Text("ALT \(store.match.localTank.altitude, format: .number.precision(.fractionLength(1)))")
              .font(.system(.caption, design: .monospaced))
              .foregroundStyle(.mint)
          }
        }
      }
      .padding()

      Spacer()

      HStack(alignment: .bottom, spacing: 14) {
        RadarView(match: store.match)
          .frame(width: 210, height: 210)
          .overlay(alignment: .bottomLeading) {
            Text("RADAR")
              .font(.caption.weight(.black))
              .foregroundStyle(.mint)
              .padding(8)
          }
        hudCard {
          VStack(alignment: .leading, spacing: 4) {
            Text(store.statusMessage)
              .font(.caption.weight(.semibold))
            Text("W/S DRIVE  •  A/D TURN  •  SPACE FIRE  •  TAB JUMP  •  E DROP")
              .font(.system(.caption2, design: .monospaced))
              .foregroundStyle(.secondary)
          }
        }
        Spacer()
        hudCard {
          VStack(alignment: .trailing, spacing: 3) {
            Text("SCOREBOARD")
              .font(.caption2.weight(.black))
              .foregroundStyle(.mint)
            ForEach(store.match.orderedTanks.prefix(5)) { tank in
              Text("\(tank.callsign)  \(tank.wins)-\(tank.losses)")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(tank.id == store.match.localPlayerID ? .primary : .secondary)
            }
          }
        }
      }
      .padding()
    }
    .allowsHitTesting(false)
  }

  private var crosshair: some View {
    Canvas { context, size in
      let center = CGPoint(x: size.width / 2, y: size.height / 2)
      var horizontal = Path()
      horizontal.move(to: CGPoint(x: center.x - 12, y: center.y))
      horizontal.addLine(to: CGPoint(x: center.x + 12, y: center.y))
      var vertical = Path()
      vertical.move(to: CGPoint(x: center.x, y: center.y - 12))
      vertical.addLine(to: CGPoint(x: center.x, y: center.y + 12))
      context.stroke(horizontal, with: .color(.white.opacity(0.85)), lineWidth: 1)
      context.stroke(vertical, with: .color(.white.opacity(0.85)), lineWidth: 1)
    }
    .allowsHitTesting(false)
  }

  private var connectionPanel: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Join BZFlag server")
        .font(.title2.weight(.bold))
      Text("The TCP handshake and current release protocol surface are checked against upstream BZFlag in CI. Full server-state replication remains in active development.")
        .foregroundStyle(.secondary)
      TextField("Host", text: $store.serverHost)
        .textFieldStyle(.roundedBorder)
      HStack {
        Button("Connect") {
          store.connect()
          connectionPanelIsPresented = false
        }
        .keyboardShortcut(.defaultAction)
        Button("Disconnect") { store.disconnect() }
        Spacer()
        Button("Close") { connectionPanelIsPresented = false }
      }
      Divider()
      Text(store.connectionStatus).font(.caption)
      Text(store.latestNetworkMessage).font(.caption).foregroundStyle(.secondary)
    }
    .padding(24)
    .frame(width: 520)
  }

  private var controlsPanel: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Tank controls")
        .font(.title2.weight(.bold))
      Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
        controlRow("W / S", "Drive forward / reverse")
        controlRow("A / D", "Turn left / right")
        controlRow("Space", "Fire")
        controlRow("Tab", "Jump when the server or flag permits")
        controlRow("E", "Drop current flag")
        controlRow("R", "Reset local practice arena")
      }
      Text("Movement is sampled by the game simulation, so it no longer depends on the macOS key-repeat rate.")
        .font(.caption)
        .foregroundStyle(.secondary)
      HStack {
        Spacer()
        Button("Close") { controlsArePresented = false }
          .keyboardShortcut(.cancelAction)
      }
    }
    .padding(24)
    .frame(width: 460)
  }

  private var heading: Double {
    let degrees = store.match.localTank.heading * 180 / .pi
    return degrees >= 0 ? degrees : degrees + 360
  }

  private func hudCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    content()
      .padding(10)
      .foregroundStyle(.white)
      .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 8))
      .overlay {
        RoundedRectangle(cornerRadius: 8)
          .stroke(.mint.opacity(0.35), lineWidth: 1)
      }
  }

  @ViewBuilder
  private func controlRow(_ key: String, _ description: String) -> some View {
    GridRow {
      Text(key).font(.system(.body, design: .monospaced).weight(.bold))
      Text(description)
    }
  }
}
