#!/bin/bash
# Verification du lab AS 10, a lancer depuis le dossier du lab APRES "kathara lstart".
# Attendre ~30 s apres le demarrage (OSPF, BGP et DHCP).
OK=0; KO=0
test_cmd() {  # test_cmd "description" equipement "commande"
  if kathara exec "$2" -- bash -c "$3" >/dev/null 2>&1; then
    echo "  [OK] $1"; OK=$((OK+1))
  else
    echo "  [KO] $1"; KO=$((KO+1))
  fi
}
echo "== 1. OSPF dans le coeur =="
test_cmd "r_coeur a 3 voisins OSPF en Full"   as10_r_coeur "[ \$(vtysh -c 'show ip ospf neighbor' | grep -c Full) -eq 3 ]"
test_cmd "r_coeur connait le reseau de collecte" as10_r_coeur "ip route | grep -q '^120.0.162.0/24'"
test_cmd "r_coeur connait la DMZ de l'entreprise" as10_r_coeur "ip route | grep -q '^120.0.165.0/26'"
test_cmd "r_coeur a la route par defaut (vers r_bord)" as10_r_coeur "ip route | grep -q '^default.*via 120.0.160.17'"
echo "== 2. BGP avec l'AS 13 =="
test_cmd "session BGP etablie avec l'AS 13"   as10_r_bord "vtysh -c 'show ip bgp summary' | grep -q '^120.0.161.2 .* 1 \+1 '"
test_cmd "AS 10 apprend 120.0.208.0/20"       as10_r_bord "vtysh -c 'show ip bgp' | grep -q '120.0.208.0/20'"
test_cmd "AS 13 recoit seulement 120.0.160.0/20" as13_r_bord "[ \$(vtysh -c 'show ip bgp' | grep -cE '^ \*> +120\.0\.1(6|7)[0-9]\.') -eq 1 ]"
echo "== 3. Acces particulier (box) =="
test_cmd "la box a recu une adresse publique par DHCP" as10_box1 "ip -4 addr show eth0 | grep -q 'inet 120.0.162.'"
test_cmd "le PC a recu une adresse privee de la box"  as10_pc1  "ip -4 addr show eth0 | grep -q 'inet 192.168.1.'"
test_cmd "le PC joint l'AS 13 (via NAT + BGP)"       as10_pc1  "ping -c2 -W2 120.0.208.10"
test_cmd "le PC resout intranet.entreprise10.fr"     as10_pc1  "dig +short intranet.entreprise10.fr | grep -q 120.0.165.3"
# Test de securite probant : on se place juste devant la box (sur r_acc_part) avec une route
# temporaire vers le LAN de la maison. Sans NAT/pare-feu, le ping passerait.
PC1_IP=$(kathara exec as10_pc1 -- ip -4 -o addr show eth0 2>/dev/null | awk '{print $4}' | cut -d/ -f1)
BOX_WAN=$(kathara exec as10_box1 -- ip -4 -o addr show eth0 2>/dev/null | awk '{print $4}' | cut -d/ -f1)
test_cmd "le pare-feu de la box bloque un ping de l'exterieur vers le PC ($PC1_IP)" as10_r_acc_part \
  "ip route replace 192.168.1.0/24 via $BOX_WAN; ! ping -c2 -W2 $PC1_IP; r=\$?; ip route del 192.168.1.0/24; exit \$r"
echo "== 4. Entreprise 10, site principal =="
test_cmd "le poste employe a une adresse par DHCP"   ent10_pc1 "ip -4 addr show eth0 | grep -q 'inet 10.10.10.'"
test_cmd "le poste employe sort sur Internet (NAT)"  ent10_pc1 "ping -c2 -W2 120.0.208.10"
test_cmd "le poste employe ouvre l'intranet par son nom" ent10_pc1 "curl -s -m4 http://intranet.entreprise10.fr | grep -q 'entreprise 10'"
test_cmd "l'AS 13 ouvre le site web de la DMZ"       as13_pc "curl -s -m4 http://120.0.165.3 | grep -q 'entreprise 10'"
# Test de securite probant : depuis le FAI (r_acc_ent), avec une route temporaire vers le LAN
# employes via ent10_r. La DMZ doit repondre, les employes non (ping et TCP).
EMP_IP=$(kathara exec ent10_pc1 -- ip -4 -o addr show eth0 2>/dev/null | awk '{print $4}' | cut -d/ -f1)
test_cmd "temoin : le FAI joint la DMZ (120.0.165.3)" as10_r_acc_ent "ping -c1 -W2 120.0.165.3"
test_cmd "le pare-feu de ent10_r bloque le ping vers l'employe ($EMP_IP)" as10_r_acc_ent \
  "ip route replace 10.10.10.0/24 via 120.0.164.2; ! ping -c2 -W2 $EMP_IP; r=\$?; ip route del 10.10.10.0/24; exit \$r"
test_cmd "le pare-feu de ent10_r bloque le TCP vers l'employe ($EMP_IP) : DROP, pas de reponse" as10_r_acc_ent \
  "ip route replace 10.10.10.0/24 via 120.0.164.2; timeout 3 bash -c 'echo > /dev/tcp/$EMP_IP/22'; [ \$? -eq 124 ]; r=\$?; ip route del 10.10.10.0/24; exit \$r"
echo "== 5. DNS du FAI =="
test_cmd "le DNS du FAI refuse la recursion a l'AS 13" as13_pc "dig +time=2 +tries=1 @120.0.160.66 www.entreprise10.fr | grep -q 'status: REFUSED'"
echo
echo "Resultat : $OK OK, $KO KO"
[ $KO -eq 0 ]
