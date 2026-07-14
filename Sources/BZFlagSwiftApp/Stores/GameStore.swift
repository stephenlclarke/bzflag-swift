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
  @ObservationIgnored private var pressedMovementKeys: Set<MovementKey> = []
  @ObservationIgnored private var serverPlayerID: UInt8?
  @ObservationIgnored private var remoteTankIDs: [UInt8: UUID] = [:]

  private enum MovementKey: Hashable {
    case forward
    case backward
    case left
    case right
  }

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
    keyboardMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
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
    match.step(by: 1 / 30, input: activeTankInput)
  }

  private func handleKey(_ event: NSEvent) -> Bool {
    let reservedModifiers: NSEvent.ModifierFlags = [.command, .control, .option]
    guard NSApp.isActive, event.modifierFlags.intersection(reservedModifiers).isEmpty,
      !isTextInputActive, let characters = event.charactersIgnoringModifiers
    else { return false }

    switch characters.lowercased() {
    case "w": return updateMovementKey(.forward, for: event)
    case "s": return updateMovementKey(.backward, for: event)
    case "a": return updateMovementKey(.left, for: event)
    case "d": return updateMovementKey(.right, for: event)
    case " ": return performOneShot(.fire, for: event)
    case "\t": return performOneShot(.jump, for: event)
    case "e": return performOneShot(.dropFlag, for: event)
    case "r": return performOneShot(.reset, for: event)
    default: return false
    }
  }

  private var activeTankInput: TankInput {
    TankInput(
      forward: pressedMovementKeys.contains(.forward),
      backward: pressedMovementKeys.contains(.backward),
      turnLeft: pressedMovementKeys.contains(.left),
      turnRight: pressedMovementKeys.contains(.right)
    )
  }

  private var isTextInputActive: Bool {
    guard let responder = NSApp.keyWindow?.firstResponder else { return false }
    return responder is NSTextView || responder is NSTextField
  }

  private func updateMovementKey(_ key: MovementKey, for event: NSEvent) -> Bool {
    switch event.type {
    case .keyDown:
      pressedMovementKeys.insert(key)
    case .keyUp:
      pressedMovementKeys.remove(key)
    default:
      return false
    }
    return true
  }

  private func performOneShot(_ command: GameCommand, for event: NSEvent) -> Bool {
    guard event.type == .keyDown, !event.isARepeat else { return event.type == .keyUp }
    perform(command)
    return true
  }

  private func receive(_ event: BZConnectionEvent) {
    switch event {
    case let .connected(playerID):
      serverPlayerID = playerID
      connectionStatus = "Connected using BZFS0221 as player \(playerID)."
      let request = BZEnterRequest(team: .automatic, callsign: match.localTank.callsign)
      network.send(request.packet)
    case let .packet(packet):
      if let code = BZMessageCode(rawValue: packet.code) {
        latestNetworkMessage = "Received \(code) (\(packet.payload.count) bytes)."
        if code == .accept {
          connectionStatus = "Joined server as player \(match.localTank.callsign)."
          match.removePracticeBots()
        }
        if code == .reject {
          connectionStatus = "Server rejected the join request."
        }
      } else {
        latestNetworkMessage = String(format: "Received 0x%04x (%d bytes).", packet.code, packet.payload.count)
      }
      if let update = try? BZPlayerUpdate(packet: packet) {
        latestNetworkMessage = "Player \(update.playerID) update at \(String(format: "%.2f", update.timestamp))."
        applyRemotePlayerUpdate(update)
      }
      if let player = try? BZPlayerAdd(packet: packet) {
        applyPlayerDescriptor(player)
      }
      if packet.code == BZMessageCode.removePlayer.rawValue, let playerID = packet.payload.first,
        let tankID = remoteTankIDs.removeValue(forKey: playerID)
      {
        match.removeTank(tankID)
      }
    case .disconnected:
      connectionStatus = "Disconnected."
    case let .failed(message):
      connectionStatus = "Connection failed: \(message)"
    }
  }

  private func applyRemotePlayerUpdate(_ update: BZPlayerUpdate) {
    guard update.playerID != serverPlayerID else { return }
    let tankID: UUID
    if let existing = remoteTankIDs[update.playerID] {
      tankID = existing
    } else {
      tankID = UUID()
      remoteTankIDs[update.playerID] = tankID
    }
    match.applyRemoteTankState(
      id: tankID,
      callsign: "Player \(update.playerID)",
      position: Vector2(x: update.position.x, y: update.position.y),
      altitude: update.position.z,
      heading: Double(update.azimuth),
      isAlive: update.status.contains(.alive)
    )
  }

  private func applyPlayerDescriptor(_ player: BZPlayerAdd) {
    let team = mapTeam(player.team)
    if player.playerID == serverPlayerID {
      match.configureLocalTank(
        callsign: player.callsign,
        team: team,
        wins: Int(player.wins),
        losses: Int(player.losses)
      )
      return
    }
    let tankID = remoteTankIDs[player.playerID] ?? UUID()
    remoteTankIDs[player.playerID] = tankID
    match.configureRemoteTank(
      id: tankID,
      callsign: player.callsign,
      team: team,
      wins: Int(player.wins),
      losses: Int(player.losses)
    )
  }

  private func mapTeam(_ team: BZTeamColor) -> Team {
    switch team {
    case .red: .red
    case .green: .green
    case .blue: .blue
    case .purple: .purple
    case .rabbit, .hunter: .rabbit
    case .rogue, .automatic, .none, .observer: .rogue
    }
  }
}
