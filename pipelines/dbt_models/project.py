import subprocess
from pathlib import Path

from dagster_dbt import DbtProject

DBT_PROJECT_DIR = Path("/opt/dagster/dbt")

# Regenerate target/manifest.json every time Dagster loads this code, so the
# asset graph always matches the dbt models on disk. DbtProject.prepare_if_dev()
# only does this under `dagster dev`, which these containers don't use.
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
