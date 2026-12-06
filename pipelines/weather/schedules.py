import dagster as dg

weather_daily_job = dg.define_asset_job(
    name="weather_daily_job",
    selection=dg.AssetSelection.groups("weather"),
    description="Load Open-Meteo weather with dlt, then build and test the dbt models.",
)

# 03:30 New York time is 3.5 hours after Atlanta's day ends (Shanghai's ended
# earlier), so both cities' "yesterday" is complete. Using the New York time
# zone lets Dagster handle daylight saving time.
weather_daily_schedule = dg.ScheduleDefinition(
    name="weather_daily_schedule",
    job=weather_daily_job,
    cron_schedule="30 3 * * *",
    execution_timezone="America/New_York",
    default_status=dg.DefaultScheduleStatus.RUNNING,
)
