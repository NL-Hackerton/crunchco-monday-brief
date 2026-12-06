#!/usr/bin/env bash
# CrunchCo Monday Morning Brief - one-step setup.
#   ./setup.sh             start SCO Community Edition + web gateway + weather stand-in, install the app
#   ./setup.sh --live      same, but ingest real weather from https://api.open-meteo.com
#   ./setup.sh --down      stop and remove the containers
# Needs: Docker with Compose v2 (Docker Desktop on macOS/Windows, Docker Engine on Linux), git, curl.
# No sudo is needed when your user can run `docker` (Linux: member of the docker group).
# Ports: CRUNCHCO_WEB_PORT (default 52773) and CRUNCHCO_WEATHER_PORT (default 8090), both bound to 127.0.0.1.
set -euo pipefail
cd "$(dirname "$0")"

WEATHER_URL="http://weather:8080"
case "${1:-}" in
  --down) docker compose down -v; exit 0 ;;
  --live) WEATHER_URL="https://api.open-meteo.com" ;;
  "") ;;
  *) echo "usage: ./setup.sh [--live|--down]"; exit 2 ;;
esac

command -v docker >/dev/null || { echo "Docker is required: https://docs.docker.com/get-docker/"; exit 1; }
docker compose version >/dev/null 2>&1 || { echo "Docker Compose v2 is required (docker compose ...)."; exit 1; }

iris() { docker compose exec -T sco iris session IRIS -U "$1"; }
mkdir -p .data

echo "== 1/4 Starting containers (first run pulls ~2 GB of images)"
docker compose up -d

echo "== 2/4 Waiting for Supply Chain Orchestrator"
ready=""
for i in $(seq 1 120); do
  if printf 'write "READY",!\nhalt\n' | iris SC 2>/dev/null | grep -q READY; then ready=1; break; fi
  sleep 2
done
[ -n "$ready" ] || { echo "SCO did not accept logins within 4 minutes; see: docker compose logs sco"; exit 1; }
# The image ships with expired default passwords; unexpire the two accounts the
# demo uses (SuperUser for the portal and SCO APIs, CSPSystem for the Web Gateway).
printf 'for u="SuperUser","CSPSystem" { do ##class(Security.Users).UnExpireUserPasswords(u) }\nhalt\n' | iris %SYS >/dev/null

echo "== 3/4 Compiling the CrunchCo classes into namespace SC"
printf 'set sc=$system.OBJ.LoadDir("/home/irisowner/crunchco/src","ck-d",.err,1) write "COMPILE ",$select(sc:"OK",1:"ERROR "_$system.Status.GetErrorText(sc)),!\nhalt\n' | iris SC | grep COMPILE | tee .data/compile.log
grep -q "COMPILE OK" .data/compile.log || { echo "Compilation failed; see the line above."; exit 1; }

echo "== 4/4 Installing (downloads the contest dataset, builds cubes, KPIs, issues, humidity pipeline, dashboard)"
printf 'set sc=##class(CrunchCo.Setup.Installer).Run("","%s")\nhalt\n' "$WEATHER_URL" | iris SC | tee .data/install.log | grep -E "CHECK|ERROR|FAILED" || true

if grep -q "CHECK: OK" .data/install.log; then
  cat <<EOF

Done. Open:
  Monday Morning Brief   http://localhost:${CRUNCHCO_WEB_PORT:-52773}/crunchco/index.html
  Next-lot API           http://localhost:${CRUNCHCO_WEB_PORT:-52773}/crunchco/api/lots/next?item=PART003
  IRIS BI dashboard      http://localhost:${CRUNCHCO_WEB_PORT:-52773}/csp/sc/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=CrunchCo/Warehouse%20Monday%20Morning.dashboard
  SCO KPI API            http://localhost:${CRUNCHCO_WEB_PORT:-52773}/api/SC/scbi/v1/kpi/values/CrunchCoSupplierOnTime   (superuser / SYS)
  Management Portal      http://localhost:${CRUNCHCO_WEB_PORT:-52773}/csp/sys/%25CSP.Portal.Home.zen?\$NAMESPACE=SC   (superuser / SYS)
EOF
else
  echo "Setup did not finish; see app/.data/install.log"
  exit 1
fi
