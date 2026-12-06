import subprocess
from pathlib import Path

from dagster_dbt import DbtProject

DBT_PROJECT_DIR = Path("/opt/dagster/dbt")
MANIFEST_PATH = DBT_PROJECT_DIR / "target" / "manifest.json"

# A change to any of these means the manifest needs rebuilding.
WATCHED_FILES = ["dbt_project.yml", "profiles.yml", "packages.yml", "package-lock.yml"]
WATCHED_DIRS = ["models", "macros", "tests", "seeds", "snapshots"]


def manifest_is_stale() -> bool:
    """True if the manifest is missing or any dbt file is newer than it."""
    if not MANIFEST_PATH.exists():
        return True
    manifest_mtime = MANIFEST_PATH.stat().st_mtime
    paths = [DBT_PROJECT_DIR / name for name in WATCHED_FILES]
    for folder in WATCHED_DIRS:
        paths.extend((DBT_PROJECT_DIR / folder).rglob("*"))
    return any(p.is_file() and p.stat().st_mtime > manifest_mtime for p in paths)


# The Dagster daemon reloads this code every 60 seconds
# (RELOAD_WORKSPACE_INTERVAL in dagster/_daemon/controller.py), so only run
# `dbt parse` when the dbt project changed since the last manifest. A git pull
# updates the timestamps of changed files, which triggers a new parse.
# DbtProject.prepare_if_dev() only parses under `dagster dev`, which these
# containers don't use.
if manifest_is_stale():
    subprocess.run(
        [
            "dbt", "parse", "--quiet",
            "--project-dir", str(DBT_PROJECT_DIR),
            "--profiles-dir", str(DBT_PROJECT_DIR),
        ],
        check=True,
    )

dbt_project = DbtProject(
    project_dir=DBT_PROJECT_DIR,
    profiles_dir=DBT_PROJECT_DIR,
)
