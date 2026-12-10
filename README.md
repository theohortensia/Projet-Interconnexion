# Projet Interconnexion – groupe R4 (AS 10)

Projet d'interconnexion de réseaux, ENSEEIHT 2A, 2026-2027. Émulation avec [Kathará](https://www.kathara.org/).

- [`docs/architecture.md`](docs/architecture.md) : architecture, plan d'adressage, choix techniques.
- [`lab-as10/`](lab-as10/) : le lab Kathará de l'AS 10 (lancement, vérification et démo dans son README).

```bash
cd lab-as10
kathara lstart --noterminals && sleep 30 && ./verif.sh
```
