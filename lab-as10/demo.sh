#!/bin/bash
# Demo de l'AS 10 (groupe R4) pour l'evaluation.
# A lancer depuis le dossier du lab, APRES "kathara lstart --noterminals" et ~30 s d'attente.
#   ./demo.sh          -> pause entre chaque etape (Entree pour continuer)
#   ./demo.sh --auto   -> enchaine tout sans pause (pour repeter)

AUTO=0; [ "$1" = "--auto" ] && AUTO=1
B=$'\e[1m'; C=$'\e[36m'; Y=$'\e[33m'; N=$'\e[0m'

etape() {  # etape "titre" "explication"
  echo; echo "${B}${C}==================== $1 ====================${N}"
  echo "${Y}$2${N}"
}
run() {    # run equipement "commande"
  echo "${B}\$ kathara exec $1 -- $2${N}"
  kathara exec "$1" -- bash -c "$2"
}
pause() { [ $AUTO -eq 1 ] && return; echo; read -rp "  [Entree pour continuer]" _; }

# Adresses donnees par DHCP (elles changent a chaque demarrage)
PC1_IP=$(kathara exec as10_pc1 -- ip -4 -o addr show eth0 2>/dev/null | awk '{print $4}' | cut -d/ -f1)
BOX_WAN=$(kathara exec as10_box1 -- ip -4 -o addr show eth0 2>/dev/null | awk '{print $4}' | cut -d/ -f1)
EMP_IP=$(kathara exec ent10_pc1 -- ip -4 -o addr show eth0 2>/dev/null | awk '{print $4}' | cut -d/ -f1)

etape "1. OSPF dans l'AS 10" \
"Les 4 routeurs de l'AS (bord, coeur, acces particuliers, acces entreprises) s'echangent leurs routes en OSPF, zone 0.
r_coeur doit voir ses 3 voisins en etat Full, et apprendre tous les reseaux de l'AS + une route par defaut vers r_bord."
run as10_r_coeur "vtysh -c 'show ip ospf neighbor'"
run as10_r_coeur "vtysh -c 'show ip route ospf' | grep -E '^O'"
pause

etape "2. BGP avec l'AS 13" \
"r_bord parle eBGP avec l'AS voisin (ici un AS 13 simule). On n'annonce QUE notre agregat 120.0.160.0/20 (route-maps).
On apprend 120.0.208.0/20 de l'AS 13, et l'AS 13 ne voit de nous que le /20."
run as10_r_bord "vtysh -c 'show ip bgp summary' | grep -A1 Neighbor"
run as10_r_bord "vtysh -c 'show ip bgp' | grep -E '^ ?\*'"
run as13_r_bord "vtysh -c 'show ip bgp' | grep -E '^ ?\*'"
pause

etape "3. Box du particulier : zero configuration" \
"La box a recu son adresse publique du DHCP du FAI, et le PC de la maison a recu une adresse privee de la box.
Personne n'a rien configure a la main."
run as10_box1 "ip -4 -br addr show eth0"
run as10_pc1  "ip -4 -br addr show eth0; ip route | head -1; cat /etc/resolv.conf | grep nameserver"
pause

etape "4. Le particulier sort sur Internet" \
"Le PC de la maison (192.168.1.x, prive) joint l'AS 13. Le traceroute montre le chemin :
box -> r_acc_part -> r_coeur -> r_bord -> AS 13. La box fait du NAT."
run as10_pc1 "ping -c 3 120.0.208.10"
run as10_pc1 "traceroute -n -w1 120.0.208.10"
pause

etape "5. DNS : le particulier resout le site de l'entreprise" \
"Le DNS du FAI (120.0.160.66) transmet les questions sur entreprise10.fr au DNS de l'entreprise, dans sa DMZ."
run as10_pc1 "dig +short intranet.entreprise10.fr"
run as10_pc1 "curl -s http://intranet.entreprise10.fr | grep -o '<h1>.*</h1>'"
pause

etape "6. Entreprise 10 : l'employe" \
"Le poste employe a recu une adresse privee 10.10.10.x et le DNS de l'entreprise par DHCP (routeur ent10_r).
Il joint la DMZ (DNS, web) et sort sur Internet par le NAT de ent10_r."
run ent10_pc1 "ip -4 -br addr show eth0"
run ent10_pc1 "ping -c 2 120.0.165.3"
run ent10_pc1 "ping -c 2 120.0.208.10"
run ent10_pc1 "curl -s http://www.entreprise10.fr | grep -o '<h1>.*</h1>'"
pause

etape "7. Depuis l'exterieur (AS 13)" \
"Un client de l'AS 13 voit le site web public de l'entreprise (DMZ) a travers BGP + OSPF."
run as13_pc "ping -c 2 120.0.165.3"
run as13_pc "curl -s http://120.0.165.3 | grep -o '<h1>.*</h1>'"
pause

etape "8. Le pare-feu protege les employes" \
"On se place cote FAI (r_acc_ent) et on ajoute une route vers le LAN employes, comme le ferait un attaquant.
La DMZ repond, mais l'employe ($EMP_IP) ne repond pas : ent10_r jette les paquets (ping et TCP)."
run as10_r_acc_ent "ip route replace 10.10.10.0/24 via 120.0.164.2"
run as10_r_acc_ent "ping -c 2 -W 2 120.0.165.3 | tail -2"
run as10_r_acc_ent "ping -c 2 -W 2 $EMP_IP | tail -2"
run as10_r_acc_ent "timeout 3 bash -c 'echo > /dev/tcp/$EMP_IP/22' && echo 'connexion acceptee' || echo 'pas de reponse (DROP)'"
run as10_r_acc_ent "ip route del 10.10.10.0/24"
echo "${Y}Meme chose pour la maison : le PC ($PC1_IP) est invisible derriere la box.${N}"
run as10_r_acc_part "ip route replace 192.168.1.0/24 via $BOX_WAN; ping -c 2 -W 2 $PC1_IP | tail -2; ip route del 192.168.1.0/24"
pause

etape "9. Panne d'un lien : OSPF reconverge" \
"On coupe le lien r_coeur <-> r_acc_part. Apres quelques secondes, OSPF fait passer le trafic
par le lien de secours r_acc_part <-> r_acc_ent (120.0.160.30 apparait dans le traceroute)."
run as10_pc1 "traceroute -n -w1 120.0.208.10 | sed -n '3,5p'"
run as10_r_acc_part "ip link set eth0 down"
echo "${Y}... on attend 10 s (dead-interval OSPF = 8 s)${N}"; sleep 10
run as10_pc1 "ping -c 2 120.0.208.10 | tail -2"
run as10_pc1 "traceroute -n -w1 120.0.208.10 | sed -n '3,6p'"
echo "${Y}On remet le lien.${N}"
run as10_r_acc_part "ip link set eth0 up"
sleep 12
run as10_pc1 "traceroute -n -w1 120.0.208.10 | sed -n '3,5p'"

echo; echo "${B}${C}Fin de la demo.${N}"
