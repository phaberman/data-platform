import dagster as dg
from dagster_dbt import DbtCliResource
from dagster_dlt import DagsterDltResource

from pipelines.dbt_models.assets import weather_dbt_assets
from pipelines.dbt_models.project import dbt_project
from pipelines.weather.assets import weather_dlt_assets


@dg.asset
def hello_platform() -> None:
    """Test asset to confirm Dagster is wired up."""
    print("dagster is alive")


defs = dg.Definitions(
    assets=[hello_platform, weather_dlt_assets, weather_dbt_assets],
    resources={
        "dlt_resource": DagsterDltResource(),
        "dbt_resource": DbtCliResource(project_dir=dbt_project),
    },
)
