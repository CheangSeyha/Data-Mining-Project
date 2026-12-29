#!/usr/bin/env python3
"""Evaluate and forecast next-day city PM2.5 from complete hourly-view days."""

from __future__ import annotations

import os
import sys
from collections import defaultdict
from datetime import date, timedelta

import psycopg
from sklearn.linear_model import LinearRegression
from sklearn.metrics import mean_absolute_error


def load_complete_days() -> dict[str, dict[date, float]]:
    connection_string = os.environ.get(
        "DATABASE_URL",
        "postgresql://air:air_local@127.0.0.1:5433/air_quality",
    )
    sql = """
SELECT city_name, full_date, AVG(pm2_5)::double precision AS avg_pm2_5
FROM mart.v_hourly_city
GROUP BY city_name, full_date
HAVING COUNT(DISTINCT hour) = 24
ORDER BY city_name, full_date
"""
    result: dict[str, dict[date, float]] = defaultdict(dict)
    with psycopg.connect(connection_string) as connection:
        with connection.cursor() as cursor:
            cursor.execute(sql)
            for city_name, full_date, average in cursor.fetchall():
                result[city_name][full_date] = average
    return dict(result)


def features_for_day(
    city_days: dict[date, float], target_date: date
) -> list[float] | None:
    previous_day = target_date - timedelta(days=1)
    if previous_day not in city_days:
        return None
    trailing_days = [
        city_days[previous_day - timedelta(days=offset)]
        for offset in range(7)
        if previous_day - timedelta(days=offset) in city_days
    ]
    return [city_days[previous_day], sum(trailing_days) / len(trailing_days)]


def main() -> int:
    try:
        city_days = load_complete_days()
    except psycopg.Error as exc:
        print(f"Could not read mart.v_hourly_city: {exc}", file=sys.stderr)
        return 1

    rows: list[tuple[str, date, list[float], float]] = []
    for city_name, values in city_days.items():
        for target_date, actual in values.items():
            features = features_for_day(values, target_date)
            if features is not None:
                rows.append((city_name, target_date, features, actual))

    if not rows:
        print(
            "No consecutive complete city-days are available; "
            "cannot evaluate a next-day forecast.",
            file=sys.stderr,
        )
        return 1

    target_dates = sorted({target_date for _, target_date, _, _ in rows})
    if len(target_dates) < 2:
        print(
            "At least two target dates with complete prior days are required "
            "for a date-based train/test split.",
            file=sys.stderr,
        )
        return 1

    split_index = max(1, int(len(target_dates) * 0.8))
    split_index = min(split_index, len(target_dates) - 1)
    test_start = target_dates[split_index]
    train_rows = [row for row in rows if row[1] < test_start]
    test_rows = [row for row in rows if row[1] >= test_start]
    model = LinearRegression()
    model.fit([row[2] for row in train_rows], [row[3] for row in train_rows])

    actual = [row[3] for row in test_rows]
    model_predictions = model.predict([row[2] for row in test_rows])
    baseline_predictions = [row[2][0] for row in test_rows]
    model_mae = mean_absolute_error(actual, model_predictions)
    baseline_mae = mean_absolute_error(actual, baseline_predictions)

    print(
        f"Date split: train before {test_start}; test from {test_start} "
        f"({len(train_rows)} train and {len(test_rows)} test city-days)"
    )
    print(f"Model MAE:    {model_mae:.3f} µg/m³")
    print(f"Baseline MAE: {baseline_mae:.3f} µg/m³")
    if model_mae < baseline_mae:
        print("The model beats the tomorrow = today baseline on this test split.")
    else:
        print("The model does not beat the tomorrow = today baseline on this test split.")

    forecast_model = LinearRegression()
    forecast_model.fit([row[2] for row in rows], [row[3] for row in rows])
    print("\nNext-day predictions (one row per city):")
    print("City | Forecast date | Predicted avg PM2.5 (µg/m³)")
    for city_name in sorted(city_days):
        values = city_days[city_name]
        if not values:
            continue
        last_complete_day = max(values)
        forecast_date = last_complete_day + timedelta(days=1)
        features = features_for_day(values, forecast_date)
        if features is None:
            continue
        prediction = float(forecast_model.predict([features])[0])
        print(f"{city_name} | {forecast_date} | {prediction:.2f}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
