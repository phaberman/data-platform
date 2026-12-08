import os

import dagster as dg
import requests

from pipelines.weather.schedules import weather_daily_job

# Outside heartbeat: healthchecks.io expects a ping after each nightly run and
# emails if none arrives in time. That catches what email_on_run_failure can't:
# a run that never happens (daemon down, code failed to load, server off).
# The URL lives only in the VPS .env, because anyone with it can mark the check
# as up. os.environ[...] makes a missing value fail the code load loudly.
HEALTHCHECK_URL = os.environ["HEALTHCHECK_WEATHER_URL"]


@dg.run_status_sensor(
    run_status=dg.DagsterRunStatus.SUCCESS,
    name="weather_heartbeat",
    monitored_jobs=[weather_daily_job],
    default_status=dg.DefaultSensorStatus.RUNNING,
    description="Pings healthchecks.io each time weather_daily_job succeeds.",
)
def weather_heartbeat(context: dg.RunStatusSensorContext):
    response = requests.get(HEALTHCHECK_URL, timeout=10)
    response.raise_for_status()
