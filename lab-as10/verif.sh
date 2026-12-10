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
test_cmd "l'AS 13 ne joint pas le PC (cache par le NAT)" as13_pc "! ping -c1 -W2 192.168.1.100"
echo "== 4. Entreprise 10, site principal =="
test_cmd "le poste employe a une adresse par DHCP"   ent10_pc1 "ip -4 addr show eth0 | grep -q 'inet 10.10.10.'"
test_cmd "le poste employe sort sur Internet (NAT)"  ent10_pc1 "ping -c2 -W2 120.0.208.10"
test_cmd "le poste employe ouvre l'intranet par son nom" ent10_pc1 "curl -s -m4 http://intranet.entreprise10.fr | grep -q 'entreprise 10'"
test_cmd "l'AS 13 ouvre le site web de la DMZ"       as13_pc "curl -s -m4 http://120.0.165.3 | grep -q 'entreprise 10'"
test_cmd "l'AS 13 ne joint pas les postes employes"  as13_pc "! ping -c1 -W2 10.10.10.100"
echo
echo "Resultat : $OK OK, $KO KO"
[ $KO -eq 0 ]
