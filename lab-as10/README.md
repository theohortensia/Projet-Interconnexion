# Lab Kathará – AS 10 (groupe R4) – état pour l'évaluation partielle

Ce lab fait tourner, sur un seul PC, le cœur de l'AS 10 et ses premiers clients :
**14 conteneurs**, testés avec Kathará 3.8.4 et les images `kathara/base` et `kathara/frr:10`.

## Lancer et vérifier

```bash
cd lab-as10
kathara lstart --noterminals    # ~20 s
sleep 30                        # le temps qu'OSPF, BGP et les DHCP se mettent en place
./verif.sh                      # 20 tests, doit finir par "20 OK, 0 KO"
kathara lclean                  # pour tout arrêter
```

Sous Windows/macOS : fichiers en fins de ligne **LF** (pas CRLF), sinon les `.startup` échouent.

## Ce qui tourne

Schéma généré depuis `lab.conf` : [`docs/topologie.png`](../docs/topologie.png) (et `.svg`). Pour le régénérer après une modif du lab : `python3 lab-as10/topologie.py` (nécessite Graphviz, `sudo apt install graphviz`).

```
                    AS 13 simulé (120.0.208.0/20)
                    as13_pc ── as13_r_bord
                                   │ ix_10_13  120.0.161.0/30   (eBGP AS10 <-> AS13)
 ┌──────────────── AS 10  120.0.160.0/20  (OSPF zone 0) ─────────────────┐
 │                          as10_r_bord  lo 120.0.160.1                  │
 │                                │ .16/30                               │
 │   as10_dns ── LAN services ── as10_r_coeur  lo .2                     │
 │   120.0.160.66   .64/27       │ .20/30          │ .24/30              │
 │                    as10_r_acc_part ─(secours .28/30)─ as10_r_acc_ent  │
 │                       lo .3    │                     lo .4   │        │
 └────────────────────────────────┼─────────────────────────────┼────────┘
           collecte 120.0.162.0/24│                             │ 120.0.164.0/30
         as10_dhcp ───────────────┤                          ent10_r (NAT, pare-feu, DHCP)
                              as10_box1 (DHCP, NAT)           │ DMZ 120.0.165.0/26   │ employés 10.10.10.0/24
                                  │ 192.168.1.0/24          ent10_dns  ent10_web    ent10_pc1
                               as10_pc1
```

| Conteneur | Rôle | Adresses |
| --- | --- | --- |
| as10_r_bord | Routeur de bord : eBGP (AS 10), OSPF, annonce uniquement 120.0.160.0/20 | lo 120.0.160.1, .17/30, 120.0.161.1/30 |
| as10_r_coeur | Cœur OSPF, passerelle du LAN services | lo .2, .18, .21, .25, 120.0.160.65/27 |
| as10_r_acc_part | Accès particuliers | lo .3, .22, .29, 120.0.162.1/24 |
| as10_r_acc_ent | Accès entreprises (route statique vers la DMZ, redistribuée dans OSPF) | lo .4, .26, .30, 120.0.164.1/30 |
| as10_dns | DNS du FAI (bind9) : résolveur + zone as10.net | 120.0.160.66 |
| as10_dhcp | DHCP du FAI (dnsmasq) pour les box | 120.0.162.2 |
| as10_box1 | Box : WAN en DHCP, DHCP maison, NAT, pare-feu | WAN 120.0.162.x, LAN 192.168.1.1 |
| as10_pc1 | PC à la maison, tout en DHCP | 192.168.1.x |
| ent10_r | Routeur du site principal : NAT, pare-feu 3 zones, DHCP employés | 120.0.164.2, 120.0.165.1, 10.10.10.1 |
| ent10_dns | DNS de l'entreprise, zone entreprise10.fr | 120.0.165.2 |
| ent10_web | Intranet (apache2) | 120.0.165.3 |
| ent10_pc1 | Poste employé en DHCP | 10.10.10.x |
| as13_r_bord, as13_pc | **AS 13 simulé** pour tester BGP sans le groupe R5 | 120.0.161.2, 120.0.208.0/24 |

## Démo pour l'évaluation

Démo à la main : suivre [`DEMO.md`](DEMO.md) (commandes, résultats attendus, phrases à dire). Version automatique :

```bash
kathara lstart --noterminals && sleep 30
./demo.sh          # une étape à la fois : Entrée pour passer à la suivante
./demo.sh --auto   # tout d'un coup, pour répéter avant l'oral
```

9 étapes, chacune précédée d'une phrase à dire à l'oral :

1. OSPF : les 3 voisins de r_coeur en Full et les routes apprises.
2. BGP : la session avec l'AS 13 ; on n'annonce que 120.0.160.0/20.
3. Box sans configuration : adresses reçues par DHCP (box et PC).
4. Le PC de la maison ping l'AS 13, avec un traceroute à travers tout l'AS.
5. DNS : le PC résout et ouvre intranet.entreprise10.fr.
6. L'employé de l'entreprise : DHCP, ping de la DMZ et d'Internet, intranet.
7. Depuis l'AS 13 : ping et page web de la DMZ.
8. Pare-feu : depuis le FAI, la DMZ répond mais pas l'employé ni le PC de la maison.
9. Panne : on coupe un lien, OSPF repasse par le lien de secours, puis on le remet.

## Commandes utiles une par une

```bash
# OSPF : voisins et routes apprises
kathara exec as10_r_coeur -- vtysh -c "show ip ospf neighbor"
kathara exec as10_r_coeur -- vtysh -c "show ip route ospf"

# BGP : session, préfixes reçus, et ce que voit l'AS 13 (seulement notre /20)
kathara exec as10_r_bord -- vtysh -c "show ip bgp summary"
kathara exec as13_r_bord -- vtysh -c "show ip bgp"

# Box "sans configuration" : le PC a tout reçu par DHCP et sort par le NAT
kathara exec as10_pc1 -- ip addr show eth0
kathara exec as10_pc1 -- traceroute -n 120.0.208.10

# Reconvergence OSPF : on coupe coeur <-> acc_part, le trafic passe par le lien de secours
kathara exec as10_r_acc_part -- ip link set eth0 down
sleep 10
kathara exec as10_pc1 -- traceroute -n 120.0.208.10     # passe maintenant par 120.0.160.30
kathara exec as10_r_acc_part -- ip link set eth0 up

# Entreprise : DNS interne, intranet, et pare-feu (l'extérieur ne voit pas les employés)
kathara exec ent10_pc1 -- curl -s http://intranet.entreprise10.fr
kathara exec as13_pc -- curl -s http://120.0.165.3
./verif.sh   # section 4 : depuis le FAI, la DMZ répond mais les employés non (ping et TCP)
```

## Organisation des fichiers

- `lab.conf` : équipements et liens (domaines de collision préfixés `as10_`, `ent10_`, `ix_`).
- `<equipement>.startup` : adresses, routes, NAT, pare-feu, services lancés au démarrage.
- `<routeur>/etc/frr/frr.conf` et `daemons` : config OSPF/BGP.
- `as10_dns/etc/bind`, `ent10_dns/etc/bind`, `ent10_web/var/www/html` : fichiers copiés dans les conteneurs.

## Pas encore fait (étapes suivantes)

- QoS sur as10_r_acc_ent (tc HTB + DSCP).
- Seconde box (particulier d'un autre groupe) et site secondaire hébergé.
- Annuaire LDAP, VoIP Asterisk, VPN WireGuard (site à site + nomade) : demandent une image maison, ces logiciels ne sont pas dans `kathara/base`.
- Remplacer l'AS 13 simulé par la vraie interconnexion avec les autres groupes.
