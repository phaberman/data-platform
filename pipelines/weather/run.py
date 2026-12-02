import dlt

from pipelines.weather.source import daily_weather


def run():
    pipeline = dlt.pipeline(
        pipeline_name="weather",
        destination="postgres",
        dataset_name="raw_weather",
    )
    info = pipeline.run(daily_weather())
    print(info)


if __name__ == "__main__":
    run()
