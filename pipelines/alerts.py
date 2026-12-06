import os

import dagster as dg

# Emails ALERT_EMAIL_TO through Gmail (SMTP over SSL, port 465) whenever a run
# in this code location fails, including failed dbt tests. The three values
# live only in the VPS .env, which Dagster loads from the working directory.
# os.environ[...] (not .get) makes a missing value fail the code load loudly.
email_on_run_failure = dg.make_email_on_run_failure_sensor(
    name="email_on_run_failure",
    email_from=os.environ["ALERT_EMAIL_FROM"],
    email_password=os.environ["ALERT_EMAIL_PASSWORD"],
    email_to=[os.environ["ALERT_EMAIL_TO"]],
    webserver_base_url="http://localhost:13000",
    default_status=dg.DefaultSensorStatus.RUNNING,
)
