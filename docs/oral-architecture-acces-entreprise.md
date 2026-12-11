# Oral : architecture et accès entreprise

Support : `docs/topologie.png`. Ma partie couvre l'architecture d'ensemble, puis l'accès entreprise (le bas à droite du schéma).

## Partie A : l'architecture

**1. Les trois cadres.** « Le schéma est généré automatiquement à partir de `lab.conf`, donc il montre exactement ce qui tourne. Il y a trois zones :
- en bleu, notre AS, l'AS 10, avec le bloc public 120.0.160.0/20 : c'est le FAI ;
- en orange, notre client entreprise, l'entreprise 10, sur son site principal ;
- en gris, en haut, l'AS 13 simulé, qui remplace le groupe voisin R5 en attendant l'interconnexion réelle. »

**2. La légende.** « En bleu, les routeurs (FRRouting). En violet, la box d'un particulier. En vert, les serveurs. En gris, les PC. Les ellipses jaunes sont les câbles Kathará, avec leur sous-réseau. Sur chaque trait, on lit l'interface et l'adresse IP, ou "DHCP". »

**3. La logique de haut en bas.**
- « En haut, Internet, représenté par l'AS 13. On s'y raccorde en eBGP par le lien `ix_10_13`, en 120.0.161.0/30. Le routeur de bord n'annonce que notre /20 et injecte une route par défaut dans l'AS.
- Au milieu, le cœur de l'AS : quatre routeurs en OSPF zone 0, reliés par des liens /30. Chacun a une loopback (.1 à .4) qui sert d'identifiant.
- En bas, les deux accès. À gauche, l'accès particuliers : réseau de collecte, DHCP du FAI, box, PC. À droite, l'accès entreprises, qui est ma partie. »

**4. Le plan d'adressage.** « On a découpé le /20 par usage : 120.0.160.0/24 pour l'infrastructure (loopbacks, liens /30, LAN services), 161 pour les interconnexions, 162 pour la collecte particuliers, 164 pour les liens vers les entreprises et 165 pour les adresses publiques de l'entreprise 10. En interne, l'entreprise utilise du privé, en 10.10.0.0/16. »

## Partie B : l'accès entreprise

**5. Le routeur d'accès `as10_r_acc_ent` (lo 120.0.160.4).** « C'est le routeur du FAI auquel se raccordent les entreprises. Il a trois liens :
- eth0 vers le cœur, sur `as10_ce` 120.0.160.24/30 (le cœur en .25, lui en .26) ;
- eth1, le lien de secours `as10_pe` .28/30 vers l'accès particuliers : si le lien vers le cœur tombe, OSPF fait passer le trafic par là ;
- eth2 vers le client, sur `as10_ent_p` 120.0.164.0/30 : .1 côté FAI, .2 côté entreprise. »

**6. Comment le FAI joint l'entreprise.** « L'entreprise a 64 adresses publiques, 120.0.165.0/26. Le FAI ne fait pas d'OSPF avec le client. Sur `acc_ent`, il y a une route statique, "120.0.165.0/26 via 120.0.164.2", redistribuée dans OSPF (`redistribute static`). Tout l'AS sait donc joindre la DMZ, et comme ce bloc fait partie de notre /20, il est visible depuis l'AS 13 via BGP. L'interface eth2 est passive : on n'envoie pas de hello OSPF chez le client. »

**7. Le routeur de l'entreprise `ent10_r` (cadre orange).** « C'est la passerelle du site. Il a trois interfaces, donc trois zones :
- eth0 vers le FAI (120.0.164.2), avec une route par défaut vers .1 ;
- eth1 vers la DMZ `ent10_dmz` 120.0.165.0/26 (adresses publiques), où il est en .1 ;
- eth2 vers les employés `ent10_users` 10.10.10.0/24 (adresses privées), où il est en .1. »

**8. Ce qu'il fait.**
- « **DHCP** (dnsmasq) pour les employés : adresse, passerelle 10.10.10.1, DNS de l'entreprise et domaine entreprise10.fr. C'est pour ça que `ent10_pc1` est marqué "DHCP".
- **NAT** : les employés sortent sur Internet avec l'adresse publique du routeur.
- **Pare-feu à trois zones** (iptables, politique par défaut DROP) : les employés peuvent aller partout, la DMZ peut sortir vers Internet, et depuis l'extérieur on n'autorise que le web (TCP 80) et le DNS (53) vers les bons serveurs de la DMZ. Rien n'entre vers les employés. »

**9. La DMZ.** « Elle contient les deux serveurs publics de l'entreprise :
- `ent10_dns` en .2 (bind9), qui fait autorité sur la zone entreprise10.fr (ns, routeur, www, intranet) ;
- `ent10_web` en .3 (apache2), qui sert l'intranet. »

**10. Les scripts.**
- « `as10_r_acc_ent.startup` pose les adresses, puis lance FRR. Son `frr.conf` contient la route statique, le réseau OSPF et la redistribution.
- `ent10_r.startup` contient tout le site : adresses, route par défaut, dnsmasq, règles NAT et pare-feu.
- Les serveurs ont leur fichier de config dans leur dossier : `etc/bind` pour le DNS, `var/www/html` pour le web. Kathará les copie dans le conteneur au démarrage. »

**11. La suite.** « Il reste à ajouter la QoS sur `acc_ent` pour prioriser la VoIP, le LDAP, la VoIP Asterisk, le VPN WireGuard vers le site annexe et l'employé nomade, et le site secondaire hébergé (120.0.164.4/30, déjà réservé dans le plan). »
