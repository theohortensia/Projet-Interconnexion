#!/usr/bin/env python3
"""Génère le schéma de topologie du lab Kathará à partir de lab.conf.

Lit lab.conf (machines, interfaces, domaines de collision) et les fichiers
<machine>.startup (adresses IP, DHCP), puis produit avec Graphviz :
    ../docs/topologie.dot, ../docs/topologie.svg, ../docs/topologie.png

Usage :  python3 topologie.py            (depuis n'importe quel dossier)
Prérequis : Graphviz (commande `dot`), ex. `sudo apt install graphviz`.
"""
import ipaddress
import re
import shutil
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

LAB = Path(__file__).resolve().parent
OUT = LAB.parent / "docs"

# Zones : préfixe du nom de machine -> (titre du cadre, couleur de fond)
ZONES = {
    "as10": ("AS 10 — FAI du groupe R4 · 120.0.160.0/20 · OSPF zone 0", "#eef4fb"),
    "ent10": ("Entreprise 10 — site principal", "#fdf3e7"),
    "as13": ("AS 13 simulé (en attendant le groupe R5)", "#f1f1f1"),
}

# Machine placée en haut du schéma (côté « Internet »)
RACINE = "as13_pc"

# Rôles : (couleur de remplissage, forme)
ROLES = {
    "routeur": ("#2f6db5", "box3d"),
    "box": ("#7b4fb0", "box3d"),
    "serveur": ("#2e8b57", "component"),
    "pc": ("#6b7280", "box"),
}


def parse_lab_conf(path):
    machines = defaultdict(dict)  # nom -> {"ifaces": {n: cd}, "image": ...}
    pat = re.compile(r'^\s*([\w-]+)\[(\w+)\]\s*=\s*"?([^"\s]+)"?')
    for line in path.read_text().splitlines():
        if line.lstrip().startswith("#"):
            continue
        m = pat.match(line)
        if not m:
            continue
        name, key, val = m.groups()
        machines[name].setdefault("ifaces", {})
        if key.isdigit():
            machines[name]["ifaces"][int(key)] = val
        else:
            machines[name][key] = val
    return machines


def parse_startup(path):
    """Renvoie {iface: [ip/len, ...]} et l'ensemble des interfaces en DHCP."""
    addrs, dhcp = defaultdict(list), set()
    if not path.exists():
        return addrs, dhcp
    for line in path.read_text().splitlines():
        line = line.split("#")[0]
        m = re.search(r"ip\s+(?:address|addr|a)\s+add\s+(\S+)\s+dev\s+(\S+)", line)
        if m:
            addrs[m.group(2)].append(m.group(1))
        m = re.search(r"dhclient\b.*?\b(eth\d+)", line)
        if m:
            dhcp.add(m.group(1))
    return addrs, dhcp


def role_of(name, info):
    if "box" in name:
        return "box"
    if "frr" in info.get("image", "") or re.search(r"(^|_)r(_|$)", name):
        return "routeur"
    if re.search(r"dns|dhcp|web|ldap|voip|srv", name):
        return "serveur"
    return "pc"


def zone_of(name):
    return name.split("_")[0] if name.split("_")[0] in ZONES else None


def q(s):
    return '"' + s.replace('"', '\\"') + '"'


def main():
    machines = parse_lab_conf(LAB / "lab.conf")
    domains = defaultdict(list)  # cd -> [(machine, iface)]
    subnets = defaultdict(set)   # cd -> {réseau}
    labels = {}                  # (machine, iface) -> étiquette du lien
    lo = {}

    for name, info in machines.items():
        addrs, dhcp = parse_startup(LAB / f"{name}.startup")
        lo[name] = [a.split("/")[0] for a in addrs.get("lo", [])]
        for n, cd in sorted(info["ifaces"].items()):
            iface = f"eth{n}"
            domains[cd].append((name, iface))
            ips = addrs.get(iface, [])
            for a in ips:
                net = ipaddress.ip_interface(a).network
                if net.prefixlen < 32:
                    subnets[cd].add(str(net))
            txt = ", ".join(a.split("/")[0] for a in ips)
            if iface in dhcp:
                txt = (txt + " " if txt else "") + "(DHCP)"
            labels[(name, iface)] = f"{iface}\n{txt}" if txt else iface

    # Mise en page hiérarchique : parcours en largeur depuis RACINE (l'Internet
    # simulé en haut), chaque lien est orienté du plus proche au plus loin.
    voisins = defaultdict(set)
    for cd, ends in domains.items():
        for m, _ in ends:
            voisins[m].add("cd_" + cd)
            voisins["cd_" + cd].add(m)
    racine = RACINE if RACINE in machines else next(iter(machines))
    prof, file_ = {racine: 0}, [racine]
    while file_:
        n = file_.pop(0)
        for v in sorted(voisins[n]):
            if v not in prof:
                prof[v] = prof[n] + 1
                file_.append(v)

    g = [
        "digraph topologie {",
        '  graph [rankdir=TB, newrank=true, fontname="DejaVu Sans", fontsize=20, labelloc=t, '
        'label="Lab Kathará AS 10 (groupe R4) — topologie générée depuis lab.conf\\n ", '
        "nodesep=0.5, ranksep=0.7, pad=0.3, bgcolor=white];",
        '  node [fontname="DejaVu Sans", fontsize=12];',
        '  edge [fontname="DejaVu Sans", fontsize=10, color="#555555", penwidth=1.6, dir=none];',
    ]

    def machine_node(name):
        info = machines[name]
        color, shape = ROLES[role_of(name, info)]
        extra = f"\\nlo {', '.join(lo[name])}" if lo.get(name) else ""
        return (f"    {q(name)} [label={q(name + extra)}, shape={shape}, style=filled, "
                f'fillcolor="{color}", fontcolor=white, color="{color}"];')

    def domain_node(cd):
        sub = "\\n".join(sorted(subnets[cd])) or "—"
        return (f"    {q('cd_' + cd)} [label={q(cd + chr(92) + 'n' + sub)}, shape=ellipse, "
                'style="filled,dashed", fillcolor="#fff8c4", color="#b59f00", fontsize=10];')

    # Domaine placé dans une zone si toutes ses machines y sont, sinon entre les zones
    def domain_zone(cd):
        zs = {zone_of(m) for m, _ in domains[cd]}
        return zs.pop() if len(zs) == 1 else None

    for z, (title, bg) in ZONES.items():
        members = [m for m in machines if zone_of(m) == z]
        if not members:
            continue
        g.append(f"  subgraph cluster_{z} {{")
        g.append(f'    label={q(title)}; style="rounded,filled"; fillcolor="{bg}"; '
                 'color="#999999"; fontsize=15;')
        g += [machine_node(m) for m in members]
        g += [domain_node(cd) for cd in domains if domain_zone(cd) == z]
        g.append("  }")
    g += [machine_node(m) for m in machines if zone_of(m) is None]
    g += [domain_node(cd).replace("    ", "  ", 1) for cd in domains if domain_zone(cd) is None]

    for cd, ends in domains.items():
        for m, iface in ends:
            a, b = m, "cd_" + cd
            if prof.get(a, 0) > prof.get(b, 0):
                a, b = b, a
            g.append(f"  {q(a)} -> {q(b)} [label={q(labels[(m, iface)])}];")

    # Légende
    g.append("  subgraph cluster_legende {")
    g.append('    label="Légende"; style=rounded; color="#999999"; fontsize=13;')
    for r, (color, shape) in ROLES.items():
        g.append(f'    "leg_{r}" [label="{r}", shape={shape}, style=filled, '
                 f'fillcolor="{color}", fontcolor=white, color="{color}"];')
    g.append('    "leg_cd" [label="domaine de collision\\nsous-réseau", shape=ellipse, '
             'style="filled,dashed", fillcolor="#fff8c4", color="#b59f00", fontsize=10];')
    g.append('    "leg_routeur" -> "leg_box" -> "leg_serveur" -> "leg_pc" -> "leg_cd" [style=invis];')
    g.append("  }")
    g.append("}")

    OUT.mkdir(exist_ok=True)
    dot_file = OUT / "topologie.dot"
    dot_file.write_text("\n".join(g) + "\n")
    if not shutil.which("dot"):
        sys.exit(f"{dot_file} écrit, mais Graphviz (`dot`) est absent : sudo apt install graphviz")
    subprocess.run(["dot", "-Tsvg", str(dot_file), "-o", str(OUT / "topologie.svg")], check=True)
    subprocess.run(["dot", "-Tpng", "-Gdpi=150", str(dot_file), "-o", str(OUT / "topologie.png")],
                   check=True)
    print(f"OK : {OUT/'topologie.png'} et {OUT/'topologie.svg'}")


if __name__ == "__main__":
    main()
