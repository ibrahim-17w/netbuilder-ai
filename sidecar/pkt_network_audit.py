"""Offline .pkt network audit extracted from pt_autopilot.

Reads what a saved Packet Tracer file proves (devices, models, saved configs,
per-port state, Service panels, VLANs, ACL references, links) without opening
Packet Tracer or importing UIA dependencies.
"""
from __future__ import annotations

import hashlib
import os
import re
import time

try:
    import pkt_audit
    import pkt_builder
    import pkt_learning
    import pkt_template_build
except ImportError:  # pragma: no cover - package import fallback
    from . import pkt_audit, pkt_builder, pkt_learning, pkt_template_build

_AUDIT_OFFLINE_UNESCAPE = (("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&"))


def _pkt_config_lines(block: bytes) -> list[str]:
    """Decoded <LINE> texts of a device's saved running config."""
    config = re.search(rb"<RUNNINGCONFIG>(.*?)</RUNNINGCONFIG>", block, re.S)
    if not config:
        return []
    lines = []
    for raw in re.findall(rb"<LINE>(.*?)</LINE>", config.group(1), re.S):
        text = raw.decode("utf-8", "replace")
        for entity, char in _AUDIT_OFFLINE_UNESCAPE:
            text = text.replace(entity, char)
        lines.append(text.strip())
    return lines


def _pkt_interface_facts(block: bytes) -> dict:
    """Saved per-interface state of one device, paired with its config.

    The XML stores no port names; exactly like the template extractor, the
    device's own interface lines (in order) are paired with the <PORT>
    elements of the same family, in document order.  Returns
    ``{interface_name: {family, power, ip, subnet, clock, shutdown,
    no_shutdown, index}}``.
    """
    def val(port: bytes, tag: str) -> str:
        m = re.search(rb"<" + tag.encode() + rb">([^<]*)</"
                      + tag.encode() + rb">", port)
        return m.group(1).decode("utf-8", "replace") if m else ""

    ports = []
    for start, end in pkt_template_build.iter_port_spans(block):
        port = block[start:end]
        ports.append({
            "family": pkt_template_build._family_of_type(
                val(port, "TYPE")),
            "power": val(port, "POWER").lower() == "true",
            "ip": val(port, "IP"),
            "subnet": val(port, "SUBNET"),
            "ip_observed": bool(re.search(rb"<IP(?:\s[^>]*)?\s*(?:>|/>)", port)),
            "mask_observed": bool(re.search(rb"<SUBNET(?:\s[^>]*)?\s*(?:>|/>)", port)),
        })
    by_family: dict[str, list[dict]] = {}
    for port in ports:
        if port["family"]:
            by_family.setdefault(port["family"], []).append(port)

    facts: dict[str, dict] = {}
    current = ""
    blocks: dict[str, list[str]] = {}
    for line in _pkt_config_lines(block):
        match = re.match(r"^interface\s+(\S+)\s*$", line, re.I)
        if match:
            current = match.group(1)
            blocks[current] = []
            continue
        if current:
            blocks[current].append(line.strip())
    for name, sub in blocks.items():
        lowered = [s.lower() for s in sub]
        family = pkt_builder._family_from_request(
            pkt_builder.normalize_port_name(name))
        siblings = by_family.get(family, [])
        # A sub-interface/virtual interface is config, not another physical
        # PORT. Pair only complete one-to-one physical families; an incomplete
        # config must not attribute a different raw port's IP to this name.
        physical = [known for known in blocks
                    if "." not in known and pkt_builder._family_from_request(
                        pkt_builder.normalize_port_name(known)) == family]
        ordinal = physical.index(name) if name in physical else -1
        port = (siblings[ordinal] if family and ordinal >= 0
                and len(physical) == len(siblings) else None)
        # Preserve the existing advisory power/clock diagnostics. The added
        # address proof flags below are stricter and never use this fallback.
        advisory_port = siblings[ordinal] if 0 <= ordinal < len(siblings) else None
        clock = ""
        for text in sub:
            m = re.match(r"^clock rate\s+(\d+)$", text, re.I)
            if m:
                clock = m.group(1)
        facts[name] = {
            "family": family,
            "index": ordinal,
            "power": advisory_port["power"] if advisory_port else None,
            "ip": port["ip"] if port else "",
            "subnet": port["subnet"] if port else "",
            "ip_observed": port["ip_observed"] if port else False,
            "mask_observed": port["mask_observed"] if port else False,
            "clock": clock,
            "shutdown": "shutdown" in lowered and "no shutdown" not in lowered,
            "no_shutdown": "no shutdown" in lowered,
            "ip_in_config": any(re.match(r"^ip address\s+\S+\s+\S+$", s)
                                for s in lowered),
        }
    return facts


def _cli_kind(kind: str) -> bool:
    return str(kind or "").strip().lower() in ("router", "switch",
                                               "multilayer switch")


def _pkt_saved_service_states(block: bytes) -> dict:
    """Only actual saved enabled flags; missing is unknown, never off.

    Kept separate from the older service/detail inventory, which intentionally
    omitted several disabled panels and is still used by the audit UI.
    """
    panels = {
        "dhcp": "DHCP_SERVER", "dns": "DNS_SERVER", "http": "HTTP_SERVER",
        "https": "HTTPS_SERVER", "aaa": "ACS_SERVER", "ftp": "FTP_SERVER",
        "email": "EMAIL_SERVER", "syslog": "SYSLOG_SERVER", "ntp": "NTP_SERVER",
        "tftp": "TFTP_SERVER", "dhcpv6": "DHCPV6_SERVER", "snmp": "SNMP_MANAGER",
        "iot": "REGISTRATION_SEVER", "vm": "IOX_VM_MANAGER",
    }
    states = {}
    for role, tag in panels.items():
        bodies = re.findall(
            rb"<" + tag.encode() + rb"(?:\s[^>]*)?>(.*?)</" + tag.encode() + rb">",
            block, re.S)
        if not bodies:
            continue
        flag_tag = b"SMTP_ENABLED" if role == "email" else b"ENABLED"
        flags = []
        for body in bodies:
            match = re.search(
                rb"<" + flag_tag + rb">\s*([^<]*)\s*</" + flag_tag + rb">", body)
            value = match.group(1).strip().lower() if match else b""
            flags.append(
                True if value in (b"1", b"true")
                else False if value in (b"0", b"false") else None
            )
        states[role] = (
            True if True in flags
            else False if all(flag is False for flag in flags) else None
        )
    if "https" not in states:
        http = re.search(
            rb"<HTTP_SERVER(?:\s[^>]*)?>(.*?)</HTTP_SERVER>", block, re.S)
        match = re.search(
            rb"<HTTPSENABLED>\s*([^<]*)</HTTPSENABLED>",
            http.group(1)) if http else None
        if match:
            value = match.group(1).strip().lower()
            states["https"] = (
                True if value in (b"1", b"true")
                else False if value in (b"0", b"false") else None
            )
    return states


def _default_audit_summary(devices: list) -> dict:
    by_type: dict[str, int] = {}
    severity = {"high": 0, "medium": 0, "info": 0}
    interfaces = {"up": 0, "down": 0, "administratively_down": 0, "unknown": 0}
    finding_count = 0
    for dev in devices:
        kind = str(dev.get("type") or "device")
        by_type[kind] = by_type.get(kind, 0) + 1
        for iface in dev.get("interfaces") or []:
            status = str(iface.get("status") or "unknown").replace(" ", "_")
            interfaces[status] = interfaces.get(status, 0) + 1
        for finding in dev.get("findings") or []:
            finding_count += 1
            sev = str(finding.get("severity") or "info")
            severity[sev] = severity.get(sev, 0) + 1
    return {
        "device_count": len(devices),
        "by_type": by_type,
        "finding_count": finding_count,
        "severity": severity,
        "interfaces": interfaces,
        "red_dots": 0,
    }


def pkt_audit_network(path: str, project: str = "", *,
                      resolve_path=None, summarize=None) -> dict:
    """Audit a saved .pkt OFFLINE: no Packet Tracer, no window, no clicks."""
    path = resolve_path(path, must_exist=True) if resolve_path else os.path.abspath(os.path.expanduser(path))
    project = (project or "default").strip() or "default"
    # One read supplies BOTH the decoder and digest. A path may be replaced
    # while the audit runs; a second independent hash read could bind old
    # observations to new bytes and falsely refresh an old success.
    with open(path, "rb") as stream:
        saved_bytes = stream.read()
    xml = pkt_builder.pkt_codec.decrypt_pkt(saved_bytes)
    artifact_hash = hashlib.sha256(saved_bytes).hexdigest()
    inventory_complete = bool(
        re.search(rb"<PACKETTRACER5(?:\s[^>]*)?>", xml)
        and b"</PACKETTRACER5>" in xml
        and len(re.findall(rb"<DEVICE(?:\s[^>]*)?>", xml))
        == len(re.findall(rb"<DEVICE>.*?</DEVICE>", xml, re.S))
        == len(re.findall(rb"</DEVICE\s*>", xml)))
    try:
        proven_repairs = pkt_learning.verified_repairs(project)
    except Exception:  # noqa: BLE001 - never fail an audit over memory
        proven_repairs = {}
    devices_report = []
    interface_facts_by_device: dict[str, dict] = {}
    config_lines_by_device: dict[str, list[str]] = {}
    for block in re.findall(rb"<DEVICE>.*?</DEVICE>", xml, re.S):
        name_match = re.search(
            rb'<NAME translate="true">([^<]*)</NAME>', block)
        name = name_match.group(1).decode("utf-8", "replace") \
            if name_match else ""
        type_match = re.search(rb"<TYPE ([^>]*)>([^<]*)<", block)
        model = ""
        kind = ""
        if type_match:
            attrs = type_match.group(1)
            kind = type_match.group(2).decode("utf-8", "replace")
            attr = re.search(rb'(?<![A-Za-z])model="([^"]*)"', attrs)
            if attr:
                model = attr.group(1).decode("utf-8", "replace")
            if not model:
                attr = re.search(rb'customModel="([^"]*)"', attrs)
                if attr:
                    model = attr.group(1).decode("utf-8", "replace")
        config_lines = _pkt_config_lines(block)
        config_lines_by_device[name] = config_lines
        facts = _pkt_interface_facts(block)
        interface_facts_by_device[name] = facts
        interfaces = []
        findings = []
        counter = {"n": 0}

        def add(severity: str, text: str, fix_cli=None):
            counter["n"] += 1
            klass = pkt_learning.finding_class({
                "severity": severity, "text": text})
            proven = (proven_repairs.get(klass) or {}) if klass else {}
            findings.append({
                "id": f"{name}:offline:{counter['n']}",
                "severity": severity,
                "text": text,
                "fix_cli": list(fix_cli or []),
                "fix_pc": False,
                "offline_advice": True,
                "fixedBefore": int(proven.get("count", 0)),
            })

        for ifname, fact in facts.items():
            power = fact["power"]
            status = ("up" if power else "administratively down") \
                if power is not None else "unknown"
            interfaces.append({"name": ifname, "status": status,
                               "ip": fact["ip"], "mask": fact["subnet"],
                               "ipObserved": fact["ip_observed"],
                               "maskObserved": fact["mask_observed"],
                               "source": "saved-port",
                               "clock": fact["clock"]})
            if not _cli_kind(kind):
                continue
            if fact["ip_in_config"] and fact["ip_observed"] and not fact["ip"]:
                match = re.search(
                    rf"interface\s+{re.escape(ifname)}.*?ip address\s+(\S+)\s+(\S+)",
                    "\n".join(config_lines), re.I | re.S)
                wanted_ip = match.group(1) if match else ""
                wanted_mask = match.group(2) if match else ""
                add("high", f"{ifname} has 'ip address' in its config but "
                            "the saved port carries no IP - Packet Tracer "
                            "starts it unconfigured",
                    fix_cli=[f"interface {ifname}",
                             f"ip address {wanted_ip} {wanted_mask}".strip()])
            elif fact["ip"] and not fact["ip_in_config"]:
                add("info", f"{ifname} carries saved IP {fact['ip']} but the "
                            "running config has no 'ip address' for it")

        logical = re.search(rb"<LOGICAL(?:\s[^>]*)?>(.*?)</LOGICAL>", block, re.S)
        position = {}
        if logical:
            for axis in ("x", "y"):
                value = re.search(
                    rb"<" + axis.upper().encode() + rb">([^<]+)</"
                    + axis.upper().encode() + rb">",
                    logical.group(1))
                if value:
                    try:
                        coordinate = float(value.group(1))
                        if coordinate == coordinate and abs(coordinate) != float("inf"):
                            position[axis] = coordinate
                    except ValueError:
                        pass
        devices_report.append({
            "name": name,
            "type": kind or "device",
            "model": model,
            "interfaces": interfaces,
            "interfacesComplete": bool(interfaces) and all(f["ipObserved"] for f in interfaces),
            "config_lines": len(config_lines),
            "findings": findings,
            "services": [],
            "serviceStates": _pkt_saved_service_states(block),
            **({"position": position} if len(position) == 2 else {}),
            "probes": [],
            "ipcfg": {},
        })

    device_by_name = {d["name"]: d for d in devices_report}

    def add_diagnostic(device_name: str, kind: str, severity: str,
                       text: str, evidence: dict | None = None) -> None:
        owner = device_by_name.get(device_name)
        if owner is None:
            return
        index = len(owner["findings"]) + 1
        owner["findings"].append({
            "id": f"{device_name}:offline:{kind}:{index}",
            "kind": kind,
            "category": kind.split("_")[0],
            "severity": severity,
            "text": text,
            "evidence": dict(evidence or {}),
            "fix_cli": [],
            "fix_pc": False,
            "offline_advice": True,
        })

    service_inventory = pkt_audit.server_services(xml)
    for device in devices_report:
        name = device["name"]
        rows = service_inventory.get(name, [])
        device["services"] = rows
        for row in rows:
            service = str(row.get("service") or "").lower()
            detail = str(row.get("detail") or "")
            if not row.get("enabled"):
                continue
            if service == "dhcp" and re.search(r"\b0 pool", detail, re.I):
                add_diagnostic(
                    name, "dhcp_empty_pools", "medium",
                    "DHCP is enabled, but the saved server has no configured "
                    "address pool. Clients cannot receive leases from this "
                    "server until a pool is added.",
                    {"service": service, "detail": detail},
                )
            elif service == "dns" and re.search(r"\b0 record", detail, re.I):
                add_diagnostic(
                    name, "dns_empty_records", "medium",
                    "DNS is enabled, but the saved server has no host records. "
                    "Name lookups need records and a client configured to use "
                    "this server.",
                    {"service": service, "detail": detail},
                )

    switch_configs: dict[str, dict] = {}
    defined_vlans: dict[str, set[int]] = {}
    acl_definitions: dict[str, set[str]] = {}
    acl_references: dict[str, list[tuple[str, str]]] = {}
    for device in devices_report:
        name = device["name"]
        kind = str(device.get("type") or "").strip().lower()
        lines = config_lines_by_device.get(name, [])
        vlan_ids: set[int] = {1}
        interfaces: dict[str, dict] = {}
        current = ""
        definitions: set[str] = set()
        references: list[tuple[str, str]] = []
        for raw_line in lines:
            line = raw_line.strip()
            low = line.lower()
            vlan_match = re.match(r"^vlan\s+(\d+)\b", line, re.I)
            if vlan_match:
                vlan_ids.add(int(vlan_match.group(1)))
            if low.startswith("interface "):
                current = line.split(None, 1)[1].strip()
                interfaces.setdefault(current, {"mode": "", "access": None,
                                                 "allowed": None})
                continue
            if current:
                entry = interfaces[current]
                mode = re.match(r"^switchport\s+mode\s+(access|trunk)\b", line, re.I)
                if mode:
                    entry["mode"] = mode.group(1).lower()
                access = re.match(r"^switchport\s+access\s+vlan\s+(\d+)\b", line, re.I)
                if access:
                    entry["access"] = int(access.group(1))
                allowed = re.match(r"^switchport\s+trunk\s+allowed\s+vlan\s+(.+)$", line, re.I)
                if allowed and not re.match(r"^(?:add|remove|except)\b", allowed.group(1), re.I):
                    values: set[int] = set()
                    valid = True
                    for part in allowed.group(1).split(","):
                        range_match = re.fullmatch(r"\s*(\d+)(?:\s*-\s*(\d+))?\s*", part)
                        if not range_match:
                            valid = False
                            break
                        first = int(range_match.group(1))
                        last = int(range_match.group(2) or first)
                        if first < 1 or last > 4094 or first > last:
                            valid = False
                            break
                        values.update(range(first, last + 1))
                    if valid:
                        entry["allowed"] = values
            access_list = re.match(r"^access-list\s+(\S+)\b", line, re.I)
            if access_list:
                definitions.add(access_list.group(1).lower())
            named_acl = re.match(r"^ip\s+access-list\s+(?:standard|extended)\s+(\S+)\b", line, re.I)
            if named_acl:
                definitions.add(named_acl.group(1).lower())
            applied = re.match(r"^ip\s+access-group\s+(\S+)\s+(?:in|out)\b", line, re.I)
            if applied:
                references.append((applied.group(1), current))

        defined_vlans[name] = vlan_ids
        acl_definitions[name] = definitions
        acl_references[name] = references
        if kind in ("switch", "multilayer switch", "layer3switch"):
            switch_configs[name] = interfaces
            for iface, entry in interfaces.items():
                access_vlan = entry.get("access")
                if access_vlan is not None and access_vlan not in vlan_ids:
                    add_diagnostic(
                        name, "vlan_undefined_access", "medium",
                        f"{iface} assigns access VLAN {access_vlan}, but that "
                        "VLAN is not defined in this saved switch configuration.",
                        {"interface": iface, "vlan": access_vlan,
                         "definedVlans": sorted(vlan_ids)},
                    )
        for acl_name, iface in references:
            if acl_name.lower() not in definitions:
                add_diagnostic(
                    name, "acl_reference_missing", "high",
                    f"{iface or 'A device interface'} applies ACL "
                    f"'{acl_name}', but no matching access-list definition "
                    "was found in this device's saved configuration.",
                    {"interface": iface, "acl": acl_name},
                )

    switch_types = {"switch", "multilayer switch", "layer3switch", "bridge"}
    for link_index, row in enumerate(pkt_audit.links(xml), start=1):
        a, b = str(row.get("a") or ""), str(row.get("b") or "")
        a_if, b_if = str(row.get("aIf") or ""), str(row.get("bIf") or "")
        if not all((a, b, a_if, b_if)):
            continue
        if (str(device_by_name.get(a, {}).get("type") or "").lower() not in switch_types or
                str(device_by_name.get(b, {}).get("type") or "").lower() not in switch_types):
            continue
        left = switch_configs.get(a, {}).get(a_if, {})
        right = switch_configs.get(b, {}).get(b_if, {})
        left_mode, right_mode = left.get("mode"), right.get("mode")
        mismatch = ""
        if {left_mode, right_mode} == {"access", "trunk"}:
            mismatch = "one endpoint is configured as access and the other as trunk"
        elif left_mode == right_mode == "access":
            left_vlan, right_vlan = left.get("access"), right.get("access")
            if left_vlan is not None and right_vlan is not None and left_vlan != right_vlan:
                mismatch = f"access VLANs differ ({left_vlan} vs {right_vlan})"
        elif left_mode == right_mode == "trunk":
            left_allowed, right_allowed = left.get("allowed"), right.get("allowed")
            if left_allowed is not None and right_allowed is not None and not (left_allowed & right_allowed):
                mismatch = "the explicitly allowed VLAN lists have no overlap"
        if mismatch:
            add_diagnostic(
                a, "vlan_trunk_mismatch", "medium",
                f"Switch link {a} {a_if} <-> {b} {b_if}: {mismatch}. "
                "Confirm the intended VLAN design on both ends.",
                {"a": a, "aIf": a_if, "b": b, "bIf": b_if,
                 "leftMode": left_mode, "rightMode": right_mode,
                 "leftAccessVlan": left.get("access"),
                 "rightAccessVlan": right.get("access")},
            )

    cable_rows = pkt_audit.links(xml)
    for link_index, row in enumerate(cable_rows, start=1):
        a, b = str(row.get("a") or ""), str(row.get("b") or "")
        a_if, b_if = str(row.get("aIf") or ""), str(row.get("bIf") or "")
        if not all((a, b, a_if, b_if)):
            continue
        a_fact = interface_facts_by_device.get(a, {}).get(a_if, {})
        b_fact = interface_facts_by_device.get(b, {}).get(b_if, {})
        endpoints = [(a, a_if, a_fact), (b, b_if, b_fact)]
        down = []
        repairs = []
        for device, iface, fact in endpoints:
            if fact.get("shutdown"):
                down.append(f"{device} {iface} is administratively shut down")
                repairs.append({
                    "id": f"{a}:offline:link:{link_index}",
                    "device": device,
                    "severity": "medium",
                    "text": f"Enable the cabled interface {iface}",
                    "fix_cli": [f"interface {iface}", "no shutdown"],
                })
            elif fact.get("no_shutdown") and fact.get("power") is False:
                down.append(f"{device} {iface} is saved down despite 'no shutdown'")
        if not down:
            continue
        owner = device_by_name.get(a)
        if owner is None:
            continue
        text = (
            f"Cabled link {a} {a_if} <-> {b} {b_if} has a saved-down "
            f"endpoint: {'; '.join(down)}. If this link is meant to carry "
            "traffic, check that both interfaces are enabled and configured; "
            "for serial links also check the DCE clock. If it is unused, "
            "leaving it down is normal. This offline save cannot prove live "
            "link state or user intent."
        )
        finding_class = pkt_learning.finding_class({
            "severity": "medium", "text": text})
        proven = (proven_repairs.get(finding_class) or {}) \
            if finding_class else {}
        owner["findings"].append({
            "id": f"{a}:offline:link:{link_index}",
            "severity": "medium",
            "kind": "connected_interface_down",
            "device": f"{a} <-> {b}",
            "text": text,
            "fix_cli": [],
            "repairs": repairs,
            "evidence": {
                "a": a, "aIf": a_if, "b": b, "bIf": b_if,
                "downEndpoints": down,
            },
            "fixedBefore": int(proven.get("count", 0)),
            "fix_pc": False,
            "offline_advice": True,
        })
    for row in pkt_audit.cable_findings(
            cable_rows,
            [{"name": d["name"], "kind": d["type"]} for d in devices_report]):
        owner = device_by_name.get(str(row.get("device") or "").split("-")[0])
        if owner is None:
            continue
        owner["findings"].append({
            "id": f"{owner['name']}:offline:cable",
            "severity": row["severity"],
            "text": row["text"],
            "fix_cli": [],
            "fix_pc": False,
            "offline_advice": True,
        })

    red_indicators: list = []
    summary = summarize(devices_report, red_indicators) if summarize else _default_audit_summary(devices_report)
    return {
        "mode": "offline",
        "artifactHash": artifact_hash,
        "hashBinding": "saved-bytes-v1",
        "inventoryComplete": inventory_complete and (
            len(re.findall(rb"<LINK(?:\s[^>]*)?>", xml))
            == len(cable_rows) == len(re.findall(rb"</LINK\s*>", xml))),
        "generated": time.strftime("%Y-%m-%d %H:%M:%S"),
        "path": path,
        "project": project,
        "devices": devices_report,
        "linkCount": len(cable_rows),
        "links": cable_rows,
        "summary": summary,
        "red_dots": 0,
        "reachability": {},
        "scope": [f"offline read of {os.path.basename(path)}"],
        "note": "Offline audit of the saved file - Packet Tracer was not "
                "opened. Service panels (DHCP/DNS/...), pings and canvas "
                "indicators are runtime state and are not visible here. "
                "No change was made. An explicitly approved repair creates "
                "a separate .pkt copy and leaves the original untouched.",
    }
