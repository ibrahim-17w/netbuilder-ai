"""Tests for pkt_audit: audit, diff, grade (pure, no Packet Tracer)."""

import os
import sys

sys.path.insert(0, os.path.dirname(__file__))

import pytest  # noqa: E402

import pkt_audit  # noqa: E402
import pkt_builder  # noqa: E402


def _proof_plan():
    return {
        "projectName": "audit-test",
        "steps": [
            {"action": "create_nodes", "nodes": [
                {"name": "R1", "type": "router"},
                {"name": "SW1", "type": "switch"},
                {"name": "PC1", "type": "pc"},
                {"name": "PC2", "type": "pc"},
                {"name": "SRV1", "type": "server", "services": ["dhcp"]},
                {"name": "SRV2", "type": "server", "services": ["aaa"]},
            ]},
            {"action": "create_links", "links": [
                {"a": "R1", "aIf": "g0/0", "b": "SW1", "bIf": "f0/1"},
                {"a": "SW1", "aIf": "f0/2", "b": "PC1", "bIf": "f0"},
                {"a": "SW1", "aIf": "f0/3", "b": "PC2", "bIf": "f0"},
                {"a": "SW1", "aIf": "f0/4", "b": "SRV1", "bIf": "f0"},
                {"a": "SW1", "aIf": "f0/5", "b": "SRV2", "bIf": "f0"},
            ]},
            {"action": "config_pcs", "pcs": {
                "PC1": {"ip": "192.168.1.10", "mask": "255.255.255.0",
                        "gw": "192.168.1.1"},
                "PC2": {"ip": "192.168.1.11", "mask": "255.255.255.0",
                        "gw": "192.168.1.1"},
            }},
            {"action": "config_servers", "servers": {
                "SRV1": {"services": {"dhcp": {"pools": [
                    {"poolName": "pool1", "gateway": "192.168.1.1",
                     "startIp": "192.168.1.50", "mask": "255.255.255.0",
                     "maxUsers": "100", "dnsServer": "192.168.1.20"}]}},
                    "ip": "192.168.1.20", "mask": "255.255.255.0",
                    "gw": "192.168.1.1"},
                "SRV2": {"services": {"aaa": {"enabled": True,
                          "users": [{"username": "admin",
                                     "password": "cisco"}],
                          "clients": [{"name": "R1", "ip": "192.168.1.1",
                                       "key": "cisco",
                                       "type": "RADIUS"}]}},
                    "ip": "192.168.1.21", "mask": "255.255.255.0",
                    "gw": "192.168.1.1"},
            }},
            {"action": "paste_cli", "configs": {
                "R1": "hostname R1\ninterface g0/0\n"
                      "ip address 192.168.1.1 255.255.255.0\nno shutdown\n"
                      "aaa new-model\n"
                      "radius-server host 192.168.1.21 auth-port 1645 "
                      "key cisco\n"
                      "aaa authentication login default group radius local\n"}},
        ],
    }


def _intent_plan():
    return {
        "nodes": [
            {"name": "R1", "type": "router"},
            {"name": "SW1", "type": "switch"},
            {"name": "PC1", "type": "pc"},
            {"name": "PC2", "type": "pc"},
            {"name": "SRV1", "type": "server", "services": ["dhcp"]},
            {"name": "SRV2", "type": "server", "services": ["aaa"]},
        ],
        "links": _proof_plan()["steps"][1]["links"],
        "addressing": [
            {"node": "R1", "iface": "g0/0", "ipCidr": "192.168.1.1/24"},
            {"node": "PC1", "iface": "f0", "ipCidr": "192.168.1.10/24"},
            {"node": "PC2", "iface": "f0", "ipCidr": "192.168.1.11/24"},
            {"node": "SRV1", "iface": "f0", "ipCidr": "192.168.1.20/24"},
            {"node": "SRV2", "iface": "f0", "ipCidr": "192.168.1.21/24"},
        ],
        "security": {"requested": True, "aaaProtocol": "radius",
                     "aaaServer": "SRV2"},
    }


@pytest.fixture(scope="module")
def proof_pkt(tmp_path_factory):
    tmp = tmp_path_factory.mktemp("audit")
    path = str(tmp / "proof.pkt")
    pkt_builder.generate_pkt_file(_proof_plan(), path, project="audit-test",
                                  replace=True)
    return path


def test_devices_found(proof_pkt):
    xml = pkt_audit.decode(proof_pkt)
    devs = pkt_audit.devices(xml)
    names = {d["name"] for d in devs}
    assert {"R1", "SW1", "PC1", "PC2", "SRV1", "SRV2"} <= names
    pc1 = next(d for d in devs if d["name"] == "PC1")
    assert "192.168.1.10" in pc1["ips"]


def test_links_reference_names(proof_pkt):
    xml = pkt_audit.decode(proof_pkt)
    lks = pkt_audit.links(xml)
    assert len(lks) == 5
    pair = {frozenset((l["a"], l["b"])) for l in lks}
    assert frozenset(("R1", "SW1")) in pair


def test_aaa_state_roundtrip(proof_pkt):
    xml = pkt_audit.decode(proof_pkt)
    aaa = pkt_audit.aaa_state(xml)
    srv2 = aaa["SRV2"]
    assert srv2["enabled"] is True
    assert "admin" in srv2["users"]
    assert srv2["clients"] and srv2["clients"][0]["ip"] == "192.168.1.1"
    assert srv2["clients"][0]["type"] == "RADIUS"


def test_server_service_inventory_counts_pool_and_resource_record_tags():
    xml = (
        b'<PACKETTRACER5><DEVICE><TYPE customModel="" model="Server-PT">'
        b'Server</TYPE><NAME translate="true">SRV1</NAME>'
        b'<DHCP_SERVERS><ASSOCIATED_PORTS><ASSOCIATED_PORT><DHCP_SERVER>'
        b'<ENABLED>1</ENABLED><POOLS><POOL><NAME>LAN</NAME></POOL></POOLS>'
        b'</DHCP_SERVER></ASSOCIATED_PORT></ASSOCIATED_PORTS></DHCP_SERVERS>'
        b'<DNS_SERVER><ENABLED>1</ENABLED><NAMESERVER-DATABASE>'
        b'<RESOURCE-RECORD><NAME>app.example</NAME></RESOURCE-RECORD>'
        b'</NAMESERVER-DATABASE></DNS_SERVER></DEVICE></PACKETTRACER5>'
    )

    rows = pkt_audit.server_services(xml)["SRV1"]

    assert {row["service"]: row["detail"] for row in rows} == {
        "dhcp": "1 pool(s)",
        "dns": "1 record(s)",
    }


def test_audit_reports_findings(proof_pkt):
    rep = pkt_audit.audit(proof_pkt, "audit-test")
    assert rep["summary"]["devices"] == 6
    assert rep["summary"]["links"] == 5
    # AAA on SRV2 is complete: no empty-panel high finding for it
    aaa_findings = [f for f in rep["findings"]
                    if "AAA" in f["text"] and f["device"] == "SRV2"]
    assert aaa_findings == []


def test_grade_full_score(proof_pkt):
    g = pkt_audit.grade(proof_pkt, _intent_plan())
    assert g["score"] == g["max"], [r for r in g["requirements"]
                                    if not r["ok"]]
    assert g["percent"] == 100.0


def test_grade_flags_missing_device(proof_pkt):
    plan = _intent_plan()
    plan["nodes"].append({"name": "GONE", "type": "router"})
    plan["links"].append({"a": "GONE", "aIf": "g0/1", "b": "SW1",
                          "bIf": "f0/9"})
    g = pkt_audit.grade(proof_pkt, plan)
    assert g["score"] < g["max"]
    failed = [r["name"] for r in g["requirements"] if not r["ok"]]
    assert any("GONE" in n for n in failed)


def test_grade_flags_disabled_service(proof_pkt):
    # grade against a plan that ALSO wants dns on SRV1 (it is not configured)
    plan = _intent_plan()
    plan["nodes"][4]["services"] = ["dhcp", "dns"]
    g = pkt_audit.grade(proof_pkt, plan)
    failed = [r["name"] for r in g["requirements"] if not r["ok"]]
    assert any("dns on SRV1" in n for n in failed)


def test_diff_reports_changes(proof_pkt, tmp_path):
    # a second save: same topology, one device removed by rebuilding smaller
    plan = _proof_plan()
    plan["steps"][0]["nodes"] = [n for n in plan["steps"][0]["nodes"]
                                 if n["name"] != "PC2"]
    plan["steps"][1]["links"] = [l for l in plan["steps"][1]["links"]
                                 if "PC2" not in (l["a"], l["b"])]
    plan["steps"][2]["pcs"].pop("PC2", None)
    path_b = str(tmp_path / "smaller.pkt")
    pkt_builder.generate_pkt_file(plan, path_b, project="audit-test",
                                  replace=True)
    d = pkt_audit.diff(proof_pkt, path_b)
    assert d["devicesRemoved"] == ["PC2"]
    assert any("PC2" in l for l in d["linksRemoved"])
    assert d["unchanged"] is False


def test_diff_unchanged_detects_identical(proof_pkt, tmp_path):
    path_b = str(tmp_path / "same.pkt")
    pkt_builder.generate_pkt_file(_proof_plan(), path_b, project="audit-test",
                                  replace=True)
    d = pkt_audit.diff(proof_pkt, path_b)
    assert d["unchanged"] is True


def _two_router_plan(cable=""):
    link = {"a": "R1", "aIf": "g0/0", "b": "R2", "bIf": "g0/0"}
    if cable:
        link["cable"] = cable
    return {
        "projectName": "cable-test",
        "steps": [
            {"action": "create_nodes", "nodes": [
                {"name": "R1", "type": "router", "model": "2911"},
                {"name": "R2", "type": "router", "model": "2911"}]},
            {"action": "create_links", "links": [link]},
        ],
    }


def test_links_report_the_cable_kind(proof_pkt):
    """The cable kind is what decides whether a link can carry traffic."""
    xml = pkt_audit.decode(proof_pkt)
    lks = pkt_audit.links(xml)
    assert lks
    assert {l["medium"] for l in lks} == {"eCopper"}
    assert {l["cable"] for l in lks} == {"eStraightThrough"}


def test_straight_through_between_two_routers_is_reported(tmp_path):
    """The failure that makes a whole lab dead in Packet Tracer.

    A generated plan that leaves the cable kind unset gets the default
    straight-through; between two routers Packet Tracer then holds BOTH ports
    down, draws the cable red and drops every packet that has to cross it -
    while the file itself looks complete. The audit used to say "nothing to
    fix" about exactly that file.
    """
    path = str(tmp_path / "straight.pkt")
    pkt_builder.generate_pkt_file(_two_router_plan(), path,
                                  project="cable-test", replace=True)
    rep = pkt_audit.audit(path, "cable-test")
    high = [f for f in rep["findings"] if f["severity"] == "high"]
    assert [f["device"] for f in high] == ["R1-R2"], rep["findings"]
    assert "Cross-Over" in high[0]["text"]


def test_crossover_between_two_routers_is_clean(tmp_path):
    path = str(tmp_path / "cross.pkt")
    pkt_builder.generate_pkt_file(_two_router_plan("copper-cross"), path,
                                  project="cable-test", replace=True)
    rep = pkt_audit.audit(path, "cable-test")
    assert rep["findings"] == [], rep["findings"]
    assert {l["cable"] for l in rep["links"]} == {"eCrossOver"}


def test_a_switch_uplink_keeps_its_straight_through(tmp_path):
    """A straight-through between a switch port and a router is CORRECT."""
    plan = _two_router_plan()
    plan["steps"][0]["nodes"].append({"name": "SW1", "type": "switch"})
    plan["steps"][1]["links"] = [
        {"a": "R1", "aIf": "g0/0", "b": "SW1", "bIf": "f0/1"},
        {"a": "R2", "aIf": "g0/0", "b": "SW1", "bIf": "f0/2"},
    ]
    path = str(tmp_path / "lan.pkt")
    pkt_builder.generate_pkt_file(plan, path, project="cable-test",
                                  replace=True)
    rep = pkt_audit.audit(path, "cable-test")
    assert rep["findings"] == [], rep["findings"]


def test_the_offline_audit_card_reports_links_and_the_dead_cable(tmp_path):
    """The report behind "Analyze this capture offline".

    It used to read "Devices: 35, links: ?, findings: 0" on a file whose two
    transit links could not come up in Packet Tracer: no link count anywhere,
    and no cable check at all.
    """
    import pt_autopilot as pt

    path = str(tmp_path / "straight.pkt")
    pkt_builder.generate_pkt_file(_two_router_plan(), path,
                                  project="cable-test", replace=True)
    rep = pt.pkt_audit_network(path, "cable-test")
    assert rep["linkCount"] == 1
    assert rep["links"][0]["a"] == "R1"
    findings = [f for d in rep["devices"] for f in d["findings"]]
    assert len(findings) == 1
    assert "R1 and R2" in findings[0]["text"]
    assert "Cross-Over" in findings[0]["text"]
    assert findings[0]["severity"] == "high"
    # Advice only: nothing is typed anywhere from an offline read.
    assert findings[0]["offline_advice"] is True
    assert findings[0]["fix_cli"] == []


def test_the_offline_audit_is_quiet_on_a_correctly_wired_lab(tmp_path):
    import pt_autopilot as pt

    path = str(tmp_path / "cross.pkt")
    pkt_builder.generate_pkt_file(_two_router_plan("copper-cross"), path,
                                  project="cable-test", replace=True)
    rep = pt.pkt_audit_network(path, "cable-test")
    assert [f for d in rep["devices"] for f in d["findings"]] == []


def test_aaa_broken_server_produces_findings(tmp_path):
    plan = _proof_plan()
    # SRV2 AAA enabled but NO users and NO clients -> PT turns the tab Off,
    # so the audit must say something useful either way
    plan["steps"][3]["servers"]["SRV2"]["services"]["aaa"] = {"enabled": True}
    path = str(tmp_path / "broken.pkt")
    pkt_builder.generate_pkt_file(plan, path, project="audit-test",
                                  replace=True)
    rep = pkt_audit.audit(path, "audit-test")
    g = pkt_audit.grade(path, _intent_plan())
    # grading must NOT give a full score when AAA has no users/clients
    assert g["score"] < g["max"]


# --------------------------------------------------------------------------
# Dangling devices, dead-end switches, layout outliers, parked services
# --------------------------------------------------------------------------

def _dangling_plan():
    return {
        "projectName": "dangling-test",
        "steps": [
            {"action": "create_nodes", "nodes": [
                {"name": "R1", "type": "router", "model": "2911"},
                {"name": "SW1", "type": "switch"},
                {"name": "PC1", "type": "pc"},
                {"name": "PC2", "type": "pc"},
                {"name": "PDU1", "type": "power-distribution"},
                {"name": "LT1", "type": "laptop"},
            ]},
            {"action": "create_links", "links": [
                {"a": "R1", "aIf": "g0/0", "b": "SW1", "bIf": "f0/1"},
                {"a": "SW1", "aIf": "f0/2", "b": "PC1", "bIf": "f0"},
            ]},
        ],
    }


def test_dangling_devices_are_reported(tmp_path):
    path = str(tmp_path / "dangling.pkt")
    pkt_builder.generate_pkt_file(_dangling_plan(), path,
                                  project="dangling-test", replace=True)
    rep = pkt_audit.audit(path, "dangling-test")
    by_dev = {}
    for f in rep["findings"]:
        by_dev.setdefault(f["device"], []).append(f)
    # The PDU powers nothing: medium, with the power-cable remedy.
    pdu = by_dev.get("PDU1", [])
    assert any(f["severity"] == "medium" and "powers nothing" in f["text"]
               for f in pdu)
    # LT1 was placed and never wired: an info row, not silence.
    assert any("no cable" in f["text"] for f in by_dev.get("LT1", []))
    # R1, SW1 and PC1 are cabled: they must NOT be flagged.
    for wired in ("R1", "SW1", "PC1"):
        assert not any("not cabled" in f["text"] for f in by_dev.get(wired, []))


def test_deadend_switch_is_reported(tmp_path):
    plan = {
        "projectName": "deadend-test",
        "steps": [
            {"action": "create_nodes", "nodes": [
                {"name": "SW1", "type": "switch"},
                {"name": "SW2", "type": "switch"},
                {"name": "PC1", "type": "pc"},
            ]},
            {"action": "create_links", "links": [
                {"a": "SW1", "aIf": "f0/23", "b": "SW2", "bIf": "f0/23"},
                {"a": "SW1", "aIf": "f0/2", "b": "PC1", "bIf": "f0"},
            ]},
        ],
    }
    path = str(tmp_path / "deadend.pkt")
    pkt_builder.generate_pkt_file(plan, path, project="deadend-test",
                                  replace=True)
    rep = pkt_audit.audit(path, "deadend-test")
    sw2 = [f for f in rep["findings"] if f["device"] == "SW2"
           and "nothing hangs off it" in f["text"]]
    assert sw2 and sw2[0]["severity"] == "info"
    # SW1 has an end device behind it: not a dead end.
    assert not [f for f in rep["findings"] if f["device"] == "SW1"
                and "nothing hangs off it" in f["text"]]


def test_layout_outlier_is_reported():
    devs = [
        {"name": "R1", "kind": "Router", "x": 100.0, "y": 100.0},
        {"name": "SW1", "kind": "Switch", "x": 300.0, "y": 100.0},
        {"name": "PC1", "kind": "Pc", "x": 500.0, "y": 100.0},
        {"name": "PC2", "kind": "Pc", "x": 700.0, "y": 100.0},
        {"name": "PDU0", "kind": "Power Distribution Device",
         "x": 3000.0, "y": 4000.0},
    ]
    out = pkt_audit.layout_findings(devs)
    assert [f["device"] for f in out] == ["PDU0"]
    assert out[0]["severity"] == "medium"
    assert "far outside" in out[0]["text"]
    # A tidy canvas stays quiet.
    tidy = [{"name": n, "kind": "Pc", "x": float(x), "y": 100.0}
            for n, x in (("A", 100), ("B", 300), ("C", 500), ("D", 700))]
    assert pkt_audit.layout_findings(tidy) == []


def test_disabled_service_panels_are_reported():
    svcs = {
        "SRV1": [{"service": "dhcp", "enabled": False, "detail": "1 pool(s)"}],
        "SRV2": [{"service": "dns", "enabled": False, "detail": "2 record(s)"}],
        "SRV3": [{"service": "aaa", "enabled": False,
                  "detail": "3 user(s), 1 client(s)"}],
        "SRV4": [{"service": "dhcp", "enabled": False, "detail": "0 pool(s)"}],
        "SRV5": [{"service": "http", "enabled": True, "detail": ""}],
    }
    out = pkt_audit.service_findings(svcs)
    by_dev = {f["device"]: f for f in out}
    assert by_dev["SRV1"]["severity"] == "info"
    assert "OFF" in by_dev["SRV1"]["text"] and "DHCP" in by_dev["SRV1"]["text"]
    assert by_dev["SRV2"]["severity"] == "medium"
    assert by_dev["SRV3"]["severity"] == "medium"
    # No pool / no records / no users -> the panel is empty, not parked.
    assert "SRV4" not in by_dev
    # Enabled panels are never findings.
    assert "SRV5" not in by_dev


def test_unleased_client_never_suggests_a_zero_network_gateway(tmp_path):
    plan = _proof_plan()
    plan["steps"][2]["pcs"]["PC2"] = {"dhcp": True}
    path = str(tmp_path / "pending-lease.pkt")
    pkt_builder.generate_pkt_file(plan, path)
    audit = pkt_audit.audit(path)
    pc = next(d for d in audit["devices"] if d["name"] == "PC2")
    assert "0.0.0.0" in pc["ips"]
    assert not any("holds 0.0.0.1" in row["text"] for row in audit["findings"])
