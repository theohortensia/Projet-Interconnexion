# Architecture de l'AS 10 (groupe R4)

Version complète et commentable : [doc d'architecture](https://claude.ai/artifact/4gfg5wLd3zfN1oTyJyx9ke).

![Topologie de l'AS 10](architecture.png)

## Hypothèses à confirmer avec l'encadrant

- Groupe R4, X = 10 : AS 10, préfixe **120.0.160.0/20**.
- Voisins « x+1 » / « x+2 » : on suppose une rotation entre les groupes R, donc R5 (AS 13) et R1 (AS 1).
- On suit les schémas du sujet : le site annexe de l'entreprise x est dans l'AS x+1, son employé nomade chez l'AS x+2.

## Plan d'adressage

| Bloc | Usage |
| --- | --- |
| 120.0.160.0/28 | Loopbacks : r_bord .1, r_coeur .2, r_acc_part .3, r_acc_ent .4 |
| 120.0.160.16/28 | Liens /30 internes : bord–coeur .16, coeur–acc_part .20, coeur–acc_ent .24, acc_part–acc_ent .28 (secours) |
| 120.0.160.64/27 | LAN services du FAI (passerelle .65, DNS .66) |
| 120.0.161.0/24 | Liens d'interconnexion (ix_10_13 = 120.0.161.0/30) |
| 120.0.162.0/24 | Collecte particuliers (WAN des box, DHCP .2) |
| 120.0.164.0/30 | Lien vers le site principal de l'entreprise 10 |
| 120.0.164.4/30 | Lien vers le site secondaire hébergé (autre groupe) |
| 120.0.165.0/26 | DMZ de l'entreprise 10 (routeur .1, DNS .2, web .3, VoIP .4, VPN .5) |
| 120.0.165.64/27 | Bloc public du site secondaire hébergé |
| 120.0.168.0/21 | Réserve |

Privé : 192.168.1.0/24 derrière chaque box ; entreprise 10 en 10.10.0.0/16
(employés .10, serveurs .20, téléphones .30, site secondaire .100, VPN nomades .200, tunnel .255.0/30).

## Choix principaux

- **Routage** : OSPF zone 0 dans l'AS (FRRouting) ; eBGP sur r_bord, qui n'annonce que le /20 (route-maps en entrée et en sortie) et injecte une route par défaut dans OSPF.
- **Particuliers** : box « sans configuration » (WAN en DHCP du FAI, DHCP maison, NAT, pare-feu).
- **Entreprises** : QoS sur r_acc_ent (tc HTB + DSCP, VoIP prioritaire).
- **Entreprise 10** : routeur avec NAT et pare-feu à 3 zones (DMZ, employés, serveurs), DHCP, DNS bind9, intranet web, LDAP, VoIP Asterisk, WireGuard site à site et nomade.

## Avancement

Voir [`lab-as10/README.md`](../lab-as10/README.md) : cœur OSPF, BGP avec un AS 13 simulé, box et site principal sont faits et testés (`verif.sh`, 20 tests).
