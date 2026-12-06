# Notebooks d'analyse

Exploration des données collectées par Airflow sur le VPS (`staging.pr_occupancy_mersch`).

| Notebook | Rôle |
| --- | --- |
| `00_connexion.ipynb` | Test de connexion : quelques lignes de Mersch |
| `01_exploration.ipynb` | Analyse exploratoire |
| `02_presentation.ipynb` | Analyse finale : une hypothèse par chapitre, données ouvertes et P+R |

## Installation (une fois)

```bash
cd ~/project/odm-mersch-parking
python3 -m venv .venv
.venv/bin/pip install -r requirements-analysis.txt
.venv/bin/python -m ipykernel install --user --name odm-mersch --display-name "Python (odm-mersch)"
.venv/bin/pre-commit install          # nbstripout + contrôle des secrets à chaque commit
```

`.env` à la racine du repo (ignoré par git, `chmod 600`) :

```
ODM_DB_PASSWORD=...   # même valeur que dans le .env du serveur
```

`~/.ssh/config` :

```
Host odm
    HostName srv2217233.hstgr.cloud
    User sam
    IdentityFile ~/.ssh/id_ed25519_odm
    IdentitiesOnly yes
    LocalForward 5432 127.0.0.1:5432
    ExitOnForwardFailure yes
```

## Lancer

```bash
ssh odm                      # terminal 1 : garder ouvert (tunnel Postgres sur localhost:5432)
source .venv/bin/activate    # terminal 2, à la racine du repo
jupyter lab
```

Choisir le kernel **Python (odm-mersch)**. Les notebooks lisent le mot de passe depuis `.env`
via `python-dotenv` : ne jamais l'écrire dans une cellule, le repo est public.

## Git

Travailler sur la branche `analysis`, puis PR vers `main`.
Les changements limités à `notebooks/` ne déclenchent pas le déploiement du VPS.
Les sorties des cellules sont retirées au commit (nbstripout) : relancer le notebook pour les revoir.
