# Fiche de démo manuelle – AS 10 (groupe R4)

Toutes les commandes se tapent depuis le dossier `lab-as10`, dans l'ordre. Pour chaque étape, on a :
**ce qu'on dit à l'oral**, la ou les commandes, puis **ce qu'on doit voir**.
Durée : environ 10 minutes.

> Astuce : préparer deux terminaux. Le premier pour les commandes, le second avec cette fiche ouverte.

## 0. Avant l'évaluation (5 min avant)

```bash
git pull
cd lab-as10
kathara lstart --noterminals
sleep 30
./verif.sh                     # doit finir par "20 OK, 0 KO" : tout est prêt
```

Les adresses DHCP changent à chaque démarrage. Noter celles du jour, elles servent aux étapes 4 et 7 :

```bash
kathara exec as10_box1 -- ip -4 -br addr show eth0     # BOX_WAN = 120.0.162.x
kathara exec as10_pc1  -- ip -4 -br addr show eth0     # PC1     = 192.168.1.x
kathara exec ent10_pc1 -- ip -4 -br addr show eth0     # EMP     = 10.10.10.x
```

## 1. Présentation de l'architecture (sans commande)

> « Notre AS 10 possède le préfixe 120.0.160.0/20. C'est un petit FAI : 4 routeurs FRR en OSPF, un routeur de bord qui parle BGP avec l'AS voisin, un routeur d'accès pour les particuliers et un pour les entreprises. Comme client, on a une box de particulier et le site principal de notre entreprise. L'AS 13 est simulé dans notre lab en attendant l'interconnexion avec le groupe R5. »

Montrer le schéma : `docs/architecture.png`.

## 2. OSPF dans l'AS

> « À l'intérieur de l'AS, les routeurs s'échangent leurs routes en OSPF, avec une seule zone 0. Le routeur de cœur a trois voisins. »

```bash
kathara exec as10_r_coeur -- vtysh -c "show ip ospf neighbor"
```
**On doit voir** 3 lignes en `Full/-` : 120.0.160.1 (bord), 120.0.160.3 (accès particuliers) et 120.0.160.4 (accès entreprises).

> « Il apprend tous les réseaux de l'AS, ainsi qu'une route par défaut annoncée par le routeur de bord. »

```bash
kathara exec as10_r_coeur -- vtysh -c "show ip route ospf"
```
**On doit voir** `O>* 0.0.0.0/0 via 120.0.160.17`, puis `120.0.162.0/24` (collecte des box) et `120.0.165.0/26` (DMZ de l'entreprise).

## 3. BGP avec l'AS voisin

> « En bordure, on parle eBGP avec l'AS 13. Nos route-maps n'annoncent que notre agrégat /20 et refusent en entrée nos propres préfixes et les adresses privées. »

```bash
kathara exec as10_r_bord -- vtysh -c "show ip bgp summary"
kathara exec as10_r_bord -- vtysh -c "show ip bgp"
```
**On doit voir** le voisin 120.0.161.2 (AS 13) avec 1 préfixe reçu et 1 envoyé, puis `120.0.160.0/20` (le nôtre) et `120.0.208.0/20` appris via l'AS 13.

> « De son côté, l'AS 13 ne voit qu'un seul préfixe de nous : le /20. Nos réseaux internes ne fuient pas. »

```bash
kathara exec as13_r_bord -- vtysh -c "show ip bgp"
```
**On doit voir** une seule route en 120.0.16x : `120.0.160.0/20`, avec le chemin d'AS `10`.

## 4. Box du particulier : zéro configuration

> « Le particulier branche sa box et n'a rien à configurer. La box reçoit son adresse publique du DHCP du FAI, puis elle sert elle-même de DHCP et de NAT pour la maison. »

```bash
kathara exec as10_box1 -- ip -4 -br addr show eth0
kathara exec as10_pc1 -- bash -c "ip -4 -br addr show eth0; ip route; grep nameserver /etc/resolv.conf"
```
**On doit voir** une adresse 120.0.162.x pour la box, et pour le PC une adresse 192.168.1.x, `default via 192.168.1.1` et le DNS du FAI `120.0.160.66`.

## 5. Pings et traceroute : le particulier sort sur Internet

> « Le PC de la maison, en adresse privée, joint un client de l'AS 13. Le traceroute montre le chemin à travers tout notre AS. »

```bash
kathara exec as10_pc1 -- ping -c 3 120.0.208.10
kathara exec as10_pc1 -- traceroute -n 120.0.208.10
```
**On doit voir** 0 % de perte, puis les sauts suivants :

| Saut | Adresse | Équipement |
| --- | --- | --- |
| 1 | 192.168.1.1 | la box |
| 2 | 120.0.162.1 | r_acc_part |
| 3 | 120.0.160.21 | r_coeur |
| 4 | 120.0.160.17 | r_bord |
| 5 | 120.0.161.2 | routeur de l'AS 13 |
| 6 | 120.0.208.10 | le PC de l'AS 13 |

> « Le DNS fonctionne aussi : le DNS du FAI transmet les questions sur entreprise10.fr au DNS de l'entreprise. »

```bash
kathara exec as10_pc1 -- dig +short intranet.entreprise10.fr
kathara exec as10_pc1 -- curl -s http://intranet.entreprise10.fr
```
**On doit voir** `120.0.165.3`, puis la page « Intranet de l'entreprise 10 ».

## 6. Entreprise 10 : l'employé

> « Dans l'entreprise, le poste employé reçoit une adresse privée par le DHCP du routeur du site. Il joint la DMZ, sort sur Internet par le NAT, et ouvre l'intranet par son nom. »

```bash
kathara exec ent10_pc1 -- ip -4 -br addr show eth0
kathara exec ent10_pc1 -- ping -c 2 120.0.165.3
kathara exec ent10_pc1 -- ping -c 2 120.0.208.10
kathara exec ent10_pc1 -- curl -s http://www.entreprise10.fr
```
**On doit voir** une adresse 10.10.10.x, deux pings réussis et la page de l'intranet.

> « Depuis l'extérieur, l'AS 13 voit le site web public de la DMZ. »

```bash
kathara exec as13_pc -- ping -c 2 120.0.165.3
kathara exec as13_pc -- curl -s http://120.0.165.3
```

## 7. Le pare-feu protège les employés et la maison

> « On se met à la place d'un attaquant côté FAI, sur r_acc_ent, et on force une route vers le réseau des employés. La DMZ répond, mais l'employé ne répond pas : le pare-feu de ent10_r jette les paquets. »

Remplacer `EMP` par l'adresse notée à l'étape 0 :

```bash
kathara exec as10_r_acc_ent -- ip route add 10.10.10.0/24 via 120.0.164.2
kathara exec as10_r_acc_ent -- ping -c 2 120.0.165.3          # répond (DMZ)
kathara exec as10_r_acc_ent -- ping -c 2 -W 2 EMP             # 100 % de perte
kathara exec as10_r_acc_ent -- ip route del 10.10.10.0/24
```

> « C'est pareil pour la maison : derrière la box, le PC est invisible. »

Remplacer `BOX_WAN` et `PC1` :

```bash
kathara exec as10_r_acc_part -- ip route add 192.168.1.0/24 via BOX_WAN
kathara exec as10_r_acc_part -- ping -c 2 -W 2 PC1            # 100 % de perte
kathara exec as10_r_acc_part -- ip route del 192.168.1.0/24
```

Pour montrer les règles si on nous le demande :

```bash
kathara exec ent10_r -- iptables -L FORWARD -v -n
kathara exec ent10_r -- iptables -t nat -L POSTROUTING -v -n
```

## 8. Panne d'un lien : OSPF reconverge

> « On coupe le lien entre le cœur et l'accès particuliers. OSPF détecte la panne en 8 secondes et fait passer le trafic par le lien de secours entre les deux routeurs d'accès. »

```bash
kathara exec as10_r_acc_part -- ip link set eth0 down
sleep 10
kathara exec as10_pc1 -- ping -c 2 120.0.208.10
kathara exec as10_pc1 -- traceroute -n 120.0.208.10
```
**On doit voir** que le ping marche toujours, et que le saut 3 est devenu **120.0.160.30** (r_acc_ent) au lieu de 120.0.160.21.

> « On remet le lien, et le chemin direct revient. »

```bash
kathara exec as10_r_acc_part -- ip link set eth0 up
sleep 12
kathara exec as10_pc1 -- traceroute -n 120.0.208.10            # saut 3 = 120.0.160.21
```

## 9. Conclusion (sans commande)

> « Pour la suite, il reste à faire la QoS vers les entreprises, la VoIP Asterisk, l'annuaire LDAP, le site secondaire et le VPN WireGuard, ainsi que la vraie interconnexion BGP avec les autres groupes. »

## Si quelque chose ne marche pas

- Pour voir les erreurs de démarrage d'un équipement : `kathara connect -l <equipement>`.
- Pour ouvrir un shell sur un équipement : `kathara connect <equipement>`, puis `vtysh` sur un routeur.
- Pour tout relancer : `kathara lclean && kathara lstart --noterminals`, puis attendre 30 s.
