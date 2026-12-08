
import os
import re
import json
import uuid
import logging
from pathlib import Path
from datetime import datetime, timezone

import pandas as pd
from sqlalchemy import create_engine, URL, text
from google.cloud import bigquery
from google.api_core.exceptions import NotFound

from src.config import get_config, ROOT


LOG = logging.getLogger("ingest")

IDENT = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


def qid(name):
    """Protège les identifiants PostgreSQL."""
    if not IDENT.fullmatch(name):
        raise ValueError(f"Identifiant SQL invalide : {name}")
    return '"' + name + '"'


def pending_path():
    return ROOT / "state" / "pending_snapshot.json"


def save_pending(snapshot):
    path = pending_path()
    path.parent.mkdir(parents=True, exist_ok=True)

    tmp = path.with_suffix(".tmp")
    tmp.write_text(
        json.dumps(snapshot, indent=2),
        encoding="utf-8"
    )
    tmp.replace(path)


def get_or_create_snapshot():
    """
    Réutilise le même snapshot si une ingestion précédente
    a échoué. Cela permet de reprendre sans dupliquer les données.
    """
    path = pending_path()

    if path.exists():
        snapshot = json.loads(path.read_text(encoding="utf-8"))
        LOG.info("Reprise du snapshot : %s", snapshot["batch_id"])
        return snapshot

    snapshot = {
        "batch_id": uuid.uuid4().hex,
        "ingestion_timestamp": datetime.now(
            timezone.utc
        ).isoformat()
    }

    save_pending(snapshot)

    LOG.info("Nouveau snapshot : %s", snapshot["batch_id"])
    return snapshot


def pg_engine():
    """Connexion à PostgreSQL."""
    url = URL.create(
        "postgresql+psycopg2",
        username=os.environ["PG_USER"],
        password=os.environ["PG_PASSWORD"],
        host=os.getenv("PG_HOST", "127.0.0.1"),
        port=int(os.getenv("PG_PORT", 5432)),
        database=os.environ["PG_DATABASE"],
        query={
            "sslmode": os.getenv("PG_SSLMODE", "prefer")
        }
    )

    return create_engine(url, pool_pre_ping=True)


def get_bq_schema(columns):
    """Schéma BigQuery explicite : les données sources restent STRING."""
    fields = [
        bigquery.SchemaField(col, "STRING")
        for col in columns
    ]

    fields.extend([
        bigquery.SchemaField("_ingestion_timestamp", "TIMESTAMP"),
        bigquery.SchemaField("_source_system", "STRING"),
        bigquery.SchemaField("_source_table", "STRING"),
        bigquery.SchemaField("_batch_id", "STRING"),
    ])

    return fields


def ensure_dataset(client, cfg):
    dataset_id = (
        f"{cfg['project_id']}.{cfg['bronze_dataset']}"
    )

    dataset = bigquery.Dataset(dataset_id)
    dataset.location = cfg["location"]

    client.create_dataset(dataset, exists_ok=True)


def ensure_table(client, table_id, schema):
    """Crée la table si elle n'existe pas et vérifie son schéma."""
    try:
        existing = client.get_table(table_id)
    except NotFound:
        client.create_table(
            bigquery.Table(table_id, schema=schema)
        )
        LOG.info("Table créée : %s", table_id)
        return

    expected = [(f.name, f.field_type) for f in schema]
    actual = [(f.name, f.field_type) for f in existing.schema]

    if actual != expected:
        raise ValueError(
            f"Schéma BigQuery incompatible pour {table_id}. "
            f"Attendu : {expected}. Existant : {actual}"
        )



def ingest_one(cfg, spec, client, snapshot, engine):
    table = spec["source_table"]
    schema = cfg["source_schema"]
    columns = spec["columns"]

    for name in [table, schema, *columns]:
        qid(name)

    batch_id = snapshot["batch_id"]
    ingestion_timestamp = datetime.fromisoformat(
        snapshot["ingestion_timestamp"]
    )

    project = cfg["project_id"]
    dataset = cfg["bronze_dataset"]

    # Table physique qui conserve le snapshot.
    snapshot_table = (
        f"{project}.{dataset}._snapshot_{table}_{batch_id}"
    )

    # Table temporaire utilisée pendant l'extraction.
    work_table = (
        f"{project}.{dataset}._work_{table}_{batch_id}"
    )

    # Vue stable utilisée par dbt.
    destination = f"{project}.{dataset}.raw_{table}"

    bq_schema = get_bq_schema(columns)

    # Supprimer uniquement l'ancien espace de travail.
    client.delete_table(work_table, not_found_ok=True)

    select_columns = ", ".join(qid(c) for c in columns)

    sql = (
        f"SELECT {select_columns} "
        f"FROM {qid(schema)}.{qid(table)}"
    )

    chunk_size = int(cfg.get("chunk_size", 10000))
    loaded = 0
    first_chunk = True

    LOG.info("Extraction PostgreSQL : %s", table)

    try:
        with engine.connect() as conn:
            chunks = pd.read_sql_query(
                text(sql),
                conn,
                chunksize=chunk_size
            )

            for df in chunks:
                if df.empty:
                    continue

                df = df.copy()

                df["_ingestion_timestamp"] = ingestion_timestamp
                df["_source_system"] = "postgresql"
                df["_source_table"] = table
                df["_batch_id"] = batch_id

                job_config = bigquery.LoadJobConfig(
                    schema=bq_schema,
                    write_disposition=(
                        "WRITE_TRUNCATE"
                        if first_chunk
                        else "WRITE_APPEND"
                    )
                )

                job = client.load_table_from_dataframe(
                    df,
                    work_table,
                    job_config=job_config,
                    location=cfg["location"]
                )

                job.result()

                loaded += len(df)
                first_chunk = False

                LOG.info(
                    "%s : %s lignes extraites",
                    table,
                    loaded
                )

        if loaded > 0:
            # Copier le snapshot terminé vers sa table historique.
            copy_config = bigquery.CopyJobConfig(
                write_disposition="WRITE_TRUNCATE"
            )

            copy_job = client.copy_table(
                work_table,
                snapshot_table,
                job_config=copy_config,
                location=cfg["location"]
            )
            copy_job.result()

        else:
            # Gérer également les tables sources vides.
            client.delete_table(
                snapshot_table,
                not_found_ok=True
            )

            client.create_table(
                bigquery.Table(
                    snapshot_table,
                    schema=bq_schema
                )
            )

        # Publier une vue stable vers le dernier snapshot.
        view = bigquery.Table(destination)
        view.view_query = (
            f"SELECT * FROM `{snapshot_table}`"
        )
        view.view_use_legacy_sql = False

        try:
            current = client.get_table(destination)

            if current.table_type == "VIEW":
                current.view_query = view.view_query
                current.view_use_legacy_sql = False

                client.update_table(
                    current,
                    ["view_query", "view_use_legacy_sql"]
                )

            else:
                # Migration de la table vide créée par l'ancien script.
                client.delete_table(destination)

                client.create_table(view)

        except NotFound:
            client.create_table(view)

        LOG.info(
            "%s : %s lignes publiées dans %s",
            table,
            loaded,
            destination
        )

        return loaded

    finally:
        client.delete_table(
            work_table,
            not_found_ok=True
        )
   


def main():
    log_dir = ROOT / "logs"
    log_dir.mkdir(parents=True, exist_ok=True)

    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s %(levelname)s %(message)s",
        handlers=[
            logging.FileHandler(
                log_dir / "pipeline.log",
                encoding="utf-8"
            ),
            logging.StreamHandler()
        ],
        force=True
    )

    cfg = get_config()

    client = bigquery.Client(
        project=cfg["project_id"]
    )

    engine = None

    try:
        ensure_dataset(client, cfg)

        snapshot = get_or_create_snapshot()
        engine = pg_engine()

        total = 0

        for spec in cfg["tables"]:
            total += ingest_one(
                cfg,
                spec,
                client,
                snapshot,
                engine
            )

        # Le snapshot n'est clôturé qu'après les 7 tables.
        pending_path().unlink(missing_ok=True)

        LOG.info(
            "INGESTION TERMINEE : %s lignes. Snapshot : %s",
            total,
            snapshot["batch_id"]
        )

    except Exception:
        LOG.exception("ECHEC DE L'INGESTION")
        raise

    finally:
        if engine is not None:
            engine.dispose()

        client.close()


if __name__ == "__main__":
    main()
