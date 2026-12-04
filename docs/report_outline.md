# Plan du livrable : « Le stationnement à Mersch est-il intenable ? »

Destinataire : un conseiller senior du MMTP qui prépare sa réponse à la commune.
Format visé : une note de 2 pages (réponse courte en tête) + 3 graphiques + le
code (ce dépôt). Budget de l'énoncé : 2 à 3 h, « bien cadré plutôt qu'exhaustif ».

Les chiffres entre crochets [ ] viennent de `analysis/output/key_figures.md`
et `context.md`, générés après la semaine de collecte (30/11 au 6/12/2026).
Les phrases marquées *(hypothèse)* sont à confirmer ou à retirer selon les données.

---

## 1. Réponse courte (5 lignes, à écrire en dernier)

Forme proposée :
> Sur le P+R de la gare (405 places), oui en semaine : il est saturé [x jours
> sur 5] dès [hh:mm] et le reste [x h]. Un navetteur qui arrive après [hh:mm]
> ne trouve pas de place. Le week-end et le soir, il est [vide à x %].
> Pour le stationnement en ville, aucune donnée ouverte ne permet de trancher.

Trois issues possibles, à choisir selon les données :
- **Saturé tôt chaque matin** : la commune a raison pour les usagers du train.
- **Plein seulement certains jours ou en fin de matinée** : tension réelle mais ponctuelle.
- **Jamais plein** : le ressenti vient d'ailleurs (centre-ville, voirie), pas du P+R.

## 2. Comment j'ai lu la question

- « Les gens ne trouvent pas de place » : qui, où, quand ? Les données ouvertes
  ne mesurent qu'un seul endroit : le P+R CFL de la gare. C'est aussi là où
  le ministère a la main (P+R, train), donc le plus utile pour sa réponse.
- La vraie question est sans doute derrière *(hypothèse)* : la commune demande
  plus de places (extension du P+R, parking) ou se plaint des navetteurs qui
  se garent en ville. La note doit donc dire **à quelle heure et pour qui** ça
  coince, pas seulement « oui ou non ».

## 3. Ce qui a été mesuré

- Occupation du P+R de Mersch et des autres P+R CFL toutes les 5 minutes,
  du [30/11 00:00] au [6/12 23:55] : [n] relevés.
- Pourquoi une collecte : l'API CFL (data.public.lu, « Liste des P+R CFL »)
  donne l'état en temps réel mais **aucun historique**. On a créé la donnée.
- Définitions : saturé = 95 % ou plus ([~20] places libres) ; plein = 0 place.

## 4. Résultats (3 graphiques)

1. **La journée type** (`01_mersch_average_day.png`) : remplissage le matin,
   heure de saturation, vidage le soir ; semaine vs week-end.
2. **Jour par jour** (`02_mersch_heatmap.png`) : la saturation est-elle
   systématique ou propre à certains jours ?
3. **Mersch vs les autres P+R CFL** (`03_pr_comparison.png`) : Mersch est-il
   un cas à part ou un problème général des P+R du réseau ?

Chiffres clés à citer : jours saturés [x/5], heure médiane de saturation
[hh:mm], heures saturé par jour [x h], places libres minimales [n].

## 5. Contexte (données suggérées par l'énoncé)

- Population de la commune : [10 947] habitants au 30/09/2026 (RNPP), dont
  [5 258] à Mersch-ville. Évolution sur plusieurs trimestres si le temps le permet.
- Voitures par habitant à Mersch vs pays (parc automobile par localité,
  dernière publication 06/2023, donc à dater dans la note).
- À dire clairement : ces chiffres donnent un ordre de grandeur de la demande
  locale, ils **ne mesurent pas** le stationnement.

## 6. Ce que ça implique pour la réponse à la commune

Selon les résultats *(pistes, pas des recommandations)* :
- Si saturé tôt : la demande de stationnement au P+R dépasse l'offre ; options à
  comparer = plus de places, rabattement en bus / vélo vers la gare,
  réservation ou priorité aux usagers du train, information en temps réel en amont.
- Si pas saturé : réorienter la discussion vers le stationnement en voirie et
  proposer une mesure (comptage, enquête) avant toute décision.

## 7. Limites (à mettre en clair, c'est ce qui rend la note crédible)

- **P+R seulement** : rien sur le stationnement en voirie, les parkings
  communaux ou privés, ni la rotation au centre.
- **Une semaine**, fin novembre / début décembre : pas de vacances scolaires,
  météo d'hiver, marchés de Noël possibles. Pas de saisonnalité.
- **On voit l'occupation, pas la demande refoulée** : un P+R plein ne dit pas
  combien de conducteurs sont repartis ni où ils se sont garés.
- Qualité de la source : l'API peut renvoyer des valeurs aberrantes ou avoir
  des trous ; relevés invalides signalés, trous > 15 min listés [n].
- Seuil de 95 % : convention, résultats aussi donnés à 100 %.

## 8. Avec plus de temps

- Prolonger la collecte (elle tourne déjà) pour couvrir des vacances scolaires.
- Données ouvertes à vérifier sur data.public.lu / geoportail.lu *(à vérifier)* :
  - « Utilisation du sol pour les transports 2022 » : surfaces de
    stationnement dans la commune (API features.geoportail.lu, collection 3417).
  - Comptages routiers automatiques (Ponts et Chaussées).
  - Fréquentation des gares CFL, pour relier saturation et voyageurs.
  - OpenStreetMap (licence ODbL) : inventaire des parkings publics du centre.
- Une enquête ou un comptage terrain en voirie, que la commune pourrait mener.

## 9. Reproductibilité

Tout est dans ce dépôt public : collecte Airflow, vues SQL, export CSV,
scripts Python. Données sous licences ouvertes (CC0 et « other-open » pour l'API CFL).
Voir `docs/analysis.md`.
