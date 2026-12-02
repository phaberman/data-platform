import dagster as dg
import dlt
from dagster_dlt import DagsterDltResource, dlt_assets

from pipelines.weather.source import weather_source


@dlt_assets(
    dlt_source=weather_source(),
    dlt_pipeline=dlt.pipeline(
        pipeline_name="weather",
        destination="postgres",
        dataset_name="raw_weather",
    ),
    name="weather",
    group_name="weather",
)
def weather_dlt_assets(context: dg.AssetExecutionContext, dlt_resource: DagsterDltResource):
    yield from dlt_resource.run(context=context)
