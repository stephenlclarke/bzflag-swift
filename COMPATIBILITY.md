# Compatibility status

## Automated compatibility contract

The CI job is intentionally derived from the newest upstream release rather than a hand-maintained fixture. It resolves the upstream release tag using the GitHub API (with the Actions token), falls back to the newest semantic version tag when the API is unavailable, and then checks out that ref.

The job fails when this implementation differs from the release in any of these protocol facts:

- `BZ_CONNECT_HEADER` / `BZFLAG\r\n\r\n`;
- `BZ_PROTO_VERSION` / `BZFS` server version;
- every current TCP packet identifier in `Protocol.h`;
- 16-bit big-endian packet framing and the 1,024-byte packet limit;
- fixed-width `MsgEnter` request layout;
- full and compact player-update encodings;
- a live handshake and join acceptance by an upstream `bzfs` compiled from that release.

The code that enforces the source-level contract is [Tools/protocol/verify-upstream-protocol.py](Tools/protocol/verify-upstream-protocol.py). The live participant is [Sources/BZFlagProtocolProbe/main.swift](Sources/BZFlagProtocolProbe/main.swift). A change upstream therefore produces a failing GitHub Actions run with the upstream ref and the incompatible field in its logs.

## Implemented now

- A native macOS 3D game shell: SceneKit world geometry, first-person camera, HUD, radar, low-poly tanks, flags, shots, bases, and teleporters.
- Local arena physics: collision, arena bounds, height-aware jumping, projectiles, reloads, respawn, Ricochet, Rapid Fire, teleports, flags, captures, and simple bots. Held keyboard movement is advanced by the simulation tick rather than keyboard-repeat events.
- A focused BZW parser for world size, boxes, pyramids, walls, bases, teleporters, and obstacle rotation. The renderer preserves the box/pyramid/wall distinction.
- TCP connection, exact BZFlag handshake, frame decoder, `MsgEnter`, `MsgAddPlayer` roster decoding, and full/compact player-update codecs. Roster and player-update data are applied to remote 3D tank state.

## Deliberately still incomplete

“100% compatible” requires more than accepting a join. The following upstream surfaces are not represented as complete and must not be relied on yet:

- Server-driven world download/cache verification and the complete BZW object vocabulary.
- Decoding and applying the remaining game packets (flags, teams, scores, chat, shots, settings, and extension packets) to the Swift simulation.
- UDP state transport, authentication/list-server flow, and negotiated feature flags. Player-update codecs are exact, but the original client uses UDP transport for live high-rate state.
- Full visual and rules parity: textures, sound, effects, mouse/joystick input modes, every flag behaviour, replay/admin paths, and server-side game rules.

This distinction keeps the CI signal honest: a failure means the verified wire contract changed; a successful run does not claim completion of the unimplemented protocol or gameplay surfaces above.

## Extending the contract

When a new packet becomes implemented, add its codec tests under `Tests/BZFlagNetworkTests`, then extend `BZFlagProtocolProbe` or add a second live scenario that makes upstream `bzfs` send and validate that packet. Keep `verify-upstream-protocol.py` authoritative for the release-derived constants so an upstream change remains visible automatically.
