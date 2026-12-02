import dlt
import requests

CITIES = {
    "shanghai": (31.2304, 121.4737),
    "atlanta": (33.7490, -84.3880),
}

DAILY_VARS = [
    "temperature_2m_max",
    "temperature_2m_min",
    "precipitation_sum",
    "wind_speed_10m_max",
    "relative_humidity_2m_mean",
    "weather_code",
]

URL = "https://api.open-meteo.com/v1/forecast"

@dlt.resource(
    name="daily_weather",
    write_disposition="merge",
    primary_key=["city", "date"],
)

def daily_weather(past_days: int = 7, forecast_days: int = 7):
    """One row per city per day, from Open-Meteo."""
    for city, (lat, lon) in CITIES.items():
        resp = requests.get(
            URL,
            params={
                "latitude": lat,
                "longitude": lon,
                "daily": ",".join(DAILY_VARS),
                "timezone": "auto",
                "past_days": past_days,
                "forecast_days": forecast_days,
            },
            timeout=30,
        )
        resp.raise_for_status()
        daily = resp.json()["daily"]
        for i, day in enumerate(daily["time"]):
            row = {"city": city, "latitude": lat, "longitude": lon, "date": day}
            for var in DAILY_VARS:
                row[var] = daily[var][i]
            yield row

@dlt.source(name="open_meteo")
def weather_source():
    """All Open-Meteo resources. Just daily weather for now."""
    return daily_weather
