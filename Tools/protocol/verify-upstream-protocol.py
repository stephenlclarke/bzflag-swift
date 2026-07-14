#!/usr/bin/env python3
"""Compare this Swift implementation's TCP wire constants with current BZFlag."""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request


UPSTREAM = "https://github.com/BZFlag-Dev/bzflag.git"
ROOT = pathlib.Path(__file__).resolve().parents[2]
SWIFT_PROTOCOL = ROOT / "Sources/BZFlagNetwork/BZProtocol.swift"


def latest_release_ref() -> str:
  headers = {
    "Accept": "application/vnd.github+json",
    "User-Agent": "bzflag-swift-compatibility",
  }
  if token := os.environ.get("GITHUB_TOKEN"):
    headers["Authorization"] = f"Bearer {token}"
  request = urllib.request.Request(
    "https://api.github.com/repos/BZFlag-Dev/bzflag/releases/latest",
    headers=headers,
  )
  try:
    with urllib.request.urlopen(request, timeout=20) as response:
      return json.load(response)["tag_name"]
  except (urllib.error.HTTPError, urllib.error.URLError, KeyError) as error:
    print(f"GitHub release API unavailable ({error}); resolving the newest version tag instead", file=sys.stderr)
    return latest_version_tag()


def latest_version_tag() -> str:
  output = subprocess.run(
    ["git", "ls-remote", "--tags", "--refs", UPSTREAM],
    check=True,
    capture_output=True,
    text=True,
  ).stdout
  candidates: list[tuple[tuple[int, ...], str]] = []
  for line in output.splitlines():
    match = re.search(r"refs/tags/v?(\d+(?:\.\d+)+)$", line)
    if match:
      candidates.append((tuple(int(part) for part in match.group(1).split(".")), match.group(1)))
  if not candidates:
    raise RuntimeError("could not resolve a current BZFlag release tag")
  return max(candidates)[1]


def source_tree(arguments: argparse.Namespace) -> tuple[pathlib.Path, tempfile.TemporaryDirectory[str] | None]:
  if arguments.source:
    return pathlib.Path(arguments.source), None
  temporary = tempfile.TemporaryDirectory(prefix="bzflag-upstream-")
  subprocess.run(["git", "clone", "--depth", "1", "--branch", arguments.ref, UPSTREAM, temporary.name], check=True)
  return pathlib.Path(temporary.name), temporary


def parse_upstream(root: pathlib.Path) -> tuple[str, str, set[int], int, str]:
  version_source = (root / "src/date/buildDate.cxx").read_text(encoding="utf-8")
  version_match = re.search(r'BZ_PROTO_VERSION\s+"([^"]+)"', version_source)
  if not version_match:
    raise RuntimeError("could not read BZ_PROTO_VERSION from upstream")
  header_source = (root / "include/version.h").read_text(encoding="utf-8")
  header_match = re.search(r'BZ_CONNECT_HEADER\s+"([^"]+)"', header_source)
  if not header_match:
    raise RuntimeError("could not read BZ_CONNECT_HEADER from upstream")
  protocol_source = (root / "include/Protocol.h").read_text(encoding="utf-8")
  message_section = protocol_source.split("// server message codes", maxsplit=1)[1].split("// world database codes", maxsplit=1)[0]
  values = {int(value, 16) for value in re.findall(r"const uint16_t\s+Msg\w+\s+=\s+(0x[0-9a-fA-F]+)", message_section)}
  maximum_packet = re.search(r"MaxPacketLen\s+=\s+(\d+)", protocol_source)
  client_link = (root / "src/bzflag/ServerLink.cxx").read_text(encoding="utf-8")
  sends_length_then_code = re.search(
    r"ServerLink::send\([^)]*\).*?nboPackUShort\(buf, len\).*?nboPackUShort\(buf, code\)",
    client_link,
    re.DOTALL,
  )
  if not maximum_packet or not sends_length_then_code:
    raise RuntimeError("could not read the upstream TCP frame layout")
  return version_match.group(1), bytes(header_match.group(1), "utf-8").decode("unicode_escape"), values, int(maximum_packet.group(1)), "length-code"


def parse_swift() -> tuple[str, str, set[int], int, str]:
  source = SWIFT_PROTOCOL.read_text(encoding="utf-8")
  version = re.search(r'protocolVersion\s+=\s+"([^"]+)"', source)
  header = re.search(r'connectHeader\s+=\s+Data\("([^"]+)"\.utf8\)', source)
  maximum_packet = re.search(r"maximumPacketLength\s+=\s+(\d+)", source)
  enum_source = source.split("public enum BZMessageCode", maxsplit=1)[1].split("}", maxsplit=1)[0]
  values = {int(value, 16) for value in re.findall(r"case\s+\w+\s+=\s+(0x[0-9a-fA-F]+)", enum_source)}
  encoded_source = source.split("public var encoded: Data {", maxsplit=1)[1].split("  }", maxsplit=1)[0]
  length_then_code = re.search(r"appendUInt16\(UInt16\(payload\.count\)\).*?appendUInt16\(code\)", encoded_source, re.DOTALL)
  if not version or not header or not maximum_packet or not length_then_code:
    raise RuntimeError("could not read the Swift protocol constants")
  return version.group(1), bytes(header.group(1), "utf-8").decode("unicode_escape"), values, int(maximum_packet.group(1)), "length-code"


def main() -> int:
  parser = argparse.ArgumentParser()
  parser.add_argument("--ref", default=None, help="upstream tag or branch; defaults to the latest release")
  parser.add_argument("--source", help="an existing BZFlag source checkout")
  parser.add_argument("--print-latest-ref", action="store_true")
  arguments = parser.parse_args()
  if arguments.print_latest_ref:
    print(latest_release_ref())
    return 0
  arguments.ref = arguments.ref or latest_release_ref()
  source, temporary = source_tree(arguments)
  try:
    upstream_version, upstream_header, upstream_messages, upstream_maximum_packet, upstream_frame_order = parse_upstream(source)
    swift_version, swift_header, swift_messages, swift_maximum_packet, swift_frame_order = parse_swift()
  finally:
    if temporary:
      temporary.cleanup()
  failures: list[str] = []
  if swift_version != upstream_version:
    failures.append(f"protocol version differs: Swift {swift_version}, upstream {upstream_version}")
  if swift_header != upstream_header:
    failures.append(f"connect header differs: Swift {swift_header!r}, upstream {upstream_header!r}")
  if swift_messages != upstream_messages:
    failures.append(f"message code set differs: missing {sorted(upstream_messages - swift_messages)}, extra {sorted(swift_messages - upstream_messages)}")
  if swift_maximum_packet != upstream_maximum_packet:
    failures.append(f"maximum packet size differs: Swift {swift_maximum_packet}, upstream {upstream_maximum_packet}")
  if swift_frame_order != upstream_frame_order:
    failures.append(f"TCP frame order differs: Swift {swift_frame_order}, upstream {upstream_frame_order}")
  if failures:
    raise SystemExit("\n".join(failures))
  print(f"Protocol parity verified against BZFlag {arguments.ref}: BZFS{upstream_version}, {len(upstream_messages)} TCP message codes, {upstream_frame_order} framing")
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
