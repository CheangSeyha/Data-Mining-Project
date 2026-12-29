#!/usr/bin/env python3
"""Create or update the air-quality Metabase dashboard using native SQL cards."""

from __future__ import annotations

import os
import sys
import time
from typing import Any

import requests


BASE_URL = os.environ.get("MB_URL", "http://127.0.0.1:3000").rstrip("/")
DASHBOARD_NAME = "Air Quality by City"
DATABASE_NAME = "Air quality"

FILTERS = (
    ("city", "City", "text", "string/="),
    ("start_date", "Start date", "date", "date/single"),
    ("end_date", "End date", "date", "date/single"),
)

CARD_SPECS: tuple[dict[str, Any], ...] = (
    {
        "name": "Average PM2.5 (µg/m³)",
        "display": "scalar",
        "sql": """
SELECT ROUND(AVG(pm2_5), 2) AS "Average PM2.5 (µg/m³)"
FROM mart.v_hourly_city
WHERE 1 = 1
[[ AND city_name = {{city}} ]]
[[ AND full_date >= {{start_date}} ]]
[[ AND full_date <= {{end_date}} ]]
""",
    },
    {
        "name": "Unhealthy city-hours (PM2.5 > 35 µg/m³)",
        "display": "scalar",
        "sql": """
SELECT COUNT(*) FILTER (WHERE pm2_5 > 35) AS "Unhealthy city-hours"
FROM mart.v_hourly_city
WHERE 1 = 1
[[ AND city_name = {{city}} ]]
[[ AND full_date >= {{start_date}} ]]
[[ AND full_date <= {{end_date}} ]]
""",
    },
    {
        "name": "Worst city by average PM2.5 (µg/m³)",
        "display": "scalar",
        "sql": """
SELECT COALESCE(
    (
        SELECT city_name || ' · ' || ROUND(AVG(pm2_5), 2)::text || ' µg/m³'
        FROM mart.v_hourly_city
        WHERE 1 = 1
        [[ AND city_name = {{city}} ]]
        [[ AND full_date >= {{start_date}} ]]
        [[ AND full_date <= {{end_date}} ]]
        GROUP BY city_name
        ORDER BY AVG(pm2_5) DESC, city_name
        LIMIT 1
    ),
    'No data'
) AS "Worst city by average PM2.5"
""",
    },
    {
        "name": "City ranking by average PM2.5 (µg/m³)",
        "display": "bar",
        "sql": """
SELECT city_name AS "City",
       ROUND(AVG(pm2_5), 2) AS "Average PM2.5 (µg/m³)"
FROM mart.v_hourly_city
WHERE 1 = 1
[[ AND city_name = {{city}} ]]
[[ AND full_date >= {{start_date}} ]]
[[ AND full_date <= {{end_date}} ]]
GROUP BY city_name
ORDER BY AVG(pm2_5) DESC, city_name
""",
        "visualization_settings": {
            "graph.dimensions": ["City"],
            "graph.metrics": ["Average PM2.5 (µg/m³)"],
        },
    },
    {
        "name": "Daily PM2.5 trend by city (µg/m³; complete days only)",
        "display": "line",
        "sql": """
WITH complete_days AS (
    SELECT city_name, full_date
    FROM mart.v_hourly_city
    WHERE 1 = 1
    [[ AND city_name = {{city}} ]]
    [[ AND full_date >= {{start_date}} ]]
    [[ AND full_date <= {{end_date}} ]]
    GROUP BY city_name, full_date
    HAVING COUNT(DISTINCT hour) = 24
)
SELECT d.full_date AS "Date",
       d.city_name AS "City",
       d.avg_pm2_5 AS "Average PM2.5 (µg/m³)"
FROM mart.v_daily_city AS d
JOIN complete_days AS c
  ON c.city_name = d.city_name
 AND c.full_date = d.full_date
ORDER BY d.full_date, d.city_name
""",
        "visualization_settings": {
            "graph.dimensions": ["Date", "City"],
            "graph.metrics": ["Average PM2.5 (µg/m³)"],
        },
    },
    {
        "name": "Average PM2.5 (µg/m³) and unhealthy hours (%) by hour",
        "display": "combo",
        "sql": """
SELECT hour AS "Hour",
       ROUND(AVG(pm2_5), 2) AS "Average PM2.5 (µg/m³)",
       ROUND(
           100.0 * COUNT(*) FILTER (WHERE pm2_5 > 35)
           / NULLIF(COUNT(*), 0),
           2
       ) AS "Unhealthy hours (%)"
FROM mart.v_hourly_city
WHERE 1 = 1
[[ AND city_name = {{city}} ]]
[[ AND full_date >= {{start_date}} ]]
[[ AND full_date <= {{end_date}} ]]
GROUP BY hour
ORDER BY hour
""",
        "visualization_settings": {
            "graph.dimensions": ["Hour"],
            "graph.metrics": [
                "Average PM2.5 (µg/m³)",
                "Unhealthy hours (%)",
            ],
        },
    },
    {
        "name": "Daily average PM2.5 (µg/m³) vs daily average wind speed (km/h)",
        "legacy_name": "PM2.5 (µg/m³) vs wind speed (km/h)",
        "display": "scatter",
        "sql": """
SELECT avg_wind_speed AS "Average wind speed (km/h)",
       avg_pm2_5 AS "Average PM2.5 (µg/m³)"
FROM mart.v_daily_city
WHERE avg_wind_speed IS NOT NULL
[[ AND city_name = {{city}} ]]
[[ AND full_date >= {{start_date}} ]]
[[ AND full_date <= {{end_date}} ]]
""",
        "visualization_settings": {
            "graph.dimensions": ["Average wind speed (km/h)"],
            "graph.metrics": ["Average PM2.5 (µg/m³)"],
        },
    },
    {
        "name": "Average PM2.5 (µg/m³) by rain status (0 mm vs >0 mm)",
        "display": "bar",
        "sql": """
WITH selected_days AS (
    SELECT city_name, full_date, total_rain
    FROM mart.v_daily_city
    WHERE 1 = 1
    [[ AND city_name = {{city}} ]]
    [[ AND full_date >= {{start_date}} ]]
    [[ AND full_date <= {{end_date}} ]]
)
SELECT CASE WHEN d.total_rain > 0 THEN 'Rainy (>0 mm)' ELSE 'Dry (0 mm)' END
           AS "Rain status",
       ROUND(AVG(h.pm2_5), 2) AS "Average PM2.5 (µg/m³)"
FROM selected_days AS d
JOIN mart.v_hourly_city AS h
  ON h.city_name = d.city_name
 AND h.full_date = d.full_date
GROUP BY CASE WHEN d.total_rain > 0 THEN 'Rainy (>0 mm)' ELSE 'Dry (0 mm)' END
ORDER BY "Rain status"
""",
        "visualization_settings": {
            "graph.dimensions": ["Rain status"],
            "graph.metrics": ["Average PM2.5 (µg/m³)"],
        },
    },
)


class Metabase:
    def __init__(self, base_url: str) -> None:
        self.base_url = base_url
        self.http = requests.Session()

    def request(
        self,
        method: str,
        path: str,
        *,
        body: dict[str, Any] | None = None,
        params: dict[str, Any] | None = None,
    ) -> Any:
        response = self.http.request(
            method,
            f"{self.base_url}/api{path}",
            json=body,
            params=params,
            timeout=60,
        )
        if not response.ok:
            raise RuntimeError(
                f"Metabase API {method} {path} failed "
                f"({response.status_code}): {response.text}"
            )
        if response.content:
            return response.json()
        return None

    def wait_until_ready(self) -> None:
        deadline = time.monotonic() + 300
        while time.monotonic() < deadline:
            try:
                response = self.http.get(
                    f"{self.base_url}/api/health", timeout=5
                )
                if response.ok:
                    return
            except requests.RequestException:
                pass
            time.sleep(3)
        raise RuntimeError(f"Metabase did not become ready at {self.base_url}")

    def login(self) -> None:
        email = os.environ.get("MB_EMAIL")
        password = os.environ.get("MB_PASSWORD")
        if not email or not password:
            raise RuntimeError(
                "Set MB_EMAIL and MB_PASSWORD in the environment before running."
            )

        properties = self.request("GET", "/session/properties")
        setup_token = properties.get("setup-token")
        if setup_token:
            self.request(
                "POST",
                "/setup",
                body={
                    "token": setup_token,
                    "user": {
                        "first_name": os.environ.get("MB_FIRST_NAME", "Dashboard"),
                        "last_name": os.environ.get("MB_LAST_NAME", "Admin"),
                        "email": email,
                        "password": password,
                    },
                    "prefs": {
                        "site_name": "Air Quality Dashboard",
                        "site_locale": "en",
                    },
                },
            )
            return

        self.request(
            "POST",
            "/session",
            body={"username": email, "password": password},
        )

    def database_id(self) -> int:
        response = self.request("GET", "/database")
        databases = response.get("data", response) if isinstance(response, dict) else response
        existing = next(
            (database for database in databases if database["name"] == DATABASE_NAME),
            None,
        )
        details = {
            "host": "db",
            "port": 5432,
            "dbname": "air_quality",
            "user": "air",
            "password": "air_local",
            "ssl": False,
            "tunnel": False,
            "schema-filters-type": "all",
        }
        if existing:
            database_id = existing["id"]
            self.request(
                "PUT",
                f"/database/{database_id}",
                body={
                    "name": DATABASE_NAME,
                    "engine": "postgres",
                    "details": details,
                    "is_full_sync": True,
                    "is_on_demand": False,
                },
            )
            self.request("POST", f"/database/{database_id}/sync_schema")
            return database_id

        database = self.request(
            "POST",
            "/database",
            body={
                "name": DATABASE_NAME,
                "engine": "postgres",
                "details": details,
                "is_full_sync": True,
                "is_on_demand": False,
            },
        )
        return database["id"]

    @staticmethod
    def template_tags() -> dict[str, dict[str, Any]]:
        tag_types = {tag_id: tag_type for tag_id, _, tag_type, _ in FILTERS}
        names = {tag_id: label for tag_id, label, _, _ in FILTERS}
        return {
            tag_id: {
                "id": tag_id,
                "name": tag_id,
                "display-name": names[tag_id],
                "type": tag_types[tag_id],
                "required": False,
            }
            for tag_id, _, _, _ in FILTERS
        }

    def upsert_cards(self, database_id: int) -> dict[str, int]:
        response = self.request("GET", "/card", params={"f": "all"})
        cards = response.get("data", response) if isinstance(response, dict) else response
        by_name = {card["name"]: card for card in cards}
        ids: dict[str, int] = {}
        for spec in CARD_SPECS:
            payload: dict[str, Any] = {
                "name": spec["name"],
                "description": (
                    "Built from mart.v_hourly_city and/or mart.v_daily_city. "
                    "City and date filters are controlled by the dashboard."
                ),
                "dataset_query": {
                    "type": "native",
                    "native": {
                        "query": spec["sql"].strip(),
                        "template-tags": self.template_tags(),
                    },
                    "database": database_id,
                },
                "display": spec["display"],
                "visualization_settings": spec.get("visualization_settings", {}),
            }
            existing = by_name.get(spec["name"]) or by_name.get(
                spec.get("legacy_name", "")
            )
            if existing:
                card = self.request(
                    "PUT", f"/card/{existing['id']}", body=payload
                )
            else:
                card = self.request("POST", "/card", body=payload)
            ids[spec["name"]] = card["id"]
        return ids

    def upsert_dashboard(self, card_ids: dict[str, int]) -> int:
        response = self.request("GET", "/dashboard", params={"f": "all"})
        dashboards = response.get("data", response) if isinstance(response, dict) else response
        existing = next(
            (dashboard for dashboard in dashboards
             if dashboard["name"] == DASHBOARD_NAME),
            None,
        )
        parameters = [
            {
                "id": tag_id,
                "name": label,
                "slug": tag_id,
                "type": parameter_type,
            }
            for tag_id, label, _, parameter_type in FILTERS
        ]
        description = (
            "Air-quality KPIs and charts for Cambodian and nearby cities. "
            "Daily trends include complete city-days only."
        )
        if existing:
            dashboard_id = existing["id"]
            dashboard = self.request("GET", f"/dashboard/{dashboard_id}")
        else:
            dashboard = self.request(
                "POST",
                "/dashboard",
                body={
                    "name": DASHBOARD_NAME,
                    "description": description,
                    "parameters": parameters,
                },
            )
            dashboard_id = dashboard["id"]
            dashboard = self.request("GET", f"/dashboard/{dashboard_id}")

        previous_dashcards = {
            dashcard.get("card_id"): dashcard
            for dashcard in dashboard.get("dashcards", [])
            if dashcard.get("card_id")
        }
        layouts: list[dict[str, Any]] = []
        positions = (
            (0, 3, 6, 3),
            (0, 9, 6, 3),
            (0, 15, 6, 3),
            (3, 3, 9, 6),
            (3, 12, 9, 6),
            (9, 3, 9, 6),
            (9, 12, 9, 6),
            (15, 3, 18, 6),
        )
        for index, (spec, (row, col, size_x, size_y)) in enumerate(
            zip(CARD_SPECS, positions, strict=True)
        ):
            card_id = card_ids[spec["name"]]
            prior = previous_dashcards.get(card_id, {})
            mappings = [
                {
                    "parameter_id": tag_id,
                    "card_id": card_id,
                    "target": ["variable", ["template-tag", tag_id]],
                }
                for tag_id, _, _, _ in FILTERS
            ]
            layouts.append(
                {
                    "id": prior.get("id", -(index + 1)),
                    "card_id": card_id,
                    "row": row,
                    "col": col,
                    "size_x": size_x,
                    "size_y": size_y,
                    "parameter_mappings": mappings,
                }
            )

        self.request(
            "PUT",
            f"/dashboard/{dashboard_id}",
            body={
                "name": DASHBOARD_NAME,
                "description": description,
                "parameters": parameters,
                "dashcards": layouts,
                "width": "full",
            },
        )
        return dashboard_id

    def check_cards(self, card_ids: dict[str, int]) -> None:
        for card_id in card_ids.values():
            self.request(
                "POST",
                f"/card/{card_id}/query",
                body={"parameters": [], "ignore_cache": True},
            )


def main() -> int:
    try:
        metabase = Metabase(BASE_URL)
        metabase.wait_until_ready()
        metabase.login()
        database_id = metabase.database_id()
        card_ids = metabase.upsert_cards(database_id)
        dashboard_id = metabase.upsert_dashboard(card_ids)
        metabase.check_cards(card_ids)
    except (requests.RequestException, RuntimeError, KeyError, TypeError) as exc:
        print(f"Dashboard build failed: {exc}", file=sys.stderr)
        return 1

    print(f"Created/updated {len(card_ids)} cards.")
    print(f"Dashboard: {BASE_URL}/dashboard/{dashboard_id}-air-quality-by-city")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
