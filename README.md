\# Projet Data Engineering — Pipeline PostgreSQL vers BigQuery avec Python et dbt

## 0. Démonstration du pipeline d'ingestion

Cette section présente les principales étapes de l'ingestion des données depuis PostgreSQL vers Google BigQuery.

### 0.1. Sources de données — PostgreSQL

La base PostgreSQL `ECOMMERCE_DB` contient sept tables métier utilisées comme sources du pipeline.

La capture ci-dessous présente les tables sources et leur structure.

![Sources de données PostgreSQL](screenshots/01_postgresql_source.png)

### 0.2. Ingestion des données avec Python

Le script Python assure l'extraction des données depuis PostgreSQL et leur chargement dans BigQuery.

L'ingestion est organisée par table et utilise un chargement par lots (*batch loading*) afin de faciliter le transfert des données.

Commande d'exécution :

```bash
python -m src.ingest
```

![Exécution du pipeline Python](screenshots/02_python_ingestion.png)

### 0.3. Zone Bronze — Google BigQuery

Les données extraites sont chargées dans le dataset `bronze` de BigQuery sous forme de tables brutes (`raw_*`).

Cette couche conserve les données issues des systèmes sources avant leur nettoyage et leur transformation avec dbt.

![Tables Bronze dans BigQuery](screenshots/03_bigquery_bronze.png)



\## 1\\. Présentation du projet



Ce projet consiste à concevoir et mettre en œuvre une plateforme analytique permettant de transformer des données opérationnelles issues d'une base PostgreSQL en données fiables, structurées et exploitables pour l'analyse décisionnelle.



L'objectif est de construire un pipeline Data Engineering de bout en bout, reposant sur une architecture \*\*Medallion (Bronze, Silver, Gold)\*\*, en utilisant Python pour l'ingestion, Google BigQuery pour le stockage analytique, dbt pour les transformations et les contrôles de qualité, et Looker Studio pour la visualisation.



Le projet met particulièrement l'accent sur la qualité des données, la traçabilité des anomalies, la cohérence des relations métier et la fiabilité des indicateurs produits.



Il est conçu sans Docker, avec un environnement Python local.



\### Objectifs principaux



\- Extraire les données depuis PostgreSQL.

\- Automatiser leur chargement dans BigQuery avec Python.

\- Mettre en place une architecture Medallion.

\- Nettoyer, normaliser et contrôler les données avec dbt.

\- Détecter et tracer les anomalies de qualité.

\- Construire un modèle dimensionnel adapté à l'analyse des ventes.

\- Produire des indicateurs métier fiables dans la couche Gold.

\- Exposer les données à travers des tableaux de bord Looker Studio.

\- Documenter et rendre le pipeline reproductible.



\---



\## 2\\. Architecture technique



\### Vue d'ensemble



``` mermaid

flowchart TD

&#x20;   A\["PostgreSQL<br/>Base opérationnelle ECOMMERCE"]

&#x20;   B\["Python<br/>Extraction et ingestion"]

&#x20;   C\["BigQuery BRONZE<br/>raw\_\*"]

&#x20;   D\["dbt - SILVER<br/>Nettoyage et validation"]

&#x20;   E\["Données acceptées<br/>stg\_\*\_deduplicated"]

&#x20;   F\["Données rejetées<br/>stg\_\*\_rejected"]

&#x20;   G\["Data Quality Audit<br/>Historique des anomalies"]

&#x20;   H\["SILVER Data Warehouse<br/>Dimensions et faits"]

&#x20;   I\["GOLD<br/>Indicateurs et Data Marts"]

&#x20;   J\["Looker Studio<br/>Tableaux de bord"]



&#x20;   A --> B --> C --> D

&#x20;   D --> E

&#x20;   D --> F

&#x20;   F --> G

&#x20;   E --> H --> I --> J

```



\### Architecture Medallion



| Couche | Responsabilité | Technologies |

| --- | --- | --- |

| Source | Données opérationnelles | PostgreSQL |

| Bronze | Conservation des données brutes | BigQuery |

| Silver | Nettoyage, validation, déduplication et qualité | dbt / BigQuery |

| Gold | Modèle analytique et indicateurs métier | dbt / BigQuery |

| BI | Restitution et analyse | Looker Studio |



\### Principes architecturaux



\- Séparation entre données brutes, données nettoyées et données analytiques.

\- Conservation des données sources pour assurer la traçabilité.

\- Séparation des données acceptées et des données rejetées.

\- Centralisation des règles de transformation dans dbt.

\- Contrôles de qualité automatisables et reproductibles.

\- Exposition aux outils BI uniquement des données validées.



\---



\## 3\\. Technologies utilisées



| Technologie | Utilisation |

| --- | --- |

| Python 3.11 | Extraction et ingestion des données |

| PostgreSQL | Base de données source |

| Google BigQuery | Entrepôt de données cloud |

| dbt Core | Transformation et modélisation analytique |

| dbt-bigquery | Connecteur dbt vers BigQuery |

| SQL | Nettoyage, validation et transformations |

| Looker Studio | Visualisation et reporting |

| Git / GitHub | Versionnement et documentation |

| PowerShell | Exécution des commandes sous Windows |



\### Environnement



Le projet est développé sous Windows avec un environnement virtuel Python.



\*\*Choix technique :\*\* le pipeline fonctionne sans Docker. Les dépendances sont isolées dans un environnement virtuel Python.



\---



\## 4\\. Source de données



La source est une base PostgreSQL nommée `ECOMMERCE\_DB`, contenant un schéma `ECOMMERCE`.



Sept tables métier sont utilisées :



| Table | Description |

| --- | --- |

| `category` | Catégories de produits |

| `sub\_category` | Sous-catégories de produits |

| `product` | Catalogue des produits |

| `customer` | Informations clients |

| `type\_customer` | Typologie des clients |

| `sale` | Informations relatives aux ventes |

| `detail\_sale` | Détail des produits vendus |



\### Volumétrie initiale chargée dans Bronze



Les premiers chargements BigQuery ont permis de transférer les volumes suivants :



| Table | Nombre de lignes |

| --- | ---: |

| CATEGORY | 5 |

| CUSTOMER | 122 815 |

| DETAIL\\\_SALE | 4 040 |

| PRODUCT | 26 593 |

| SALE | 3 535 |

| SUB\\\_CATEGORY | 126 |

| TYPE\\\_CUSTOMER | 28 |

| \*\*TOTAL\*\* | \*\*157 142\*\* |



Ces chiffres correspondent au premier état constaté dans BigQuery Bronze. Ils seront revérifiés lors de la validation finale des fichiers sources.



\---



\## 5\\. Couche BRONZE — Ingestion des données



La couche Bronze reçoit les données extraites depuis PostgreSQL.



Chaque table source est chargée dans BigQuery sous forme de table brute préfixée par `raw\_`.



| Table PostgreSQL | Table BigQuery |

| --- | --- |

| category | raw\\\_category |

| customer | raw\\\_customer |

| detail\\\_sale | raw\\\_detail\\\_sale |

| product | raw\\\_product |

| sale | raw\\\_sale |

| sub\\\_category | raw\\\_sub\\\_category |

| type\\\_customer | raw\\\_type\\\_customer |



\### Principes d'ingestion



\- Connexion à PostgreSQL depuis Python.

\- Extraction des données des tables sources.

\- Chargement dans BigQuery.

\- Conservation des valeurs sources sans correction métier dans Bronze.

\- Vérification des volumes chargés.

\- Gestion des paramètres de connexion à travers les variables d'environnement.

\- Authentification Google Cloud via un compte de service.



\### Contrôles attendus



\- Connexion à PostgreSQL.

\- Connexion à BigQuery.

\- Vérification du nombre de lignes extraites.

\- Vérification du nombre de lignes chargées.

\- Gestion des erreurs de connexion et de chargement.

\- Journalisation des opérations d'ingestion.



\*\*État :\*\* les sept tables sont déjà présentes dans Bronze et les premiers contrôles de volumétrie ont été effectués.



\---



\## 6\\. Couche SILVER — Nettoyage et qualité des données



La couche Silver constitue le cœur du traitement de qualité.



Les transformations sont développées avec dbt sous forme de modèles SQL.



Pour chaque table métier, deux modèles sont prévus :



\- `stg\_\*\_deduplicated` : lignes nettoyées et acceptées.

\- `stg\_\*\_rejected` : lignes rejetées avec les motifs associés.



\### 6.1 Nettoyage des données



Les transformations comprennent notamment :



\- Suppression des espaces superflus avec `TRIM`.

\- Conversion des chaînes vides en `NULL` avec `NULLIF`.

\- Normalisation des libellés.

\- Uniformisation des espaces multiples.

\- Conversion sécurisée des valeurs numériques.

\- Conversion des dates en types BigQuery appropriés.

\- Détection des doublons.

\- Vérification des relations entre les tables.



\### 6.2 Règles de qualité



| Table | Règles de validation |

| --- | --- |

| CATEGORY | Code et libellé obligatoires, unicité du code |

| SUB\\\_CATEGORY | Code, libellé et catégorie obligatoires, catégorie existante |

| TYPE\\\_CUSTOMER | Code et libellé obligatoires, unicité du code |

| CUSTOMER | Identifiant et attributs obligatoires, type client existant |

| PRODUCT | Code, libellé, prix valide et sous-catégorie existante |

| SALE | Identifiant, date valide et client existant |

| DETAIL\\\_SALE | Vente et produit existants, quantité et prix valides |



Les règles de déduplication sont appliquées en fonction des clés métier, après vérification du grain réel des données.



\### 6.3 Gestion des rejets



Une ligne rejetée doit conserver une explication exploitable.



Exemples de motifs :



\- Identifiant manquant.

\- Libellé manquant.

\- Valeur numérique invalide.

\- Prix nul ou négatif.

\- Date invalide.

\- Référence métier inexistante.

\- Clé métier dupliquée.



Les données rejetées ne sont pas supprimées de Bronze.



Elles restent accessibles dans les modèles Silver de rejet afin de permettre leur analyse et leur correction.



\### 6.4 Qualité et traçabilité des anomalies



L'architecture cible prévoit un dispositif de suivi des anomalies.



Deux objets sont prévus :



\*\*`audit\_data\_quality\_events`\*\*



Table physique append-only contenant l'historique des événements de qualité.



Exemples :



\- `DETECTED` : anomalie détectée.

\- `RESOLVED` : anomalie corrigée ou disparue du périmètre des rejets.



\*\*`audit\_data\_quality\_current`\*\*



Vue présentant l'état courant des anomalies, en s'appuyant sur le dernier événement connu pour chaque anomalie.



Cette architecture permet de conserver l'historique des problèmes, même après correction des données métier dans PostgreSQL.



\### 6.5 Processus de correction



Le processus cible est le suivant :



1\. dbt détecte les données non conformes.

2\. Les modèles `stg\_\*\_rejected` exposent les anomalies.

3\. Un script Python compare les rejets avec l'historique des anomalies.

4\. Les nouvelles anomalies sont enregistrées.

5\. Les corrections métier sont réalisées dans PostgreSQL par les utilisateurs habilités.

6\. Une nouvelle ingestion permet de récupérer les données corrigées.

7\. Les anomalies disparues des rejets sont enregistrées comme résolues.

8\. L'historique reste conservé.



Les corrections métier sont réalisées dans la source PostgreSQL, et non directement dans les tables brutes BigQuery.



\---



\## 7\\. Couche SILVER — Modèle dimensionnel



Après validation des données, une couche de modélisation analytique est construite.



Elle comprend les dimensions métier et la table de faits.



\### Dimensions prévues



| Dimension | Contenu |

| --- | --- |

| `dim\_date` | Calendrier et attributs temporels |

| `dim\_customer` | Informations clients |

| `dim\_product` | Catalogue des produits |

| `dim\_category` | Catégories |

| `dim\_sub\_category` | Sous-catégories |

| `dim\_type\_customer` | Typologie des clients |



\### Table de faits



\*\*`fact\_sales`\*\*



La table de faits représente les lignes de vente.



Le grain cible est une ligne par combinaison métier `SALE\_ID` + `CD\_PRODUCT`, sous réserve de validation de la granularité réelle des données sources.



Mesures prévues :



\- `QUANTITY\_SOLD`

\- `SALE\_PRICE`

\- `TOTAL\_SALE\_AMOUNT`



Clés substituts prévues :



\- `SK\_DATE`

\- `SK\_CUSTOMER`

\- `SK\_PRODUCT`



La table de faits doit être construite uniquement à partir de données valides et de dimensions cohérentes.



\### Historisation des dimensions



L'utilisation du SCD Type 2 sera étudiée pour les dimensions dont l'évolution historique présente un intérêt métier.



Les changements pourront être suivis à partir des états observés lors des chargements successifs.



La stratégie retenue devra tenir compte de la disponibilité des historiques sources et des capacités d'exécution BigQuery.



\---



\## 8\\. Couche GOLD — Data Marts et indicateurs métier



La couche Gold est destinée aux analyses métier et aux tableaux de bord.



Elle expose des modèles agrégés et documentés, construits à partir du modèle dimensionnel validé.



\### 8.1 Sales Performance



Indicateurs prévus :



\- Chiffre d'affaires total.

\- Nombre de ventes.

\- Quantités vendues.

\- Panier moyen.

\- Évolution du chiffre d'affaires.

\- Chiffre d'affaires par période.

\- Performance par catégorie.



\### 8.2 Product Performance



Indicateurs prévus :



\- Chiffre d'affaires par produit.

\- Quantité vendue par produit.

\- Produits les plus vendus.

\- Produits les plus rentables selon les mesures disponibles.

\- Performance par catégorie et sous-catégorie.



\### 8.3 Customer Analytics



Indicateurs prévus :



\- Nombre de clients actifs.

\- Chiffre d'affaires par client.

\- Quantités achetées par client.

\- Répartition par type de client.

\- Performance par pays et ville.

\- Identification des principaux clients.



\### 8.4 Data Quality Monitoring



Indicateurs prévus :



\- Nombre de lignes sources.

\- Nombre de lignes acceptées.

\- Nombre de lignes rejetées.

\- Taux de rejet.

\- Nombre d'anomalies actives.

\- Nombre d'anomalies résolues.

\- Répartition des anomalies par table et par motif.

\- Date du dernier chargement.



\### Exigences de qualité Gold



Avant publication :



\- Les clés primaires doivent être uniques et non NULL.

\- Les relations entre faits et dimensions doivent être valides.

\- Les mesures doivent respecter les règles métier.

\- Les agrégations doivent être réconciliées avec Silver.

\- Les modèles doivent être documentés.

\- Les tests dbt doivent être exécutés avec succès.



Aucun indicateur métier ne doit être présenté comme fiable sans validation de ses données sources et de sa formule de calcul.



\---



\## 9\\. Tests et contrôles avec dbt



dbt permet de contrôler automatiquement les données transformées.



\### Tests génériques



\- `not\_null`

\- `unique`

\- `relationships`

\- `accepted\_values`



\### Tests métier personnalisés



Exemples de contrôles à implémenter :



\- Prix produit strictement positif.

\- Quantité vendue strictement positive.

\- Montant total cohérent avec quantité et prix.

\- Absence de références orphelines.

\- Unicité du grain de la table de faits.

\- Cohérence des dates.

\- Absence de clés étrangères manquantes.



\### Commandes principales



Vérifier la configuration :



``` powershell

dbt debug --project-dir .\\dbt\_project --profiles-dir .\\dbt\_project

```



Analyser le projet :



``` powershell

dbt parse --project-dir .\\dbt\_project --profiles-dir .\\dbt\_project

```



Compiler les modèles :



``` powershell

dbt compile --project-dir .\\dbt\_project --profiles-dir .\\dbt\_project

```



Exécuter les transformations :



``` powershell

dbt run --project-dir .\\dbt\_project --profiles-dir .\\dbt\_project

```



Exécuter les tests :



``` powershell

dbt test --project-dir .\\dbt\_project --profiles-dir .\\dbt\_project

```



Générer la documentation :



``` powershell

dbt docs generate --project-dir .\\dbt\_project --profiles-dir .\\dbt\_project

```



\---



\## 10\\. Visualisation avec Looker Studio



La couche Gold sera exposée à Looker Studio afin de proposer une interface de suivi et d'analyse.



\### Dashboard 1 — Sales Overview



\- Chiffre d'affaires total.

\- Nombre de ventes.

\- Quantités vendues.

\- Panier moyen.

\- Évolution temporelle des ventes.

\- Répartition du chiffre d'affaires par catégorie.



\### Dashboard 2 — Product Performance



\- Classement des produits.

\- Performance par catégorie.

\- Performance par sous-catégorie.

\- Quantités vendues.

\- Chiffre d'affaires par produit.



\### Dashboard 3 — Customer Analytics



\- Répartition des clients.

\- Analyse du chiffre d'affaires par client.

\- Répartition par type de client.

\- Analyse géographique.

\- Principaux clients.



\### Dashboard 4 — Data Quality



\- Lignes acceptées et rejetées.

\- Taux de rejet par table.

\- Principaux motifs d'anomalies.

\- Anomalies actives et résolues.

\- Évolution de la qualité des données.



\---



\## 11\\. Organisation cible du projet



``` text

DataEngineering-postgres-bigquery/

│

├── credentials/

│   └── .gitkeep

│

├── dbt\_project/

│   ├── dbt\_project.yml

│   ├── profiles.yml.example

│   │

│   ├── models/

│   │   ├── sources.yml

│   │   ├── schema.yml

│   │   │

│   │   ├── bronze/

│   │   │   └── sources.yml

│   │   │

│   │   ├── silver\_staging/

│   │   │   ├── stg\_category\_deduplicated.sql

│   │   │   ├── stg\_category\_rejected.sql

│   │   │   ├── stg\_customer\_deduplicated.sql

│   │   │   ├── stg\_customer\_rejected.sql

│   │   │   ├── stg\_product\_deduplicated.sql

│   │   │   ├── stg\_product\_rejected.sql

│   │   │   ├── stg\_sale\_deduplicated.sql

│   │   │   ├── stg\_sale\_rejected.sql

│   │   │   └── ...

│   │   │

│   │   ├── silver\_quality/

│   │   │   └── audit\_data\_quality\_current.sql

│   │   │

│   │   ├── silver\_mart/

│   │   │   ├── dimensions/

│   │   │   └── facts/

│   │   │

│   │   └── gold/

│   │       ├── sales/

│   │       ├── products/

│   │       ├── customers/

│   │       └── data\_quality/

│   │

│   ├── macros/

│   │   └── generate\_schema\_name.sql

│   │

│   ├── tests/

│   │

│   └── snapshots/

│

├── ingestion/

│   ├── extract.py

│   ├── load\_bigquery.py

│   └── ...

│

├── scripts/

│   └── detect\_anomalies.py

│

├── docs/

│   ├── architecture.md

│   └── data\_dictionary.md

│

├── .env.example

├── .gitignore

├── requirements.txt

└── README.md

```



Cette arborescence représente l'organisation cible. Elle sera alignée sur les fichiers réellement présents dans le dépôt avant publication.



\---



\## 12\\. Installation et configuration



\### Prérequis



\- Python 3.11

\- PostgreSQL

\- Un projet Google Cloud

\- BigQuery activé

\- Un compte de service Google Cloud disposant des permissions nécessaires

\- Git



\### Cloner le projet



``` powershell

git clone <URL\_DU\_DEPOT>

cd DataEngineering-postgres-bigquery

```



\### Créer l'environnement virtuel



``` powershell

python -m venv .venv

.\\.venv\\Scripts\\Activate.ps1

```



\### Installer les dépendances



``` powershell

pip install -r requirements.txt

```



\### Configurer les variables d'environnement



Créer un fichier `.env` à partir de `.env.example`.



Exemple de structure :



``` env

POSTGRES\_HOST=localhost

POSTGRES\_PORT=5432

POSTGRES\_DB=ECOMMERCE\_DB

POSTGRES\_SCHEMA=ECOMMERCE

POSTGRES\_USER=your\_user

POSTGRES\_PASSWORD=your\_password



GCP\_PROJECT\_ID=your\_gcp\_project

BIGQUERY\_LOCATION=US

GOOGLE\_APPLICATION\_CREDENTIALS=credentials/gcp-service-account.json

```



Les valeurs réelles doivent être renseignées localement.



Placer le fichier JSON du compte de service dans le dossier `credentials/`.



\*\*Les identifiants et secrets ne doivent jamais être publiés sur GitHub.\*\*



\### Configuration dbt



Créer le fichier local `dbt\_project/profiles.yml` à partir de `profiles.yml.example`.



Renseigner le projet Google Cloud, le chemin du compte de service et la région BigQuery.



Le fichier local contenant les informations d'authentification ne doit pas être versionné.



\---



\## 13\\. Sécurité et bonnes pratiques



\- Utilisation de variables d'environnement pour les paramètres sensibles.

\- Exclusion du fichier `.env` du dépôt Git.

\- Exclusion des fichiers JSON de comptes de service.

\- Séparation des environnements et des configurations.

\- Principe du moindre privilège pour les comptes de service.

\- Conservation des données brutes.

\- Documentation des transformations.

\- Versionnement du code avec Git.

\- Traçabilité des anomalies et des chargements.



\---



\## 14\\. Limites techniques et choix d'implémentation



\### BigQuery Sandbox



Le développement initial est réalisé avec BigQuery Sandbox.



Certaines opérations de manipulation des données, notamment certaines instructions DML telles que `MERGE`, `UPDATE` et `DELETE`, peuvent être limitées dans cet environnement.



Pour le suivi des anomalies, l'architecture privilégie une table historique append-only et des opérations de chargement compatibles avec l'environnement utilisé.



Les fonctionnalités nécessitant des opérations DML devront être validées dans un environnement BigQuery adapté.



\### Historisation



La stratégie SCD Type 2 dépend de la disponibilité d'informations permettant d'identifier les changements dans les dimensions.



En l'absence de dates de modification fiables dans les sources, l'historique observé entre deux chargements ne représente pas nécessairement l'ensemble des changements intervenus.



Cette limite sera documentée dans le modèle analytique.



\### Qualité des données sources



Une donnée rejetée n'est pas nécessairement une donnée définitivement inutilisable.



Les règles métier doivent distinguer :



\- les erreurs techniques ;

\- les erreurs de saisie ;

\- les doublons réels ;

\- les répétitions légitimes liées à la granularité des transactions.



Les règles de déduplication et le grain de la table de faits seront confirmés à partir de l'analyse des fichiers sources.



\---



\## 15\\. État d'avancement du projet



Le projet est développé progressivement. Le tableau suivant distingue les éléments réalisés des éléments restant à finaliser.



| Composant | État |

| --- | --- |

| Base PostgreSQL source | Réalisé |

| Connexion Python / PostgreSQL | Réalisé |

| Connexion Python / BigQuery | Réalisé |

| Chargement des 7 tables Bronze | Réalisé |

| Vérification des volumes Bronze | Réalisé |

| Configuration dbt-bigquery | Réalisé |

| Sources dbt | Réalisé |

| Modèles Silver de nettoyage et rejet | Développés |

| Création des 14 vues Silver | Réalisé |

| Tests dbt initiaux | Configurés |

| Analyse approfondie des anomalies | En cours |

| Historique des événements de qualité | À finaliser |

| Dimensions analytiques | À construire |

| Table de faits | À construire après validation du grain |

| Modèles Gold | À construire |

| Tests de réconciliation Gold | À construire |

| Dashboards Looker Studio | À construire |

| Documentation finale et captures | À finaliser |



\---



\## 16\\. Plan de réalisation



\### Phase 1 — Ingestion



\- Stabiliser l'extraction PostgreSQL.

\- Automatiser les chargements BigQuery.

\- Vérifier les volumes.

\- Documenter la configuration.



\### Phase 2 — Qualité Silver



\- Analyser les anomalies des sept tables.

\- Confirmer les clés métier.

\- Valider les règles de déduplication.

\- Vérifier les relations entre les tables.

\- Finaliser les modèles acceptés et rejetés.

\- Mettre en place l'historique des anomalies.



\### Phase 3 — Modélisation analytique



\- Construire les dimensions.

\- Définir le grain de la table de faits.

\- Construire `fact\_sales`.

\- Ajouter les clés substituts.

\- Mettre en place l'historisation lorsque les sources le permettent.



\### Phase 4 — Gold



\- Construire les Data Marts.

\- Développer les indicateurs métier.

\- Ajouter les tests dbt.

\- Effectuer les réconciliations entre Silver et Gold.



\### Phase 5 — Business Intelligence



\- Connecter Looker Studio à Gold.

\- Construire les tableaux de bord.

\- Vérifier la cohérence des indicateurs.

\- Documenter les résultats.



\### Phase 6 — Publication GitHub



\- Finaliser le README.

\- Ajouter le diagramme d'architecture.

\- Ajouter les captures des dashboards.

\- Documenter les règles de qualité.

\- Vérifier la sécurité du dépôt.

\- Publier le projet.



\---



\## 17\\. Valeur ajoutée du projet



Ce projet illustre plusieurs compétences recherchées pour un poste de Data Engineer :



\*\*Ingestion et intégration\*\*



\- Extraction depuis une base relationnelle.

\- Développement de scripts Python.

\- Chargement dans un entrepôt cloud.



\*\*Data Warehousing\*\*



\- Architecture Medallion.

\- Séparation Bronze, Silver et Gold.

\- Modélisation dimensionnelle.

\- Construction de tables de faits et dimensions.



\*\*Data Quality\*\*



\- Détection des anomalies.

\- Déduplication selon les clés métier.

\- Contrôles de cohérence référentielle.

\- Traçabilité des anomalies.

\- Gestion du cycle de vie des corrections.



\*\*Analytics Engineering\*\*



\- Modèles SQL avec dbt.

\- Tests automatisés.

\- Documentation des modèles.

\- Préparation de données fiables pour la BI.



\*\*Business Intelligence\*\*



\- Conception d'indicateurs métier.

\- Data Marts analytiques.

\- Tableaux de bord Looker Studio.



\---



\## 18\\. Conclusion



Ce projet a pour ambition de démontrer la conception d'une chaîne Data Engineering complète, depuis une base PostgreSQL opérationnelle jusqu'à une plateforme analytique exploitable par les équipes métier.



Au-delà du simple transfert de données vers le cloud, l'enjeu principal est de garantir leur qualité, leur cohérence et leur traçabilité.



L'architecture mise en place vise à fournir des données fiables aux outils décisionnels, tout en conservant la possibilité d'identifier, d'expliquer et de suivre les anomalies rencontrées dans les systèmes sources.



\*\*Le résultat attendu est une plateforme analytique documentée, testée et reproductible, reposant sur Python, PostgreSQL, BigQuery, dbt et Looker Studio.\*\*



