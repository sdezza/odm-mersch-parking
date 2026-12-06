# Stationnement à Mersch

> Lors d'une réunion au ministère, des représentants de la commune de Mersch évoquent le stationnement :
> « La situation est intenable, les gens ne trouvent pas de place. » **Ont-ils raison ?**

La question est découpée en hypothèses testables avec des données ouvertes. Aucune donnée ouverte ne mesurant
l'occupation des parkings, une collecte automatique de l'occupation des P+R (API ouverte des CFL) complète l'analyse.

## Contenu

| Dossier | Rôle |
| --- | --- |
| [`notebooks/02_presentation.ipynb`](notebooks/02_presentation.ipynb) | **L'analyse** : démarche, hypothèses, graphiques, sources |
| [`notebooks/`](notebooks/) | Exploration préalable et test de connexion à la base |
| [`dags/`](dags/) | Collecte Airflow : un relevé de chaque P+R toutes les 5 minutes, mise en forme SQL |
| [`tests/`](tests/) | Tests de la collecte et du SQL, exécutés par la CI à chaque PR |
| [`docs/setup.md`](docs/setup.md) | Installation du serveur de collecte (Docker, Airflow, PostgreSQL) |

## Relancer l'analyse

Python 3.12, aucune licence payante.

```bash
git clone https://github.com/sdezza/odm-mersch-parking
cd odm-mersch-parking
python3 -m venv .venv
.venv/bin/pip install -r requirements-analysis.txt
.venv/bin/jupyter lab notebooks/02_presentation.ipynb
```

Les données ouvertes sont téléchargées au premier lancement dans `data/` (ignoré par git, environ 1 Go pour les
comptages routiers). La partie P+R lit la base de collecte : voir [`notebooks/README.md`](notebooks/README.md)
pour la connexion et [`docs/setup.md`](docs/setup.md) pour monter sa propre collecte.

## Données

Toutes librement réutilisables :

- **data.public.lu** : population par localité et pyramide d'âge (RNPP), permis de conduire, parc de véhicules par
  localité, utilisation du sol pour les transports 2022, comptages routiers permanents (PCH), horaires des
  transports publics (GTFS)
- **geoportail.lu** : surfaces de transport, filtrées par commune
- **CFL** : API ouverte d'occupation des P+R
