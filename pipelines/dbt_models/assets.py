import dagster as dg
from dagster_dbt import DbtCliResource, dbt_assets

from pipelines.dbt_models.project import dbt_project


@dbt_assets(manifest=dbt_project.manifest_path)
def weather_dbt_assets(context: dg.AssetExecutionContext, dbt_resource: DbtCliResource):
    yield from dbt_resource.cli(["build"], context=context).stream()
