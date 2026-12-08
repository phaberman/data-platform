import dagster as dg
from dagster_dbt import DbtCliResource
from dagster_dlt import DagsterDltResource

from pipelines.alerts import email_on_run_failure
from pipelines.dbt_models.assets import weather_dbt_assets
from pipelines.dbt_models.project import dbt_project
from pipelines.weather.assets import weather_dlt_assets
from pipelines.weather.heartbeat import weather_heartbeat
from pipelines.weather.schedules import weather_daily_job, weather_daily_schedule


defs = dg.Definitions(
    assets=[weather_dlt_assets, weather_dbt_assets],
    jobs=[weather_daily_job],
    schedules=[weather_daily_schedule],
    sensors=[email_on_run_failure, weather_heartbeat],
    resources={
        "dlt_resource": DagsterDltResource(),
        "dbt_resource": DbtCliResource(project_dir=dbt_project),
    },
)
