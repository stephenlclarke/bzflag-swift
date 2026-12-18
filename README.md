# BZFlag Swift

<!-- markdownlint-disable MD013 MD033 -->
<p>
  <img align="left" hspace="20" src="docs/images/bzflag-swift-icon.png" width="147" alt="BZFlag Swift project icon: a blue tank in a neon arena" />
  <a href="#requirements"><img alt="Platform: macOS 14+" src="https://img.shields.io/badge/apple-macOS%2014%2B-lightgrey?logo=apple&amp;logoColor=white" /></a>
  <a href="https://github.com/stephenlclarke/bzflag-swift/actions/workflows/ci.yml?query=branch%3Amain"><img alt="CI" src="https://github.com/stephenlclarke/bzflag-swift/actions/workflows/ci.yml/badge.svg?branch=main" /></a>
  <a href="https://github.com/stephenlclarke/bzflag-swift/actions/workflows/codeql.yml?query=branch%3Amain"><img alt="CodeQL" src="https://github.com/stephenlclarke/bzflag-swift/actions/workflows/codeql.yml/badge.svg?branch=main" /></a>
  <a href="https://github.com/stephenlclarke/bzflag-swift/actions/workflows/docs.yml?query=branch%3Amain"><img alt="Documentation" src="https://github.com/stephenlclarke/bzflag-swift/actions/workflows/docs.yml/badge.svg?branch=main" /></a>
  <a href="https://sonarcloud.io/summary/new_code?id=stephenlclarke_bzflag-swift"><img alt="Quality Gate Status" src="https://sonarcloud.io/api/project_badges/measure?project=stephenlclarke_bzflag-swift&amp;metric=alert_status" /></a>
  <a href="https://sonarcloud.io/summary/new_code?id=stephenlclarke_bzflag-swift"><img alt="Coverage" src="https://sonarcloud.io/api/project_badges/measure?project=stephenlclarke_bzflag-swift&amp;metric=coverage" /></a>
  <a href="https://sonarcloud.io/summary/new_code?id=stephenlclarke_bzflag-swift"><img alt="Bugs" src="https://sonarcloud.io/api/project_badges/measure?project=stephenlclarke_bzflag-swift&amp;metric=bugs" /></a>
  <a href="https://sonarcloud.io/summary/new_code?id=stephenlclarke_bzflag-swift"><img alt="Code Smells" src="https://sonarcloud.io/api/project_badges/measure?project=stephenlclarke_bzflag-swift&amp;metric=code_smells" /></a>
  <a href="https://sonarcloud.io/summary/new_code?id=stephenlclarke_bzflag-swift"><img alt="Security Rating" src="https://sonarcloud.io/api/project_badges/measure?project=stephenlclarke_bzflag-swift&amp;metric=security_rating" /></a>
  <a href="https://sonarcloud.io/summary/new_code?id=stephenlclarke_bzflag-swift"><img alt="Maintainability Rating" src="https://sonarcloud.io/api/project_badges/measure?project=stephenlclarke_bzflag-swift&amp;metric=sqale_rating" /></a>
  <a href="https://sonarcloud.io/summary/new_code?id=stephenlclarke_bzflag-swift"><img alt="Duplicated Lines" src="https://sonarcloud.io/api/project_badges/measure?project=stephenlclarke_bzflag-swift&amp;metric=duplicated_lines_density" /></a>
  <a href="https://sonarcloud.io/summary/new_code?id=stephenlclarke_bzflag-swift"><img alt="Lines of Code" src="https://sonarcloud.io/api/project_badges/measure?project=stephenlclarke_bzflag-swift&amp;metric=ncloc" /></a>
  <img alt="Repo Visitors" src="https://visitor-badge.laobi.icu/badge?page_id=stephenlclarke.bzflag-swift" />
</p>
<br clear="left" />
<br>
<!-- markdownlint-enable MD033 -->

`bzflag-swift` is an independent native macOS Swift implementation of BZFlag: a multiplayer 3D capture-the-flag tank game. Its playfield is a real SceneKit 3D scene with a first-person camera, classic-style HUD and radar, low-poly tanks, boxes, pyramids, bases, teleporters, flags, shots, and lighting. It does not package, link, or archive upstream source or assets.

The project’s north star is faithful BZFlag behaviour and network interoperability. That is an engineering target—not a claim that every historical or current BZFlag feature is already complete. The current interoperability boundary and next work are explicit in [COMPATIBILITY.md](COMPATIBILITY.md).

## Requirements

- macOS 14 or later
- Swift 6.0 or later

## Build and run

```sh
swift build
swift test
./script/build_and_run.sh
```

When the BZFlag Swift arena is active, the simulation samples held movement keys at the game tick rate. Text fields retain normal typing behaviour:

- `W` / `S` — drive forward / backward
- `A` / `D` — turn left / right
- `Space` — fire
- `Tab` — jump (when the server or a flag permits it)
- `E` — drop the current flag
- `R` — reset the local arena

## Network compatibility gate

The repository has a scheduled GitHub Actions job as well as an on-push gate. It resolves [the newest BZFlag release](https://github.com/BZFlag-Dev/bzflag/releases), clones that exact release, and fails if any of the following drift:

1. the `BZFLAG` connect header or `BZFS` protocol version;
2. the complete current TCP message-code set;
3. handshake plus `MsgEnter` acceptance by a freshly built upstream `bzfs` server.

The final step runs `BZFlagProtocolProbe` against the server from that exact upstream checkout. The Swift client also decodes the upstream `MsgAddPlayer` roster layout and full/compact player-update frames before applying remote tank state to its scene. Therefore a wire-level change in the upstream release breaks the compatibility workflow rather than silently weakening this implementation.

Run the static portion locally:

```sh
python3 Tools/protocol/verify-upstream-protocol.py --ref "$(python3 Tools/protocol/verify-upstream-protocol.py --print-latest-ref)"
```

## Documentation

The [DocC developer documentation][bzflag-docs] covers the world-model and
network-protocol APIs independently of the SceneKit application shell.

[bzflag-docs]: https://stephenlclarke.github.io/projects/bzflag-swift/

Build the same static documentation locally with `make docs`.

## Quality workflow

```sh
make coverage-check
make sonar
```

`make coverage` emits `coverage.lcov` and SonarQube generic `coverage.xml`. The unit coverage gate is 85%; the real TCP transport is deliberately excluded from that unit-instrumentation figure because it is exercised against an upstream `bzfs` process by the protocol-compatibility job. `make sonar` requires `SONAR_TOKEN` (or `SONAR_TOKEN_PERSONAL`). The SonarCloud key is `stephenlclarke_bzflag-swift`.

## Install

```sh
brew tap stephenlclarke/tap
brew install --HEAD stephenlclarke/tap/bzflag-swift
bzflag-swift
```

## License

The Swift implementation, build tooling, and documentation are licensed under the [GNU Affero General Public License v3.0](LICENSE). BZFlag is a separate upstream project; this repository contains no copied upstream source or `original/` archive.

<!-- markdownlint-enable MD013 -->
