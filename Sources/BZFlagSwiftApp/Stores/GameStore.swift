import AppKit
import BZFlagCore
import BZFlagNetwork
import Foundation
import Observation

@MainActor
@Observable
final class GameStore {
  var match = BZFlagMatch()
  var statusMessage = "Local capture-the-flag arena ready."
  var serverHost = "127.0.0.1"
  var connectionStatus = "Offline"
  var latestNetworkMessage = "No protocol frames received."

  @ObservationIgnored private var simulationTimer: Timer?
  @ObservationIgnored private var keyboardMonitor: Any?
  @ObservationIgnored private var network: BZFlagNetworkClient!

  init() {
    network = BZFlagNetworkClient { [weak self] event in
      Task { @MainActor in self?.receive(event) }
    }
    simulationTimer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.advance() }
    }
  }

  func startKeyboardMonitoring() {
    guard keyboardMonitor == nil else { return }
    keyboardMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      guard let self else { return event }
      return self.handleKey(event) ? nil : event
    }
  }

  func stopKeyboardMonitoring() {
    guard let keyboardMonitor else { return }
    NSEvent.removeMonitor(keyboardMonitor)
    self.keyboardMonitor = nil
  }

  func perform(_ command: GameCommand) {
    _ = match.apply(command)
    statusMessage = match.lastEvent
  }

  func connect() {
    let host = serverHost.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !host.isEmpty else {
      connectionStatus = "Enter a BZFlag server hostname."
      return
    }
    connectionStatus = "Connecting to \(host):5154…"
    network.connect(host: host)
  }

  func disconnect() {
    network.disconnect()
    connectionStatus = "Offline"
  }

  func reset() {
    match = BZFlagMatch(world: match.world, mode: match.mode)
    statusMessage = "Local arena reset."
  }

  private func advance() {
    match.step(by: 1 / 30)
  }

  private func handleKey(_ event: NSEvent) -> Bool {
    let reservedModifiers: NSEvent.ModifierFlags = [.command, .control, .option]
    guard NSApp.isActive, event.modifierFlags.intersection(reservedModifiers).isEmpty,
      let characters = event.charactersIgnoringModifiers
    else { return false }
    let command: GameCommand?
    switch characters.lowercased() {
    case "w": command = .moveForward
    case "s": command = .moveBackward
    case "a": command = .turnLeft
    case "d": command = .turnRight
    case " ": command = .fire
    case "\t": command = .jump
    case "e": command = .dropFlag
    case "r": command = .reset
    default: command = nil
    }
    guard let command else { return false }
    perform(command)
    return true
  }

  private func receive(_ event: BZConnectionEvent) {
    switch event {
    case let .connected(playerID):
      connectionStatus = "Connected using BZFS0221 as player \(playerID)."
      let request = BZEnterRequest(team: .red, callsign: match.localTank.callsign)
      network.send(request.packet)
    case let .packet(packet):
      if let code = BZMessageCode(rawValue: packet.code) {
        latestNetworkMessage = "Received \(code) (\(packet.payload.count) bytes)."
        if code == .accept {
          connectionStatus = "Joined server as player \(match.localTank.callsign)."
        }
        if code == .reject {
          connectionStatus = "Server rejected the join request."
        }
      } else {
        latestNetworkMessage = String(format: "Received 0x%04x (%d bytes).", packet.code, packet.payload.count)
      }
      if let update = try? BZPlayerUpdate(packet: packet) {
        latestNetworkMessage = "Player \(update.playerID) update at \(String(format: "%.2f", update.timestamp))."
      }
    case .disconnected:
      connectionStatus = "Disconnected."
    case let .failed(message):
      connectionStatus = "Connection failed: \(message)"
    }
  }
}
