import Foundation
import Network

public enum BZConnectionEvent: Sendable {
  case connected(playerID: UInt8)
  case packet(BZPacket)
  case disconnected
  case failed(String)
}

/// A TCP transport for BZFlag's BZFLAG/BZFS handshake and framed game messages.
public final class BZFlagNetworkClient: @unchecked Sendable {
  public var onEvent: @Sendable (BZConnectionEvent) -> Void

  private let queue = DispatchQueue(label: "com.stephenlclarke.bzflag-swift.network")
  private var connection: NWConnection?
  private var handshakeBytes = Data()
  private var hasHandshake = false
  private var decoder = BZPacketDecoder()

  public init(onEvent: @escaping @Sendable (BZConnectionEvent) -> Void = { _ in }) {
    self.onEvent = onEvent
  }

  public func connect(host: String, port: UInt16 = BZProtocol.serverPort) {
    queue.async { [weak self] in
      guard let self else { return }
      self.disconnectLocked(emitEvent: false)
      self.handshakeBytes.removeAll()
      self.hasHandshake = false
      self.decoder = BZPacketDecoder()
      let connection = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
      self.connection = connection
      connection.stateUpdateHandler = { [weak self] state in
        self?.handleState(state)
      }
      connection.start(queue: self.queue)
    }
  }

  public func send(_ packet: BZPacket) {
    queue.async { [weak self] in
      guard let connection = self?.connection else { return }
      connection.send(content: packet.encoded, completion: .contentProcessed { [weak self] error in
        if let error { self?.emit(.failed(error.localizedDescription)) }
      })
    }
  }

  public func disconnect() {
    queue.async { [weak self] in self?.disconnectLocked(emitEvent: true) }
  }

  private func handleState(_ state: NWConnection.State) {
    switch state {
    case .ready:
      connection?.send(content: BZProtocol.connectHeader, completion: .contentProcessed { [weak self] error in
        if let error { self?.emit(.failed(error.localizedDescription)) }
      })
      receiveLoop()
    case let .failed(error):
      emit(.failed(error.localizedDescription))
      disconnectLocked(emitEvent: false)
    case .cancelled:
      break
    default:
      break
    }
  }

  private func receiveLoop() {
    connection?.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, complete, error in
      guard let self else { return }
      if let data, !data.isEmpty { self.consume(data) }
      if let error {
        self.emit(.failed(error.localizedDescription))
        self.disconnectLocked(emitEvent: false)
        return
      }
      if complete {
        self.disconnectLocked(emitEvent: true)
        return
      }
      self.receiveLoop()
    }
  }

  private func consume(_ data: Data) {
    if !hasHandshake {
      handshakeBytes.append(data)
      guard handshakeBytes.count >= 9 else { return }
      let version = handshakeBytes.prefix(8)
      guard version == BZProtocol.serverVersion else {
        emit(.failed("BZFlag server protocol mismatch: \(String(decoding: version, as: UTF8.self))"))
        disconnectLocked(emitEvent: false)
        return
      }
      let playerID = handshakeBytes[8]
      let trailing = handshakeBytes.dropFirst(9)
      handshakeBytes.removeAll()
      hasHandshake = true
      emit(.connected(playerID: playerID))
      guard !trailing.isEmpty else { return }
      consumeFrames(Data(trailing))
      return
    }
    consumeFrames(data)
  }

  private func consumeFrames(_ data: Data) {
    do {
      for packet in try decoder.append(data) { emit(.packet(packet)) }
    } catch {
      emit(.failed(String(describing: error)))
      disconnectLocked(emitEvent: false)
    }
  }

  private func disconnectLocked(emitEvent: Bool) {
    connection?.stateUpdateHandler = nil
    connection?.cancel()
    connection = nil
    if emitEvent { emit(.disconnected) }
  }

  private func emit(_ event: BZConnectionEvent) {
    onEvent(event)
  }
}
