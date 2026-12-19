"""Run sidecar/pkt_builder.build_pkt on a JSON plan from stdin and emit JSON parity facts.

Uses Python stdlib + sidecar/pkt_builder.py only so CI and local tests can
cross-check the Dart and Python .pkt compilers without starting the HTTP sidecar.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SIDECAR = ROOT / "sidecar"
if str(SIDECAR) not in sys.path:
    sys.path.insert(0, str(SIDECAR))

import pkt_builder  # noqa: E402
import xml_guard  # noqa: E402


def _extract_xml_facts(xml_bytes: bytes, built_devices: list[dict]) -> tuple[dict, dict]:
    root = xml_guard.fromstring(xml_bytes)
    kind_by_name = {
        str(d.get("name") or ""): str(d.get("type") or "").lower()
        for d in built_devices
    }
    bridge_macs: dict[str, str] = {}
    switch_vlans: dict[str, list[int]] = {}
    for device in root.findall(".//DEVICE"):
        name_el = device.find(".//NAME")
        name = (name_el.text or "").strip() if name_el is not None else ""
        if not name:
            continue
        addr_el = device.find(".//BUILD_IN_ADDR")
        if addr_el is not None and (addr_el.text or "").strip():
            bridge_macs[name] = (addr_el.text or "").strip()
        if kind_by_name.get(name) == "switch":
            vlans_el = device.find(".//VLANS")
            ids: set[int] = set()
            if vlans_el is not None:
                for vlan in vlans_el.findall("VLAN"):
                    raw_num = vlan.get("number")
                    if raw_num is not None and raw_num.isdigit():
                        ids.add(int(raw_num))
            switch_vlans[name] = sorted(ids)
    return bridge_macs, switch_vlans


def main() -> None:
    payload = json.load(sys.stdin)
    plan = payload.get("plan") or {}
    project = str(payload.get("project") or "")
    built = pkt_builder.build_pkt(plan, project=project)
    bridge_macs, switch_vlans = _extract_xml_facts(
        built["xml"], built["devices"]
    )
    out = {
        "status": built["status"],
        "complete": built["complete"],
        "deviceCount": built["deviceCount"],
        "linkCount": built["linkCount"],
        "plannedDevices": built["plannedDevices"],
        "plannedLinks": built["plannedLinks"],
        "devices": built["devices"],
        "links": built["links"],
        "warnings": built["warnings"],
        "missingDevices": built["missingDevices"],
        "missingLinks": built["missingLinks"],
        "modelSubstitutions": built["modelSubstitutions"],
        "interfaceRemappings": built["interfaceRemappings"],
        "bridgeMacs": bridge_macs,
        "switchVlans": switch_vlans,
    }
    json.dump(out, sys.stdout)


if __name__ == "__main__":
    main()
