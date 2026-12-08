from pathlib import Path
import os, yaml
from dotenv import load_dotenv
ROOT = Path(__file__).resolve().parents[1]
load_dotenv(ROOT / ".env")
def get_config():
    p = Path(os.getenv("PIPELINE_CONFIG", "config/tables.yml"))
    if not p.is_absolute(): p = ROOT / p
    cfg = yaml.safe_load(p.read_text(encoding="utf-8"))
    cfg["project_id"] = os.getenv("GCP_PROJECT_ID", cfg["project_id"])
    cfg["location"] = os.getenv("BQ_LOCATION", cfg.get("location", "EU"))
    return cfg
