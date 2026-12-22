#!/usr/bin/env python3
"""Reproduce the grouped legacy keyless-corpus denominator; reads source only."""
import re
from collections import defaultdict
from pathlib import Path

BASE = Path(__file__).resolve().parents[1] / "lib" / "services"
FAMILIES = {
    "topic": ("networking_catalog*.dart", "NetworkTech"),
    "playbook": ("diagnostic_playbooks*.dart", "DiagnosticPlaybook"),
    "fact": ("networking_facts*.dart", "NetworkingFact"),
}

def ids(pattern, constructor):
    regex = re.compile(r"^  " + constructor + r"""\(\s*id:\s*(['"])(.*?)\1""", re.M)
    return {f.name: [m[1] for m in regex.findall(f.read_text(encoding="utf-8-sig"))]
            for f in sorted(BASE.glob(pattern))}

def main():
    all_families = defaultdict(list)
    ranked = 0
    for kind, (pattern, constructor) in FAMILIES.items():
        files = {k: v for k, v in ids(pattern, constructor).items() if v}
        rows = [id_ for values in files.values() for id_ in values]
        assert len(rows) == len(set(rows)), f"Repeated ID within {kind}"
        print(f"{kind}: {len(rows)}", {f: len(v) for f, v in files.items()})
        for id_ in rows:
            all_families[id_].append(kind)
        ranked += len(rows)
    print("legacy ranked answer records:", ranked)
    print("unique literal IDs across families (not semantic deduplication):", len(all_families))
    print("shared literal IDs:", {k: v for k, v in all_families.items() if len(v) > 1})
    study = {k: len(v) for k, v in ids("network_study*.dart", "NetworkStudyEntry").items() if v}
    print("separate study modules:", study, "total:", sum(study.values()))
    print("3× ranked record threshold:", ranked * 3, "additional records needed:", ranked * 2)

if __name__ == "__main__":
    main()
