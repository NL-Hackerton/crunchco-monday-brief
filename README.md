# CrunchCo Monday Morning Brief

> **TL;DR** — One screen that tells Sam, the CrunchCo warehouse manager, what to do on a December Monday morning: **which supplier to call**, **which lot to pack first**, **which late store orders can ship today and which wait for a component**, and **which part of the warehouse to check before the damp weather arrives**. The data is the contest snapshot of Friday 11 December 2026. Built on InterSystems **Supply Chain Orchestrator** (SCO Community Edition 2026.1-1.7.3): Analytics Cubes + Business KPIs for on-time delivery, expiring stock and late store orders; an IRIS REST API that returns the next shippable lot; a weather **Data Integration** pipeline that raises SCO **issues** when humidity is high; and an IRIS BI **dashboard**. `git clone` → `./setup.sh` → open `http://localhost:52773/crunchco/index.html`. No API keys, no sudo (if your user can run Docker), about 20 seconds after the images are pulled.

![Monday Morning Brief](docs/brief-top.png)

## Try it in two minutes

Requirements: Docker with Compose v2 (Docker Desktop on macOS or Windows, Docker Engine on Linux), `git`, `curl`, about 6 GB of free disk for the images, ports `52773` and `8090` free on localhost (the containers publish only to 127.0.0.1; if they are taken, run `CRUNCHCO_WEB_PORT=52780 CRUNCHCO_WEATHER_PORT=8091 ./setup.sh` and use that web port in the URLs below). Tested on macOS (Apple Silicon, arm64 image). The SCO image is multi-arch (amd64 and arm64). On Windows run the commands in a WSL2 shell. On Linux, `sudo` is only needed if your user is not in the `docker` group (then prefix `./setup.sh` with `sudo`).

```bash
git clone https://github.com/NL-Hackerton/crunchco-monday-brief.git
cd crunchco-monday-brief
./setup.sh
```

The last lines of the setup are one check per task, for example:

```text
CHECK ok   dataset: 1777 supply shipments, 39 BOM rows
CHECK ok   task1 supplier KPI: on-time 59.6% (994/1667 delivered shipments)
CHECK ok   task2 next lot: PART003 -> 111f92ef-a269-4ef6-8e60-475015b0d418 expires 2027-01-11 14:26:00, skipped 5
CHECK ok   task3 humidity: 216 hourly readings, peak 97% RH (warning at 85%), 1 open humidity issue(s)
CHECK ok   task4 dashboard: 6 KPIs, 83 open SCO issues, brief ready
CHECK: OK
```

Then open:

| What | URL | Login |
|---|---|---|
| Monday Morning Brief (the app) | http://localhost:52773/crunchco/index.html | none |
| Next-lot API | http://localhost:52773/crunchco/api/lots/next?item=PART003 | none |
| IRIS BI dashboard (Task 4) | http://localhost:52773/csp/sc/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=CrunchCo/Warehouse%20Monday%20Morning.dashboard | superuser / SYS |
| SCO KPI API (Task 1) | http://localhost:52773/api/SC/scbi/v1/kpi/values/CrunchCoSupplierOnTime?expandDimension=supplier | superuser / SYS |
| SCO issues (Tasks 1-3) | http://localhost:52773/api/SC/scdata/v1/issues | superuser / SYS |
| Humidity pipeline (production) | http://localhost:52773/csp/sc/EnsPortal.ProductionConfig.zen?PRODUCTION=SC.Core.BP.SCDefaultProduction | superuser / SYS |

Other commands:

```bash
./setup.sh --live    # ingest real weather for the warehouse from https://api.open-meteo.com instead of the offline stand-in
./setup.sh --down    # stop and remove the containers
docker compose exec -T sco iris session IRIS -U SC '##class(CrunchCo.Tests.LotsTest).Run()'   # unit tests of the lot rule
docker compose exec -T sco iris session IRIS -U SC '##class(CrunchCo.Tests.KPITest).Run()'    # KPI values, humidity issue, brief
```

## What Sam sees on Monday morning

The data is the contest snapshot of **Friday 11 December 2026**, which the organizers asked us to treat as "today". Every date rule uses that day (`asOf`), and it can be changed with `do ##class(CrunchCo.Config).Set("asOf","2026-12-14")` followed by `./setup.sh`.

1. **Today's decisions.** Plain sentences at the top: *Call Harvest Hollow Nut Co. first* (its overdue shipment carries the candy canes that 15 late store orders are waiting for), *Pack Gingerbread Cookies lot d205327a first* (the shippable lot with the least life left), *Pack 78 of 93 late store orders today* (the other 15 wait for candy canes), *Damp spell ahead: peak 97% RH* (walk the dock doors first, 77 humidity-sensitive lots in the building).
2. **Business KPIs** with SCO's own watching / warning thresholds.
3. **Who to call.** Supplier ranking (on-time rate, recent late rate, shipments on the road that are already late, lead-time p50/p90) and the list of late inbound shipments with their items. Each row has the SCO issue that the `CrunchCoInboundAtRisk` KPI raised for it; **Chased** closes that issue in SCO Issue Management with a note of what Sam did (`POST /crunchco/api/issues/{uid}/close`).
4. **What to pack first.** A lot finder (item, ship date, minimum shelf life) on top of the REST API, and a pick list with the next lot per item and the quantity that can no longer ship.
5. **Where to check.** The next 72 hours of humidity at the warehouse with the KPI thresholds, the open SCO humidity issue (with a **Checked** button that closes it), indoor peaks per warehouse zone, and the humidity-sensitive lots to pack before the damp spell.
6. **Late store orders: pack now or wait?** Every late order is exploded through the bill of materials (`SC.Data.BOM`); shippable stock (lots with 21+ days of life) is allocated to the oldest commitments first; each order that cannot be completed shows the missing component and the next inbound supply shipment that carries it. Below: late orders by store, revenue by gift basket, open SCO issues by KPI.

![Late store orders](docs/brief-orders.png)

![Humidity panel](docs/brief-humidity.png)

## How each task is built

| Task | SCO features | Where in the code | Check it |
|---|---|---|---|
| 1. Supplier performance KPI | Analytics Cube `CrunchCoSupplierDelivery` on `SC.Data.SupplyShipment` (outcome OnTime / Late / InTransit / InTransitLate by calendar day against the committed arrival); Business KPIs `CrunchCoSupplierOnTime` (percentage, by supplier) and `CrunchCoInboundAtRisk` (issue KPI: one SCO issue per in-transit shipment whose ETA is past the committed day) | `src/CrunchCo/Cube/SupplierDelivery.cls`, `src/CrunchCo/Setup/KPIs.cls`, `src/CrunchCo/Analytics/SupplierStats.cls` (Embedded Python) | `GET /api/SC/scbi/v1/kpi/values/CrunchCoSupplierOnTime?expandDimension=supplier` |
| 2. Next-expiring lot API | SCO inventory data (`SC.Data.ProductInventory`), IRIS REST (`%CSP.REST`), cube `CrunchCoLotExpiry` and issue KPI `CrunchCoLotsTooSoonToShip` | `src/CrunchCo/Lots.cls`, `src/CrunchCo/API/Dispatch.cls`, `src/CrunchCo/Tests/LotsTest.cls` | `GET /crunchco/api/lots/next?item=PART004&asOf=2026-12-11&minDays=21` (PART004 is the 21-day boundary case) |
| 3. Humidity alerts | Data Integration pipeline in SCO's production `SC.Core.BP.SCDefaultProduction`: Business Service `CrunchCo.Humidity.WeatherService` (polls an Open-Meteo compatible API for the coordinates of SCO location `LOC-WARE-001`) → BPL `CrunchCo.Humidity.IngestProcess` with DTL `CrunchCo.Humidity.ReadingDTL` (upsert per site and hour) → cube `CrunchCoWarehouseHumidity` → Business KPI `CrunchCoHumidityPeak72h` → `CrunchCo.Humidity.AlertProcess` raises or refreshes an SCO issue (Issue Management) when the KPI crosses its warning threshold | `src/CrunchCo/Humidity/*`, `weather-mock/server.py` | `POST /crunchco/api/humidity/refresh`, then `GET /api/SC/scdata/v1/issues?triggerObjectId=CrunchCoHumidityPeak72h` |
| Late store orders (all three problems together) | SCO data model: `SalesOrder`, `SalesOrderLine`, `BOM`, `ProductInventory`, `SupplyShipment(Line)`; KPI `CrunchCoLateSalesOrders` | `src/CrunchCo/Analytics/OrderBlockers.cls` (Embedded Python) | `GET /crunchco/api/brief` → `sales.lateOrders` |
| 4. Warehouse dashboard | IRIS BI dashboard `CrunchCo/Warehouse Monday Morning` (9 pivots: supplier on-time, inbound outcome, late inbound by supplier, quantity by expiry bucket, quantity that can no longer ship, late store orders, revenue by basket, humidity by day, open SCO issues), KPIs `CrunchCoExpiringInventoryPct`, `CrunchCoLateSalesOrders`, `CrunchCoRevenueByProduct`, and the Monday Morning Brief web page | `src/CrunchCo/Setup/Dashboard.cls`, `src/CrunchCo/Brief.cls`, `web/` | links above |

Rules worth knowing:

- **On time** means the shipment arrived on or before the committed arrival *day* (requested arrival when there is no commitment).
- **Next lot**: quantity > 0, and the expiration day is on or after `asOf + minDays` (default 21). A lot that expires exactly on day 21 still ships (`PART004` on 2027-01-01 is that boundary case and has a unit test). Among the lots that qualify, the earliest expiration wins. The response also lists every skipped lot with its reason (`expired` or `expires within 21 days`).
- **Late store order**: not fully shipped and its committed ship date is before `asOf`.
- **Humidity issue**: one open SCO issue per humid spell on the warehouse `Location`, raised when the peak hourly RH in the next 72 hours reaches the KPI's warning threshold (85%; watching at 75%). Its `issueData` carries the spell, the hours above threshold, the humidity-sensitive stock (cookies, chocolate, candy canes, popcorn, pretzels) and the indoor peaks per zone.
- **Supplier to call first**: the supplier whose inbound shipment carries the component that blocks the most late store orders; without such a blocker, the supplier with the most shipments on the road that are already late, then the worst late rate in the last 14 days.
- **Pack now or wait**: a late order can be packed today when shippable stock covers every component of its baskets (bill of materials quantity x ordered quantity), allocating to the oldest committed ship date first. Partial shipments are not netted, so the count of packable orders is conservative.

```mermaid
flowchart LR
  W[Weather API<br/>Open-Meteo or offline stand-in] --> BS[WeatherService<br/>Business Service]
  BS --> BP[IngestProcess<br/>BPL + DTL upsert]
  BP --> R[(CrunchCo.Data.WeatherReading)]
  R --> C[Cube CrunchCoWarehouseHumidity]
  C --> K[Business KPI<br/>CrunchCoHumidityPeak72h]
  K --> A[AlertProcess]
  A --> I[(SCO Issue<br/>Issue Management)]
  D[(SCO data model<br/>SC.Data.*)] --> C2[Cubes: SupplierDelivery,<br/>LotExpiry, SalesOrderHealth]
  C2 --> K2[Business KPIs + issue KPIs]
  K2 --> I
  K2 --> UI[Monday Morning Brief<br/>+ IRIS BI dashboard]
  I --> UI
  D --> API[REST /crunchco/api/lots/next]
  API --> UI
```

## Data

- The contest dataset is **not** stored in this repository. `setup.sh` downloads the 17 CSVs from a pinned commit (`90f15b9`) of the official [sc-developer-contest-setup](https://github.com/isc-chlangle/sc-developer-contest-setup) repository and loads them with SCO's own loader (`SC.Core.Util.DataLoader`). The contest `BOM.csv` has headers and `YES/NO` booleans that loader rejects; an Embedded Python step rewrites it first, so all 17 files load.
- **Own dataset** (`weather-mock/server.py`): an hourly outdoor weather series for the warehouse with a winter storm from 12 Dec 18:00 to 14 Dec 12:00, and indoor humidity readings for four warehouse zones (dock doors, bulk racking, packing line, chocolate cool room) derived from it. The container answers the same JSON as the Open-Meteo forecast API, so the pipeline runs offline and gives the same result for every reviewer. `./setup.sh --live` switches the Business Service to the real API (weather data by [Open-Meteo.com](https://open-meteo.com/), CC BY 4.0); the pipeline is the same, only the base URL changes. The stand-in is the default because the contest data is a snapshot of 11 December 2026: real weather for the week you run the setup would not line up with it, and a reviewer without internet access would get no data. With `--live` the humidity issue is raised only if the real forecast reaches the warning threshold; a recorded live run is in [docs/live-weather-run.md](docs/live-weather-run.md).

## Bonus Table

| Bonus | Points | Where |
|---|---|---|
| Build Your Own Dataset | 3 | `weather-mock/server.py`: hourly warehouse weather with a storm scenario, and indoor humidity readings for four warehouse zones, loaded into `CrunchCo.Data.WeatherReading` and `CrunchCo.Data.ZoneReading` and used by the humidity KPI, the SCO issue and the brief |
| Embedded Python | 3 | `src/CrunchCo/Analytics/OrderBlockers.cls`: BOM explosion of late store orders, stock allocation and the component each blocked order waits for; `src/CrunchCo/Analytics/SupplierStats.cls`: supplier lead time (median, p90), late rates and ranking; `PrepareBOM` rewrites the contest BOM file for the SCO loader |
| Docker Container Usage | 2 | `docker-compose.yml` (SCO Community Edition 2026.1-1.7.3, Web Gateway, weather stand-in) and `setup.sh` |
| Find a Bug in Supply Chain Orchestrator | 3 | [sco-bug-reports#33](https://github.com/intersystems-community/sco-bug-reports/issues/33) IPM cannot be installed on the SCO CE image; [sco-bug-reports#34](https://github.com/intersystems-community/sco-bug-reports/issues/34) IRIS BI pages of the SC namespace answer 403 because `/csp/sc` has analytics disabled (this app enables it during setup) |

## Project layout

```text
setup.sh                    one-step setup (compose up, unexpire passwords, compile, install, CHECK lines)
docker-compose.yml          SCO CE 2026.1-1.7.3 + Web Gateway + weather stand-in
src/CrunchCo/Config.cls     asOf, shelf-life and humidity thresholds (^CrunchCo.Config)
src/CrunchCo/Cube/          four Analytics Cubes and their source expressions
src/CrunchCo/Setup/         KPI definitions, production wiring, dashboard, installer
src/CrunchCo/Humidity/      weather Business Service, ingest BPL + DTL, alert process
src/CrunchCo/Lots.cls       next shippable lot rule
src/CrunchCo/API/           REST API (/crunchco/api)
src/CrunchCo/Brief.cls      the Monday Morning Brief document
web/                        the brief page (plain HTML, CSS, JS)
weather-mock/               offline Open-Meteo compatible weather + zone sensors
```

## Notes

- The web application `/crunchco` and `/crunchco/api` are unauthenticated so the demo opens without a login. This is a local development instance of SCO Community Edition; do not expose it to the internet as is.
- IPM: the package is not published to the IPM registry. IPM 0.9.2, 0.10.10 and 0.10.11 fail to install on the SCO Community Edition 2026.1-1.7.3 image (`Object open failed because 'Name' key value of 'zpm' was not found`), so `setup.sh` compiles the classes with `$system.OBJ.LoadDir` instead and the IPM bonus is not claimed.
- Closing an issue from the brief is final for that record: SCO's issue KPIs do not raise a new issue for a record whose issue was closed (reported as sco-bug-reports#9), and the humidity alert keeps a spell closed once Sam has closed it. Spells that SCO closed itself because they left the forecast window open again when they come back.
- On Linux the Web Gateway writes its runtime files to `webgateway/durable/` as root; `./setup.sh --down` removes the containers, and `sudo rm -rf webgateway/durable` cleans that folder if you delete the clone.
- Known SCO behaviours this app works around: percentage KPI values from the SCO API are rounded up, so the brief computes them from the raw numerator and denominator with one decimal; KPI descriptions are kept under 128 characters so issue KPIs raise issues.
- Built for the [InterSystems Programming Contest: Holiday Rush Supply Chain](https://community.intersystems.com/post/intersystems-programming-contest-holiday-rush-supply-chain). The Web Gateway configuration in `webgateway/` comes from [sco-community-setup-example](https://github.com/intersystems-community/sco-community-setup-example) (MIT). AI coding assistants were used during development; the problem framing (three decisions for one Monday morning), the date rules and the storm scenario are the author's choices and are documented above so they can be challenged.

## License

MIT
