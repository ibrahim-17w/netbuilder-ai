"""Deep offline .pkt analysis: audit, diff, grade.

Complements pt_autopilot.pkt_audit_network (which reports device/interface
state): this module reads the SERVICE panels, VLAN table and AAA state from
the decoded save, diffs two saves, and grades a save against a target plan.

Pure file work - no Packet Tracer, no GUI, importable without UIA.
"""

from __future__ import annotations

import ipaddress
import re
from typing import Dict, List, Optional, Tuple

import pkt_builder


# --------------------------------------------------------------------------
# Decoding helpers
# --------------------------------------------------------------------------

def decode(path: str) -> bytes:
    """Decode a .pkt to its raw XML bytes (raises PktFormatError)."""
    return pkt_builder.decode_pkt_file(path)


def _text(block: bytes, tag: str) -> str:
    m = re.search(rb"<" + tag.encode() + rb"[^>]*>([^<]*)<", block, re.S)
    return m.group(1).decode("utf-8", "replace").strip() if m else ""


def _enabled(block: bytes, tag: str) -> bool:
    m = re.search(rb"<" + tag.encode() + rb"[^>]*><ENABLED>([01])", block, re.S)
    if not m:
        m = re.search(rb"<" + tag.encode() + rb"><ENABLED>([01])", block, re.S)
    return bool(m and m.group(1) == b"1")


def _type_of(block: bytes) -> Tuple[str, str]:
    """(model, kind) from a device block, whatever order its attributes are in.

    Packet Tracer writes both <TYPE customModel="" model="2960-24TT"> and
    <TYPE model="2960-24TT" customModel=""> depending on the version that
    saved the file. Keying on one order made every model from the other order
    come back empty, which quietly skipped whole panels.
    """
    m = re.search(rb"<TYPE ([^>]*)>([^<]*)<", block, re.S)
    if not m:
        return "", ""
    attrs, kind = m.group(1), m.group(2).decode("utf-8", "replace")
    model = ""
    mm = re.search(rb'(?<![A-Za-z])model="([^"]*)"', attrs)
    if mm:
        model = mm.group(1).decode("utf-8", "replace")
    if not model:
        cm = re.search(rb'customModel="([^"]*)"', attrs)
        if cm:
            model = cm.group(1).decode("utf-8", "replace")
    return model, kind


def devices(xml: bytes) -> List[dict]:
    """Device inventory: name, kind, model, config lines, interface IPs."""
    out = []
    for block in re.findall(rb"<DEVICE>.*?</DEVICE>", xml, re.S):
        name = _text(block, "NAME")
        model, kind = _type_of(block)
        ips = sorted(set(re.findall(rb"IP_ADDRESS>(\d+\.\d+\.\d+\.\d+)<",
                                    block))
                     | set(re.findall(rb"<IP>(\d+\.\d+\.\d+\.\d+)</IP>",
                                      block)))
        config = ""
        cm = re.search(rb"<RUNNINGCONFIG>(.*?)</RUNNINGCONFIG>", block, re.S)
        if cm:
            config = cm.group(1).decode("utf-8", "replace")
        ref = re.search(rb"save-ref-id:(\d+)", block)
        pos = re.search(rb"<LOGICAL>\s*<X>(-?\d+)</X>\s*<Y>(-?\d+)</Y>", block)
        out.append({
            "name": name,
            "kind": kind,
            "model": model,
            "ips": [ip.decode() for ip in ips],
            "config_lines": config.count("\n") + (1 if config.strip() else 0),
            "config": config,
            "ref": ref.group(1).decode() if ref else "",
            "x": float(pos.group(1)) if pos else None,
            "y": float(pos.group(2)) if pos else None,
        })
    return out


def links(xml: bytes) -> List[dict]:
    """Cable inventory: which device/port connects to which.

    Links reference devices by their save-ref-id, so the id->name map is
    built from the DEVICE blocks first.
    """
    ref_to_name = {d["ref"]: d["name"] for d in devices(xml) if d["ref"]}
    out = []
    for block in re.findall(rb"<LINK>.*?</LINK>", xml, re.S):
        cable = re.search(rb"<CABLE>(.*?)</CABLE>", block, re.S)
        if not cable:
            continue
        body = cable.group(1)
        ports = re.findall(rb"<PORT>([^<]*)</PORT>", body)
        refs = re.findall(rb"<(?:FROM|TO)>save-ref-id:(\d+)<", body)
        if len(refs) < 2:
            continue
        a = ref_to_name.get(refs[0].decode(), "?")
        b = ref_to_name.get(refs[1].decode(), "?")
        # A LINK block names the medium at the top of the link (eCopper /
        # eSerial / eFiber) and the cable kind inside the CABLE block
        # (eStraightThrough / eCrossOver / ...).  The kind is what decides
        # whether the link can carry traffic BETWEEN THESE TWO DEVICES at all,
        # so it is part of the inventory, not decoration.
        outer = re.search(rb"<TYPE>([^<]*)</TYPE>", block)
        kinds = re.findall(rb"<TYPE>([^<]*)</TYPE>", body)
        medium = (outer.group(1) if outer else (kinds[0] if kinds else b""))
        medium = medium.decode("utf-8", "replace") if isinstance(medium, bytes) \
            else str(medium)
        kind = kinds[-1].decode("utf-8", "replace") if kinds else ""
        if not kind:
            kind = medium
            medium = "eCopper" if kind.lower().startswith("ecopper") else medium
        out.append({
            "a": a,
            "aIf": ports[0].decode("utf-8", "replace") if ports else "",
            "b": b,
            "bIf": ports[1].decode("utf-8", "replace") if len(ports) > 1
                   else "",
            "medium": medium,
            "cable": kind,
        })
    return out


# Device kinds whose port is a SWITCH port - the port a straight-through
# copper cable exists for.  Everything else presents a host/DTE-style port.
_SWITCH_LIKE = ("switch", "hub", "bridge", "cloud", "modem", "controller")


def _switch_like(kind: str) -> bool:
    k = (kind or "").strip().lower()
    return any(word in k for word in _SWITCH_LIKE)


def cable_findings(cable_rows: List[dict], devs: List[dict]) -> List[dict]:
    """Links whose CABLE KIND cannot carry traffic between those two devices.

    A copper straight-through is only correct between a switch port and a
    non-switch port.  Two routers (or two switches, or two hosts, or a host
    plugged straight into a router) need a CROSSOVER: with a straight-through,
    Packet Tracer holds BOTH ports down, draws the cable red and drops every
    packet that has to cross it - the file looks perfect and the whole transit
    network is dead in simulation.  Generators that leave the cable kind to a
    default ship exactly that, and an audit that does not look at the cable
    says "nothing to fix" about a lab that cannot pass a single ping.
    """
    kinds = {d["name"]: d.get("kind", "") for d in devs}
    out = []
    for row in cable_rows:
        a = row.get("a", "?")
        b = row.get("b", "?")
        if a == "?" or b == "?" or a == b:
            continue
        medium = str(row.get("medium") or "eCopper").lower()
        cable = str(row.get("cable") or "").lower()
        if "copper" not in medium:
            continue
        same_shape = _switch_like(kinds.get(a, "")) == _switch_like(kinds.get(b, ""))
        if same_shape and cable == "estraightthrough":
            out.append({
                "severity": "high",
                "device": f"{a}-{b}",
                "text": (
                    f"The cable between {a} and {b} is a copper "
                    "straight-through, but both ends are the same kind of "
                    f"device ({kinds.get(a, '?')}/{kinds.get(b, '?')}) - "
                    "Packet Tracer holds the link down, so nothing can cross "
                    "it. Remedy: wire it with a Copper Cross-Over cable "
                    "(Connections > Copper Cross-Over), then it comes up."
                ),
            })
        elif not same_shape and cable == "ecrossover":
            out.append({
                "severity": "medium",
                "device": f"{a}-{b}",
                "text": (
                    f"The cable between {a} and {b} is a Copper Cross-Over, "
                    "but one end is a switch port and the other is not - a "
                    "straight-through is the cable this pair needs. Packet "
                    "Tracer may hold the link down."
                ),
            })
    return out


# Device kinds that legitimately sit on the canvas with no cable: IoE sensor
# and actuator blocks are placed to be registered to an MCU, so an uncabled
# one is not a topology hole. Everything else uncabled is reported, with
# wireless-capable clients called out as info rather than a fault.
_LINKLESS_SKIP_KINDS = ("mcu", "sbc", "component", "sensor", "iot")


def dangling_findings(devs: List[dict], cable_rows: List[dict]) -> List[dict]:
    """Placed devices that no cable touches.

    A generator that has to hit an exact device count can wire a switch to
    the nearest neighbour and leave it serving nothing, or drop a PDU on the
    canvas it can never connect (no power cable) - both look complete and
    audit silent.  Network gear and power devices dangling like that are a
    topology hole; an uncabled end device is at least worth an info row.
    """
    linked = set()
    for row in cable_rows:
        linked.update((row.get("a", "?"), row.get("b", "?")))
    out = []
    for d in devs:
        name = d["name"]
        if not name or name in linked:
            continue
        k = (d.get("kind") or "").strip().lower()
        if any(word in k for word in _LINKLESS_SKIP_KINDS):
            continue
        if "power distribution" in k:
            out.append({
                "severity": "medium",
                "device": name,
                "text": (f"{name} is placed but powers nothing - no power "
                         "cable runs from it, so every outlet on it is dead. "
                         "Wire the devices it should feed with power cables, "
                         "or drop it from the plan."),
            })
        elif "switch" in k or "hub" in k or "bridge" in k or "repeater" in k \
                or "router" in k or "firewall" in k or "modem" in k \
                or "cloud" in k or "controller" in k or "server" in k:
            out.append({
                "severity": "medium",
                "device": name,
                "text": (f"{name} is placed but not cabled to anything - no "
                         "traffic can ever reach it. Wire it into the "
                         "topology or drop it from the plan."),
            })
        else:
            out.append({
                "severity": "info",
                "device": name,
                "text": (f"{name} is placed but has no cable - if it reaches "
                         "the network wirelessly that is fine, otherwise it "
                         "needs a cable to be usable."),
            })
    return out


def deadend_findings(devs: List[dict], cable_rows: List[dict]) -> List[dict]:
    """Switch-like devices whose ONLY link is to another switch-like device.

    A real access switch hangs end devices off itself; a switch wired to
    nothing but its neighbour is dead weight the plan's device count asked
    for, not a role in the topology (distribution switches have two or more
    switch links and are left alone).
    """
    by_name = {d["name"]: d for d in devs}
    per_dev: Dict[str, List[dict]] = {}
    for row in cable_rows:
        per_dev.setdefault(row.get("a", "?"), []).append(row)
        per_dev.setdefault(row.get("b", "?"), []).append(row)
    out = []
    for name, rows in per_dev.items():
        d = by_name.get(name)
        if d is None or not _switch_like(d.get("kind", "")):
            continue
        if len(rows) != 1:
            continue
        other = rows[0].get("b") if rows[0].get("a") == name \
            else rows[0].get("a")
        od = by_name.get(other or "")
        if od is not None and _switch_like(od.get("kind", "")):
            out.append({
                "severity": "info",
                "device": name,
                "text": (f"{name} connects only to {other} and nothing hangs "
                         "off it - no end device or router uses it, so the "
                         "cable adds a spanning-tree hop for no traffic. "
                         "Attach end devices or drop it."),
            })
    return out


def layout_findings(devs: List[dict]) -> List[dict]:
    """Devices parked far outside the bounding box of the rest.

    A device that drifted thousands of pixels past the topology (a PPU left
    at the canvas corner) reads as misplaced clutter even when it is wired;
    flag it so the canvas gets tidied or the device gets wired in.
    """
    pts = [(d["name"], d.get("x"), d.get("y")) for d in devs]
    pts = [(n, x, y) for n, x, y in pts if x is not None and y is not None]
    if len(pts) < 4:
        return []
    out = []
    for name, x, y in pts:
        others = [(px, py) for n, px, py in pts if n != name]
        left = min(px for px, _ in others)
        right = max(px for px, _ in others)
        top = min(py for _, py in others)
        bottom = max(py for _, py in others)
        # One span of slack: a real layout grid easily gaps half a span
        # between neighbours; a runaway device sits whole spans beyond.
        span = max(right - left, bottom - top, 600)
        dx = max(left - x, x - right, 0)
        dy = max(top - y, y - bottom, 0)
        if dx > span or dy > span:
            out.append({
                "severity": "medium",
                "device": name,
                "text": (f"{name} sits at ({int(x)}, {int(y)}), far outside "
                         f"the rest of the layout (x {int(left)}..{int(right)}, "
                         f"y {int(top)}..{int(bottom)}) - drag it into the "
                         "topology so the canvas stays readable."),
            })
    return out


def service_findings(svcs: Dict[str, List[dict]]) -> List[dict]:
    """Configured-but-disabled server panels: pools/accounts that cannot serve."""
    out = []
    for name, rows in (svcs or {}).items():
        for row in rows:
            if row.get("enabled"):
                continue
            svc = row.get("service", "")
            detail = row.get("detail", "")
            if svc == "dhcp" and detail and not detail.startswith("0 pool"):
                out.append({
                    "severity": "info",
                    "device": name,
                    "text": (f"{name} has {detail} configured but the DHCP "
                             "service is OFF - any client set to DHCP gets "
                             "nothing. Turn the service On unless the pool is "
                             "deliberately parked."),
                })
            elif svc == "dns" and detail and not detail.startswith("0 record"):
                out.append({
                    "severity": "medium",
                    "device": name,
                    "text": (f"{name} has {detail} configured but the DNS "
                             "service is OFF - every A record it holds is "
                             "unresolvable. Turn the service On."),
                })
            elif svc == "aaa" and detail and not detail.startswith("0 user"):
                out.append({
                    "severity": "medium",
                    "device": name,
                    "text": (f"{name} has AAA accounts configured but the "
                             "AAA service is OFF - logins against it can "
                             "never succeed. Turn the service On."),
                })
    return out


def vlans(xml: bytes) -> List[dict]:
    """VLAN database entries found anywhere in the save."""
    out = []
    seen = set()
    for m in re.finditer(
            rb"<VLAN[^>]*>(?:<NAME>([^<]*)</NAME>)?(?:<ID>(\d+)</ID>)?",
            xml, re.S):
        vid = m.group(2)
        if not vid:
            continue
        key = vid.decode()
        if key in seen:
            continue
        seen.add(key)
        out.append({"id": int(key), "name": (m.group(1) or b"").decode()})
    return out


# --------------------------------------------------------------------------
# Service inventory + audit
# --------------------------------------------------------------------------

_SERVICE_PROBES = (
    # (panel tag, service name, extra parse)
    ("DHCP_SERVERS", "dhcp", None),
    ("DNS_SERVER", "dns", None),
    ("HTTP_SERVER", "http", None),
    ("HTTPS_SERVER", "https", None),
    ("FTP_SERVER", "ftp", None),
    ("EMAIL_SERVER", "email", None),
    ("NTP_SERVER", "ntp", None),
    ("TFTP_SERVER", "tftp", None),
    ("SYSLOG_SERVER", "syslog", None),
    ("ACS_SERVER", "aaa", "aaa"),
    ("DHCPV6_SERVER_LIST", "dhcpv6", None),
    ("SNMP_MANAGER", "snmp", None),
    ("IOE_USER_MANAGER", "iot", None),
    ("IOX_VM_MANAGER", "vm", None),
    ("REGISTRATION_SEVER", "iot", None),
)


def server_services(xml: bytes) -> Dict[str, List[dict]]:
    """device name -> [{service, enabled, detail}] for every server panel.

    Only SERVER devices are reported.  A PC-Client block also carries service
    elements from its template, so reading them here reported a DHCP pool and
    an empty AAA panel on every PC in the lab - evidence about devices the plan
    never configured.
    """
    out: Dict[str, List[dict]] = {}
    for block in re.findall(rb"<DEVICE>.*?</DEVICE>", xml, re.S):
        name = _text(block, "NAME")
        if not name:
            continue
        model, kind = _type_of(block)
        if not _is_server(kind, model):
            continue
        rows = []
        for tag, svc, extra in _SERVICE_PROBES:
            m = re.search(rb"<" + tag.encode() + rb"[^>]*>(.*?)</" +
                          tag.encode() + rb">", block, re.S)
            if not m:
                continue
            body = m.group(1)
            enabled = b"<ENABLED>1" in body
            detail = ""
            if extra == "aaa":
                # The ACS tab stores accounts as <USERS><USER><NAME> and the
                # router client entry as <ACS_CLIENTS><CLIENT><HOST_IP>. It
                # used to count <USERNAME> (the FTP/email account tag) and
                # <CLIENT_NAME> (a tag this save format never writes), so a
                # fully configured AAA server was always reported as
                # "0 user(s), 0 client(s)".
                users = len(re.findall(rb"<USER><NAME>", body))
                clients = len(re.findall(rb"<CLIENT><HOST_IP>", body))
                detail = f"{users} user(s), {clients} client(s)"
            elif tag == "DHCP_SERVERS":
                # A DEVICE may have one DHCP_SERVER element per associated
                # port, so count actual address pools rather than server
                # containers. The old count called an empty DHCP panel a
                # configured pool and hid an unusable server.
                pools = len(re.findall(rb"<POOL(?:\s[^>]*)?>", body))
                detail = f"{pools} pool(s)"
            elif tag == "DNS_SERVER":
                # Packet Tracer saves appear with both NAME_ALIAS and the
                # RESOURCE-RECORD/NAME schema emitted by our generator.
                records = max(
                    len(re.findall(rb"<NAME_ALIAS>", body)),
                    len(re.findall(rb"<RESOURCE-RECORD(?:\s[^>]*)?>", body)),
                )
                detail = f"{records} record(s)"
            if enabled or detail:
                rows.append({"service": svc, "enabled": enabled,
                             "detail": detail})
        if rows:
            out[name] = rows
    return out


def _is_server(kind: str, model: str) -> bool:
    """True for a Server-PT (or a generic 'Server') device."""
    k = (kind or "").strip().lower()
    m = (model or "").strip().lower()
    return k == "server" or m.startswith("server")


def aaa_state(xml: bytes) -> Dict[str, dict]:
    """Per-SERVER AAA panel state: enabled, users, clients (with type).

    Scoped to server devices for the same reason [server_services] is: a
    PC-Client block carries an empty ACS panel from its template, and a row
    saying "AAA off, no users" for every PC reads as a finding about devices
    the plan never touched.
    """
    out: Dict[str, dict] = {}
    for block in re.findall(rb"<DEVICE>.*?</DEVICE>", xml, re.S):
        name = _text(block, "NAME")
        m = re.search(rb"<ACS_SERVER[^>]*>(.*?)</ACS_SERVER>", block, re.S)
        if not m or not name:
            continue
        model, kind = _type_of(block)
        if not _is_server(kind, model):
            continue
        body = m.group(1)
        # The builder writes <USER><NAME> inside <USERS>; a real PT save may
        # use <USERNAME>.  Counting a bare <NAME> anywhere in the panel also
        # picked up unrelated rows, so the two are matched inside their own
        # list element.
        users: List[bytes] = []
        um = re.search(rb"<USERS>(.*?)</USERS>", body, re.S)
        if um:
            users = re.findall(
                rb"<(?:USERNAME|NAME)>([^<]*)</(?:USERNAME|NAME)>", um.group(1))
        else:
            users = re.findall(rb"<USERNAME>([^<]*)</USERNAME>", body)
        clients = []
        for cm in re.finditer(
                rb"<CLIENT>(.*?)</CLIENT>", body, re.S):
            cb = cm.group(1)
            cname = re.search(rb"<(?:CLIENT_NAME|DESCRIPTION)>([^<]*)<", cb)
            cip = re.search(rb"<HOST_IP>([^<]*)<", cb)
            ctype = re.search(rb"<SERVER_TYPE>([^<]*)<", cb)
            clients.append({
                "name": (cname.group(1) if cname else
                         (cip or b"")).decode("utf-8", "replace"),
                "ip": (cip.group(1) if cip else b"").decode("utf-8", "replace"),
                "type": (ctype.group(1) if ctype else b"").decode(
                    "utf-8", "replace"),
            })
        out[name] = {
            "enabled": b"<ENABLED>1" in body,
            "users": [u.decode("utf-8", "replace") for u in users],
            "clients": clients,
        }
    return out


def audit(path: str, project: str = "") -> dict:
    """Full offline audit: devices, services, VLANs, AAA, findings."""
    xml = decode(path)
    devs = devices(xml)
    svcs = server_services(xml)
    aaa = aaa_state(xml)
    vlan_rows = vlans(xml)
    cable_rows = links(xml)

    findings: List[dict] = []
    counter = {"n": 0}

    def add(severity: str, device: str, text: str) -> None:
        counter["n"] += 1
        findings.append({"id": f"deep:{counter['n']}", "severity": severity,
                         "device": device, "text": text})

    by_name = {d["name"]: d for d in devs}
    # A cable that cannot carry traffic between its two devices is the single
    # most expensive thing an offline audit can miss: every packet is dropped
    # and the file still looks complete.
    for row in cable_findings(cable_rows, devs):
        add(row["severity"], row["device"], row["text"])
    # A device no cable touches (dangling switch, an unwired PDU) or one
    # parked far outside the layout reads as complete and still is wrong.
    for row in dangling_findings(devs, cable_rows):
        add(row["severity"], row["device"], row["text"])
    for row in deadend_findings(devs, cable_rows):
        add(row["severity"], row["device"], row["text"])
    for row in layout_findings(devs):
        add(row["severity"], row["device"], row["text"])
    # Server panels that are configured but switched off cannot serve.
    for row in service_findings(svcs):
        add(row["severity"], row["device"], row["text"])
    for name, state in aaa.items():
        if state["enabled"] and not state["users"]:
            add("high", name, "AAA is ON but has no user accounts - logins "
                              "against it can never succeed")
        if state["enabled"] and not state["clients"]:
            add("high", name, "AAA is ON but has no client entries - no "
                              "router/NAS is registered to use it")
        if state["enabled"] and state["users"] and state["clients"]:
            for c in state["clients"]:
                router = by_name.get(c["name"])
                if router is None:
                    add("medium", name,
                        f"AAA client '{c['name']}' does not match any device "
                        "on the canvas")
                elif not any("tacacs" in router["config"].lower() or
                             "radius" in router["config"].lower()
                             for _ in [0]):
                    pass  # router-side check below

    # routers configured for AAA whose server panel is not enabled
    for d in devs:
        cfg = d["config"].lower()
        if "aaa new-model" in cfg or "tacacs-server host" in cfg \
                or "radius-server host" in cfg:
            srv = aaa.get(d["name"], {}).get("enabled", False)
            if not srv:
                # expected: the router is the CLIENT, the server runs the
                # panel - only flag when no AAA-enabled server exists at all
                if not any(s.get("enabled") for s in aaa.values()):
                    add("high", d["name"],
                        "router asks for AAA but no server has the AAA "
                        "panel enabled")

    # gateways: every subnet present on a PC/server should have a router IP.
    # A dot1Q gateway (router-on-a-stick) lives on a SUB-INTERFACE: Packet
    # Tracer stores its address in the running-config text, never in a port
    # element, so the config lines are read here too - a plan whose gateway
    # exists only as `interface g0/1.10 / ip address 192.168.10.1` built
    # fine and routed fine, yet this audit reported every host gateway
    # missing.
    router_ips = set()
    for d in devs:
        if "router" in d["kind"].lower() or "switch" in d["kind"].lower():
            router_ips.update(d["ips"])
            for line in d["config"].splitlines():
                m = re.search(r"ip address\s+(\d+\.\d+\.\d+\.\d+)", line,
                              re.I)
                if m:
                    router_ips.add(m.group(1))
    for d in devs:
        if not (d["kind"].lower() in ("pc", "laptop", "server", "printer")
                or "pc" in d["kind"].lower()):
            continue
        for ip_s in d["ips"]:
            # A DHCP client has no subnet until a lease arrives.
            if ip_s == "0.0.0.0":
                continue
            try:
                net = ipaddress.ip_network(f"{ip_s}/24", strict=False)
            except ValueError:
                continue
            gw = net.network_address + 1
            if str(gw) not in router_ips:
                add("medium", d["name"],
                    f"no device holds {gw} (the usual gateway for {ip_s})")

    # DHCP pools vs subnet size
    for block in re.findall(rb"<DEVICE>.*?</DEVICE>", xml, re.S):
        name = _text(block, "NAME")
        for pm in re.finditer(
                rb"<START_IP>([^<]*)</START_IP>.*?<END_IP>([^<]*)</END_IP>",
                block, re.S):
            try:
                start = ipaddress.ip_address(pm.group(1).decode())
                end = ipaddress.ip_address(pm.group(2).decode())
            except ValueError:
                continue
            size = int(end) - int(start) + 1
            if size <= 0:
                add("high", name, f"DHCP pool is inverted "
                                  f"({pm.group1 if False else pm.group(1).decode()} "
                                  f"> {pm.group(2).decode()})")
            elif size < 5:
                add("info", name, f"DHCP pool only has {size} address(es)")

    return {
        "mode": "deep-offline",
        # The save's own <VERSION>, kept separate from the app/engine version.
        # Empty means the file carried no version metadata.
        "packetTracerVersion": _text(xml, "VERSION"),
        "path": path,
        "project": project,
        "devices": [
            {k: d[k] for k in ("name", "kind", "model", "ips",
                               "config_lines")} for d in devs
        ],
        "services": svcs,
        "aaa": aaa,
        "vlans": vlan_rows,
        "links": cable_rows,
        "findings": findings,
        "summary": {
            "devices": len(devs),
            "links": len(cable_rows),
            "servicesEnabled": sum(
                1 for rows in svcs.values() for r in rows if r["enabled"]),
            "findings": len(findings),
            "high": sum(1 for f in findings if f["severity"] == "high"),
        },
    }


# --------------------------------------------------------------------------
# Diff
# --------------------------------------------------------------------------

def _config_set(config: str) -> set:
    """Normalized config lines for diffing (order-insensitive)."""
    out = set()
    for line in (config or "").splitlines():
        line = line.strip()
        if line and not line.startswith("!"):
            out.add(re.sub(r"\s+", " ", line).lower())
    return out


def diff(path_a: str, path_b: str) -> dict:
    """What changed between two saves: devices, links, services, configs."""
    ax, bx = decode(path_a), decode(path_b)
    a_devs = {d["name"]: d for d in devices(ax)}
    b_devs = {d["name"]: d for d in devices(bx)}
    a_svc = server_services(ax)
    b_svc = server_services(bx)

    added = sorted(set(b_devs) - set(a_devs))
    removed = sorted(set(a_devs) - set(b_devs))

    config_changes = []
    for name in sorted(set(a_devs) & set(b_devs)):
        ca = _config_set(a_devs[name]["config"])
        cb = _config_set(b_devs[name]["config"])
        added_lines = sorted(cb - ca)
        removed_lines = sorted(ca - cb)
        if added_lines or removed_lines:
            config_changes.append({
                "device": name,
                "added": added_lines[:40],
                "removed": removed_lines[:40],
            })

    service_changes = []
    for name in sorted(set(a_svc) | set(b_svc)):
        sa = {r["service"]: r["enabled"] for r in a_svc.get(name, [])}
        sb = {r["service"]: r["enabled"] for r in b_svc.get(name, [])}
        for svc in sorted(set(sa) | set(sb)):
            if sa.get(svc) != sb.get(svc):
                service_changes.append({
                    "device": name, "service": svc,
                    "was": sa.get(svc, False), "now": sb.get(svc, False),
                })

    la = {(l["a"], l["aIf"], l["b"], l["bIf"]) for l in links(ax)}
    lb = {(l["a"], l["aIf"], l["b"], l["bIf"]) for l in links(bx)}
    return {
        "pathA": path_a,
        "pathB": path_b,
        "devicesAdded": added,
        "devicesRemoved": removed,
        "linksAdded": sorted(f"{a}:{aif} -> {b}:{bif}"
                             for a, aif, b, bif in lb - la),
        "linksRemoved": sorted(f"{a}:{aif} -> {b}:{bif}"
                               for a, aif, b, bif in la - lb),
        "configChanges": config_changes,
        "serviceChanges": service_changes,
        "unchanged": (not added and not removed and not config_changes
                      and not service_changes and la == lb),
    }


# --------------------------------------------------------------------------
# Grade against a target plan
# --------------------------------------------------------------------------

def _plan_servers(plan: dict) -> Dict[str, List[str]]:
    out: Dict[str, List[str]] = {}
    for n in plan.get("nodes") or []:
        svcs = [str(s).lower() for s in (n.get("services") or [])]
        if svcs:
            out[str(n.get("name") or "")] = svcs
    return out


def grade(path: str, plan: dict) -> dict:
    """Score a saved .pkt against the plan it was supposed to implement.

    Rubric (each requirement is a row): device presence, links, addressing
    (node IPs), every planned service enabled with the right panel, AAA
    users+clients, and the router side of AAA in its config.
    """
    xml = decode(path)
    devs = {d["name"]: d for d in devices(xml)}
    svcs = server_services(xml)
    aaa = aaa_state(xml)
    got_links = links(xml)

    reqs: List[dict] = []

    def req(name: str, ok: bool, detail: str) -> None:
        reqs.append({"name": name, "ok": bool(ok), "detail": detail})

    # devices
    planned_nodes = [n for n in (plan.get("nodes") or [])
                     if isinstance(n, dict) and n.get("name")]
    for n in planned_nodes:
        name = str(n["name"])
        req(f"device {name}", name in devs,
            "present" if name in devs else "missing from the file")

    # links (unordered pair match on device names)
    planned_pairs = set()
    for l in plan.get("links") or []:
        a, b = str(l.get("a") or ""), str(l.get("b") or "")
        if a and b:
            planned_pairs.add(frozenset((a, b)))
    got_pairs = {frozenset((l["a"], l["b"])) for l in got_links
                 if l["a"] and l["b"]}
    for pair in planned_pairs:
        a, b = sorted(pair)
        req(f"link {a}<->{b}", pair in got_pairs,
            "cabled" if pair in got_pairs else "missing cable")

    # addressing
    for a in plan.get("addressing") or []:
        if not isinstance(a, dict):
            continue
        node = str(a.get("node") or "")
        cidr = str(a.get("ipCidr") or "")
        ip = cidr.split("/")[0]
        if not node or ip in ("", "0.0.0.0"):
            continue
        d = devs.get(node)
        ok = d is not None and ip in d["ips"]
        req(f"ip {node}={ip}", ok,
            "set" if ok else ("device missing" if d is None
                              else f"device has {', '.join(d['ips'] or ['no IP'])}"))

    # services
    for srv_name, wanted in _plan_servers(plan).items():
        got = {r["service"]: r for r in svcs.get(srv_name, [])}
        for svc in wanted:
            if svc in ("pc", "laptop"):
                continue
            row = got.get(svc)
            ok = row is not None and row["enabled"]
            req(f"service {svc} on {srv_name}", ok,
                "enabled" if ok else ("present but off" if row
                                      else "panel not configured"))

    # AAA both ends
    sec = plan.get("security") or {}
    if isinstance(sec, dict) and sec.get("requested"):
        proto = str(sec.get("aaaProtocol") or "tacacs+").lower()
        want_type = "RADIUS" if "radius" in proto else "TACACS"
        srv_name = str(sec.get("aaaServer") or "")
        any_aaa_on = any(s.get("enabled") for s in aaa.values())
        req("AAA server panel", any_aaa_on,
            "enabled" if any_aaa_on else "no server has AAA on")
        if srv_name and srv_name in aaa:
            st = aaa[srv_name]
            req("AAA users", bool(st["users"]),
                f"{len(st['users'])} user(s)")
            clients_ok = any(c["type"].upper().startswith(want_type)
                             for c in st["clients"])
            req(f"AAA client ({want_type})", clients_ok,
                f"{len(st['clients'])} client(s)")
        # router side
        router_ok = False
        for d in devs.values():
            cfg = d["config"].lower()
            if ("aaa new-model" in cfg and
                    (("tacacs-server" in cfg) if want_type == "TACACS"
                     else ("radius-server" in cfg))):
                router_ok = True
                break
        req("AAA router config", router_ok,
            "new-model + server host found" if router_ok
            else f"no router runs aaa new-model + {want_type.lower()}-server")

    passed = sum(1 for r in reqs if r["ok"])
    total = len(reqs)
    return {
        "path": path,
        "score": passed,
        "max": total,
        "percent": round(100.0 * passed / total, 1) if total else 0.0,
        "requirements": reqs,
    }
