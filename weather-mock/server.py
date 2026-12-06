"""Offline stand-in for the Open-Meteo forecast API.

Serves the same JSON shape as https://api.open-meteo.com/v1/forecast for the
hourly variables CrunchCo uses, so reviewers can run the humidity pipeline
without internet access. The scenario is deterministic: dry cold air in early
December, a damp winter storm from 12 Dec 18:00 to 14 Dec 12:00 (local time),
then a drier spell. Any latitude/longitude is accepted.

Also serves /zones, the CrunchCo-built dataset of indoor sensor readings for
four warehouse zones (dock doors are the draftiest), derived from the same
outdoor series.
"""

import json
import math
from datetime import datetime, timedelta
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

STORM_START = datetime(2026, 12, 12, 18)
STORM_END = datetime(2026, 12, 14, 12)
SERIES_START = datetime(2026, 11, 20)
SERIES_END = datetime(2027, 1, 31, 23)

# Share of outdoor moisture that reaches each zone, and its baseline indoor RH.
ZONES = {
    "Z1-DOCK": {"name": "Dock doors (receiving)", "leak": 0.75, "base": 38.0},
    "Z2-BULK": {"name": "Bulk racking", "leak": 0.45, "base": 36.0},
    "Z3-PACK": {"name": "Basket packing line", "leak": 0.30, "base": 35.0},
    "Z4-COOL": {"name": "Chocolate cool room", "leak": 0.10, "base": 40.0},
}


def outdoor(ts: datetime) -> dict:
    """Deterministic outdoor weather for one hour."""
    hours = (ts - SERIES_START).total_seconds() / 3600.0
    daily = math.sin((ts.hour - 6) / 24.0 * 2 * math.pi)
    rh = 62.0 - 12.0 * daily + 6.0 * math.sin(hours / 53.0)
    temp = 1.0 + 4.0 * daily + 2.0 * math.sin(hours / 71.0)
    precip = 0.0
    if STORM_START <= ts <= STORM_END:
        span = (STORM_END - STORM_START).total_seconds()
        pos = (ts - STORM_START).total_seconds() / span
        rh = 86.0 + 11.0 * math.sin(pos * math.pi)
        temp = 2.5 + 1.5 * math.sin(pos * math.pi)
        precip = round(0.4 + 2.2 * math.sin(pos * math.pi), 1)
    return {
        "relative_humidity_2m": int(round(max(25.0, min(100.0, rh)))),
        "temperature_2m": round(temp, 1),
        "precipitation": precip,
    }


def hours_between(start: datetime, end: datetime):
    ts = start
    while ts <= end:
        yield ts
        ts += timedelta(hours=1)


def parse_window(query: dict) -> tuple[datetime, datetime]:
    start = query.get("start_date", ["2026-12-07"])[0]
    end = query.get("end_date", ["2026-12-20"])[0]
    s = max(datetime.fromisoformat(start), SERIES_START)
    e = min(datetime.fromisoformat(end) + timedelta(hours=23), SERIES_END)
    return s, e


def forecast(query: dict) -> dict:
    s, e = parse_window(query)
    wanted = query.get("hourly", ["relative_humidity_2m"])[0].split(",")
    times, cols = [], {k: [] for k in wanted}
    for ts in hours_between(s, e):
        times.append(ts.strftime("%Y-%m-%dT%H:%M"))
        row = outdoor(ts)
        for k in wanted:
            cols[k].append(row.get(k))
    units = {"time": "iso8601", "relative_humidity_2m": "%", "temperature_2m": "°C", "precipitation": "mm"}
    return {
        "latitude": float(query.get("latitude", ["40.26407"])[0]),
        "longitude": float(query.get("longitude", ["-76.79541"])[0]),
        "timezone": query.get("timezone", ["America/New_York"])[0],
        "generationtime_ms": 0.1,
        "utc_offset_seconds": -18000,
        "elevation": 110.0,
        "source": "crunchco-weather-mock",
        "hourly_units": {k: units.get(k, "") for k in ["time", *wanted]},
        "hourly": {"time": times, **cols},
    }


def zones(query: dict) -> dict:
    s, e = parse_window(query)
    rows = []
    for ts in hours_between(s, e):
        out = outdoor(ts)["relative_humidity_2m"]
        for zid, z in ZONES.items():
            rh = z["base"] + z["leak"] * max(0.0, out - 45.0)
            rows.append({"time": ts.strftime("%Y-%m-%dT%H:%M"), "zone": zid, "zoneName": z["name"],
                         "relative_humidity": round(rh, 1)})
    return {"source": "crunchco-zone-sensors", "readings": rows}


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):  # noqa: N802 (http.server API)
        url = urlparse(self.path)
        query = parse_qs(url.query)
        try:
            if url.path == "/v1/forecast":
                body = forecast(query)
            elif url.path == "/zones":
                body = zones(query)
            elif url.path == "/health":
                body = {"status": "ok"}
            else:
                self.send_error(404)
                return
        except ValueError as exc:
            self.send_response(400)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(json.dumps({"error": True, "reason": str(exc)}).encode())
            return
        data = json.dumps(body).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, fmt, *args):
        return


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
