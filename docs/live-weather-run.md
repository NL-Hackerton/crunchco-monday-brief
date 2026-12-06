# Live weather run (Open-Meteo)

The humidity pipeline was run once against the real Open-Meteo forecast API on 2026-12-06 13:25 UTC,
with the same production and code as the default run; only the base URL of the Business Service changed
(`./setup.sh --live` sets `^CrunchCo.Config("weatherBaseUrl")="https://api.open-meteo.com"`).

| Item | Value |
|---|---|
| Request | `GET https://api.open-meteo.com/v1/forecast?latitude=40.264070&longitude=-76.795410&hourly=relative_humidity_2m,temperature_2m,precipitation&timezone=America%2FNew_York&start_date=2026-12-08&end_date=2026-12-16` (coordinates from SCO location `LOC-WARE-001`) |
| Hourly readings ingested | 216 (8 to 16 December), source `open-meteo` |
| Window used by the KPI | 11 to 13 December (72 hours after the snapshot date) |
| `CrunchCoHumidityPeak72h` | 96% RH (warning threshold 85%) |
| SCO issue | `HUMIDITY-LOC-WARE-001-20261211`, "High humidity forecast at the warehouse: peak 96% RH", 36 hours at or above 85% |

Switching back to the offline stand-in closed that issue as `noLongerValid` and raised the stand-in's
storm issue (`HUMIDITY-LOC-WARE-001-20261212`, peak 97%). A forecast run on another day will show other values.
