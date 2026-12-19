"""Build reproducible Packet Tracer labs. Live results require separate observation."""
import hashlib
import json
import sys
from pathlib import Path
from tempfile import mkdtemp

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "sidecar"))
import pkt_builder
import pkt_audit


def lab(floors=1, hosts=2, vlan=False, services=False, wan=False):
    nodes, links, configs, pcs = [], [], {}, {}
    mask = "255.255.255.0"

    def node(name, kind, model=None):
        nodes.append(dict(name=name, type=kind, model=model or ""))

    def wire(a, port, b, other, cable="straight"):
        links.append(dict(a=a, aIf=port, b=b, bIf=other, cable=cable))

    def cli(name, body):
        configs[name] = f"enable\nconfigure terminal\nhostname {name}\n{body}\nend\nwrite memory\n"

    def address(ip, subnet=1):
        return dict(ip=f"192.168.{subnet}.{ip}", mask=mask, gw=f"192.168.{subnet}.1")

    node("R1", "router", "2811")
    wire("R1", "f0/0", "SW1", "f0/1")
    router = "interface f0/0\n no shutdown\n"
    if vlan:
        for n in (10, 20):
            router += f"exit\ninterface f0/0.{n}\n encapsulation dot1Q {n}\n ip address 192.168.{n}.1 {mask}\n"
    else:
        router += f" ip address 192.168.1.1 {mask}\n"
    for floor in range(1, floors+1):
        sw = f"SW{floor}"
        node(sw, "switch", "2960")
        if floor > 1:
            wire(f"SW{floor-1}", "g0/2", sw, "g0/1", "cross")
        switch = "vlan 10\nexit\nvlan 20\nexit\ninterface f0/1\n switchport mode trunk\nexit\n" if vlan else ""
        for i in range(1, hosts+1):
            number = (floor-1)*hosts+i
            pc = f"PC{number}"
            node(pc, "pc")
            wire(sw, f"f0/{i+1}", pc, "f0")
            pcs[pc] = address(number+10, i*10 if vlan else 1)
            if vlan:
                switch += f"interface f0/{i+1}\n switchport mode access\n switchport access vlan {i*10}\nexit\n"
        cli(sw, switch)
    steps = [dict(action="create_nodes", nodes=nodes), dict(action="create_links", links=links),
             dict(action="paste_cli", configs=configs), dict(action="config_pcs", pcs=pcs)]
    if services:
        node("SRV1", "server")
        wire("SW1", "f0/23", "SRV1", "f0")
        pcs["SRV1"] = address(100)
        pcs["PC2"] = {"dhcp": True}
        pool = dict(poolName="LAN", gateway="192.168.1.1", dnsServer="192.168.1.100",
                    startIp="192.168.1.150", mask=mask, maxUsers="30")
        svc = dict(dhcp=dict(pools=[pool]), dns=dict(records=[dict(name="web.lab", address="192.168.1.100")]),
                   http=dict(on=True), aaa=dict(users=[dict(username="student",password="DemoOnly42")],
                   clients=[dict(hostIp="192.168.1.1", key="DemoOnly42", serverType="TACACS", description="R1")]))
        steps.append(dict(action="config_servers",servers={"SRV1":{"services":svc}}))
        router += "exit\nusername student secret DemoOnly42\naaa new-model\naaa authentication login default local\n"
    if wan:
        node("R2", "router", "2811")
        node("PC3", "pc")
        wire("R2","f0/0","PC3","f0","cross")
        pcs["PC3"]=address(11,2)
        remote=f"interface f0/0\n ip address 192.168.2.1 {mask}\n no shutdown\n"
        for i in range(2):
            port=f"s0/2/{i}"
            wire("R1",port,"R2",port,"serial")
            for side in (1,2):
                block=f"exit\ninterface {port}\n ip address 10.0.{i}.{side} 255.255.255.252\n no shutdown\n"
                if side==1:
                    router+=block+" clock rate 64000\n"
                else:
                    remote+=block
        ospf="exit\nrouter ospf 1\n network 0.0.0.0 255.255.255.255 area 0"
        cli("R2",remote+ospf)
        router+=ospf
    cli("R1",router)
    return dict(steps=steps)


if __name__ == "__main__":
    base = ROOT / "build" / "acceptance"
    base.mkdir(parents=True, exist_ok=True)
    out = Path(mkdtemp(prefix="labs-",dir=base))
    print(out)
    reports={}
    for name,options,check in [
        ("office",{}, "PC1 ping 192.168.1.12"),
        ("floors",dict(floors=3,hosts=8),"PC1 ping 192.168.1.34"),
        ("vlans",dict(vlan=True),"PC1 ping 192.168.20.12"),
        ("services",dict(services=True),"PC2 lease, web.lab resolution, local R1 AAA login student / DemoOnly42"),
        ("wan",dict(wan=True),"Two OSPF adjacencies, PC1 ping 192.168.2.11 before and after shutting S0/2/0"),
        ("large",dict(floors=5,hosts=20),"PC1 ping 192.168.1.110")]:
        path=out/(name+".pkt")
        report=pkt_builder.generate_pkt_file(lab(**options),str(path),project=name)
        audit = pkt_audit.audit(str(path))
        report["findings"] = audit["findings"]
        if len(audit["devices"]) != report["plannedDevices"] or len(audit["links"]) != report["plannedLinks"]:
            raise SystemExit(f"{name}: saved inventory does not match")
        if audit["findings"]:
            print(name, audit["findings"])
        reports[name]=dict(report,sha256=hashlib.sha256(path.read_bytes()).hexdigest(),check=check,runtime="pending")
        print(name,report["status"],report["deviceCount"],report["linkCount"],report["warnings"][:2])
        (out/"reports.json").write_text(json.dumps(reports,indent=2),encoding="utf8")
    if not all(r["complete"] and not r["findings"] for r in reports.values()):
        raise SystemExit("Incomplete exports or unresolved findings")
