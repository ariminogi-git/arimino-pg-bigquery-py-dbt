# PostgreSQL local vers BigQuery — médaillon sans Docker

## Important avant exécution
Ce dépôt est un squelette opérationnel à adapter à votre schéma réel. Les tables `clients`, `produits`, `commandes` et leurs colonnes sont des exemples. Modifiez `config/tables.yml` et les modèles SQL dbt en fonction de vos noms/types réels. Chaque table doit posséder une clé primaire stable et une colonne `updated_at` mise à jour lors de chaque INSERT/UPDATE.

## Installation Windows
1. Installer Python 3.11/3.12, PostgreSQL et Git.
2. Copier le projet dans `C:\data_pipeline`.
3. PowerShell:
```powershell
cd C:\data_pipeline
py -3.11 -m venv .venv
.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
pip install -r requirements.txt
Copy-Item .env.example .env
notepad .env
```
4. Remplir `.env`. Ne jamais versionner `.env` ni la clé de service Google.

## Google Cloud
Activer BigQuery API, créer les datasets `bronze`, `silver`, `gold` dans une même région. Créer un compte de service et accorder les permissions BigQuery minimales (création/exécution de jobs et écriture/lecture des datasets). Protéger le JSON de clé. Configurer `GOOGLE_APPLICATION_CREDENTIALS` pour le compte Windows qui exécutera la tâche.

## Configuration dbt
Créer `%USERPROFILE%\.dbt\profiles.yml`:
```yaml
pg_bq_medallion:
  target: prod
  outputs:
    prod:
      type: bigquery
      method: service-account
      project: mon-projet-gcp
      dataset: silver
      keyfile: C:/secure/gcp-service-account.json
      location: EU
      threads: 4
      priority: interactive
```
Le projet `dbt_project.yml` utilise le profile `pg_bq_medallion`. Les valeurs project, keyfile et location doivent correspondre à `.env`. Le macro `generate_schema_name` force les datasets physiques `silver` et `gold` (sans préfixe automatique dbt). La source Bronze utilise `GCP_PROJECT_ID` avec une valeur de repli: remplacez cette valeur de repli par votre projet GCP si la variable n'est pas définie dans l'environnement Windows.

## Adapter les tables
Dans `config/tables.yml`, renseigner:
- `source_table`: table PostgreSQL;
- `primary_key`: clé primaire;
- `incremental_column`: timestamp de dernière modification;
- `columns`: colonnes réellement présentes, clé et timestamp inclus.
Les noms de tables/colonnes sont validés comme identifiants SQL simples. Les tables avec noms mixtes, espaces ou schémas spéciaux nécessitent une adaptation.

## Première exécution
```powershell
cd C:\data_pipeline
.venv\Scripts\Activate.ps1
python -m src.ingest
cd dbt_project
dbt debug --profiles-dir "$env:USERPROFILE\.dbt"
dbt build --profiles-dir "$env:USERPROFILE\.dbt"
```
La première exécution est un chargement complet. Vérifier les tables `bronze.raw_*`, puis les modèles Silver et Gold.

## Planification quotidienne
Modifier les chemins absolus dans `windows/run_pipeline.bat` et `windows/install_task.ps1` si nécessaire, puis:
```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
.\windows\install_task.ps1
```
Dans le Planificateur, choisir le compte d'exécution et tester «Exécuter». Vérifier l'historique et `logs/pipeline.log`.

## Architecture et fonctionnement
PostgreSQL -> Python (chunks de 50 000) -> BigQuery Bronze -> dbt Silver -> dbt Gold. Le watermark est stocké localement dans `state/watermarks.json`, avec recouvrement de 5 minutes. Les données Bronze sont appendées par version de batch et une relance du même batch est protégée par clé primaire + `_batch_id`. dbt reconstruit les vues Silver et tables Gold à chaque run.

## Limites et durcissement requis avant production
- Le watermark est local: sauvegarder le fichier et restreindre ses ACL.
- Les suppressions physiques PostgreSQL ne sont pas détectées. Prévoir soft-delete, CDC ou réconciliation de snapshots.
- La fenêtre de 5 minutes ne couvre pas des mises à jour rétrodatées plus anciennes; ajuster selon le SLA source.
- La table Bronze est créée automatiquement au premier lot à partir du schéma BigQuery de la table de staging.
- Le chargement utilise autodetect pour accélérer le POC; en production, déclarer les schémas BigQuery explicitement, notamment NUMERIC, TIMESTAMP, UUID, JSON et booléens.
- Le code est un modèle de départ: ajouter tests d'intégration, contrôle des volumes, réconciliation source/cible, alerting, partitionnement/clustering et stratégie de rétention.
- L'exécution par table avance le watermark après le chargement complet de cette table; une table peut réussir même si la suivante échoue. La relance quotidienne reprend à partir des watermarks validés.
