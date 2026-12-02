import dagster as dg
from dagster_dlt import DagsterDltResource

from pipelines.weather.assets import weather_dlt_assets


@dg.asset
def hello_platform() -> None:
    """Test asset to confirm Dagster is wired up."""
    print("dagster is alive")


defs = dg.Definitions(
    assets=[hello_platform, weather_dlt_assets],
    resources={"dlt_resource": DagsterDltResource()},
)
