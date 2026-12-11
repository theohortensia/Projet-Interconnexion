# Oral – Partie 1 : le cœur OSPF de l'AS 10

Support : `docs/topologie.png`. On suit le schéma de haut en bas, dans le cadre bleu « AS 10 ».

## 1. La zone

« Le cadre bleu, c'est notre AS, l'AS 10, avec le bloc public 120.0.160.0/20. À l'intérieur, tous les routeurs sont en OSPF dans une seule zone, la zone 0. Avec quatre routeurs, une seule zone suffit : pas besoin de routeur de bordure de zone. »

## 2. Les routeurs (les boîtes bleues)

« Les boîtes bleues sont les routeurs. Ils tournent tous sous FRRouting, avec l'image `kathara/frr:10`. Ma partie, c'est le cœur, `as10_r_coeur`, et le routeur d'accès des particuliers, `as10_r_acc_part`.
- `as10_r_coeur` est au centre : il relie le routeur de bord, les deux routeurs d'accès et le LAN des services du FAI.
- `as10_r_acc_part` raccorde le réseau de collecte, où se branchent les box des particuliers. »

## 3. Les loopbacks (« lo » sous chaque nom)

« Sous chaque routeur, on voit une adresse `lo` : 120.0.160.1 pour le bord, .2 pour le cœur, .3 pour l'accès particuliers et .4 pour l'accès entreprises. C'est une adresse en /32 posée sur l'interface loopback. On s'en sert comme router-id OSPF. Elle est aussi annoncée dans OSPF, ce qui permet de joindre chaque routeur par une adresse qui ne dépend d'aucun lien physique. »

## 4. Les liens /30 (les ellipses jaunes)

« Chaque ellipse jaune est un domaine de collision Kathará, c'est-à-dire un câble, avec son sous-réseau. Entre deux routeurs, on utilise des /30, qui donnent exactement deux adresses utilisables, une par extrémité :
- `as10_bc` 120.0.160.16/30 : bord en .17, cœur en .18 ;
- `as10_cp` 120.0.160.20/30 : cœur en .21, accès particuliers en .22 ;
- `as10_ce` 120.0.160.24/30 : cœur en .25, accès entreprises en .26.

Sur ces liens, OSPF est configuré en point à point : il n'y a donc pas d'élection de DR/BDR. Les timers sont courts, avec un hello toutes les 2 s et un voisin déclaré mort après 8 s, pour qu'on voie vite la reconvergence. »

## 5. Le lien de secours

« En bas du cadre, l'ellipse `as10_pe` 120.0.160.28/30 relie directement les deux routeurs d'accès : .29 côté particuliers, .30 côté entreprises. C'est un lien de secours. Normalement, le trafic passe par le cœur. Si le lien `as10_cp` tombe, OSPF s'en rend compte en 8 s au plus et recalcule un chemin qui passe par `as10_r_acc_ent`. Les particuliers gardent alors l'accès au reste de l'AS. »

## 6. Ce que montrent les autres éléments du cadre

- « `as10_svc` 120.0.160.64/27 : le LAN des services du FAI derrière le cœur (.65), avec le DNS `as10_dns` en .66. Ce réseau est annoncé dans OSPF mais déclaré passif : on n'envoie pas de hello vers des serveurs.
- `as10_collecte` 120.0.162.0/24 : le réseau de collecte derrière `as10_r_acc_part` (.1). On y trouve le serveur DHCP du FAI `as10_dhcp` (.2) et la box `as10_box1`, qui prend son adresse en DHCP. Ce réseau est lui aussi annoncé et passif.
- En haut, `as10_r_bord` est la sortie vers l'AS 13. Il injecte une route par défaut dans OSPF (`default-information originate`). Le cœur et les routeurs d'accès savent donc envoyer vers lui tout ce qui sort de l'AS.
- Les cadres orange (entreprise) et gris (AS 13) sont les parties de mes collègues. »

## 7. Les scripts

« Chaque routeur a deux fichiers :
- `as10_r_coeur.startup` est exécuté au démarrage du conteneur. Il pose les adresses avec `ip address add` (la loopback, puis une adresse par interface eth0…eth3) et lance FRR avec `systemctl start frr`.
- `as10_r_coeur/etc/frr/frr.conf` est copié dans le conteneur par Kathará. Il contient la configuration OSPF : le router-id, une ligne `network … area 0` par sous-réseau à annoncer, `passive-interface` pour les LAN sans routeur, et les réglages point à point et les timers par interface.
- Le fichier `daemons` active zebra (la table de routage), ospfd et staticd.

`as10_r_acc_part` suit exactement le même modèle, avec ses propres adresses. Enfin, `lab.conf` décrit le câblage : pour chaque machine, quelle interface va dans quel domaine de collision. Le schéma que vous voyez est d'ailleurs généré automatiquement à partir de ce fichier. »
