import dagster as dg


@dg.asset
def hello_platform() -> None:
    """Test asset to confirm Dagster is wired up."""
    print("dagster is alive")


defs = dg.Definitions(assets=[hello_platform])
