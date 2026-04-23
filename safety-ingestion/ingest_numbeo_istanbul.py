import os
from datetime import datetime, timezone
from typing import Any, Dict, Optional

import psycopg2
import requests
from dotenv import load_dotenv


load_dotenv()

DB_HOST = os.getenv("SUPABASE_DB_HOST")
DB_NAME = os.getenv("SUPABASE_DB_NAME", "postgres")
DB_USER = os.getenv("SUPABASE_DB_USER", "postgres")
DB_PASSWORD = os.getenv("SUPABASE_DB_PASSWORD")
DB_PORT = os.getenv("SUPABASE_DB_PORT", "5432")

NUMBEO_API_KEY = os.getenv("NUMBEO_API_KEY")

BASE_URL = "https://www.numbeo.com"
CITIES_ENDPOINT = f"{BASE_URL}/api/cities"

# Not:
# Numbeo API dokümanında crime/safety verileri city bazlı dönebildiği için
# ingestion mantığımız city-level external signal kuruyor.
# Eğer hesabında farklı endpoint erişimi varsa CITY_CRIME_ENDPOINT'i ona göre değiştir.
CITY_CRIME_ENDPOINT = f"{BASE_URL}/api/city_crime"


def get_db_connection():
    return psycopg2.connect(
        host=DB_HOST,
        database=DB_NAME,
        user=DB_USER,
        password=DB_PASSWORD,
        port=DB_PORT,
    )


def get_istanbul_city_and_source_ids(conn) -> tuple[str, str]:
    with conn.cursor() as cur:
        cur.execute("""
            select sc.id, cs.id
            from supported_cities sc
            join city_sources cs on cs.city_id = sc.id
            where sc.city_name = 'Istanbul'
              and cs.source_type = 'external_signal'
            limit 1;
        """)
        row = cur.fetchone()
        if not row:
            raise RuntimeError("Istanbul city or external_signal source not found in DB.")
        city_id, source_id = row
        return str(city_id), str(source_id)


def fetch_numbeo_city_id() -> Dict[str, Any]:
    params = {"api_key": NUMBEO_API_KEY, "country": "Turkey"}
    response = requests.get(CITIES_ENDPOINT, params=params, timeout=30)
    response.raise_for_status()
    payload = response.json()

    for city in payload.get("cities", []):
        city_name = city.get("city", "").strip().lower()
        country_name = city.get("country", "").strip().lower()
        if city_name == "istanbul" and country_name == "turkey":
            return city

    raise RuntimeError("Istanbul not found in Numbeo /api/cities response.")


def fetch_numbeo_crime_data(city_id: int) -> Dict[str, Any]:
    """
    Eğer hesabındaki Numbeo planında endpoint adı farklıysa bunu değiştir.
    Bazı hesaplarda query/city/country ile çalışır, bazılarında city_id ile.
    """
    params = {
        "api_key": NUMBEO_API_KEY,
        "city_id": city_id,
    }
    response = requests.get(CITY_CRIME_ENDPOINT, params=params, timeout=30)
    response.raise_for_status()
    return response.json()


def extract_signal(payload: Dict[str, Any], key_candidates: list[str]) -> Optional[float]:
    for key in key_candidates:
        value = payload.get(key)
        if value is None:
            continue
        try:
            return float(value)
        except (TypeError, ValueError):
            continue
    return None


def upsert_external_signal(
    conn,
    *,
    city_id: str,
    source_id: str,
    area_name: str,
    area_type: str,
    signal_type: str,
    signal_value: float,
    latitude: float,
    longitude: float,
    confidence_weight: float,
):
    with conn.cursor() as cur:
        cur.execute("""
            insert into external_signals (
                city_id,
                source_id,
                area_name,
                area_type,
                signal_type,
                signal_value,
                latitude,
                longitude,
                geometry,
                confidence_weight,
                observed_at,
                is_test
            )
            values (
                %s,
                %s,
                %s,
                %s,
                %s,
                %s,
                %s,
                %s,
                ST_SetSRID(ST_MakePoint(%s, %s), 4326),
                %s,
                %s,
                false
            );
        """, (
            city_id,
            source_id,
            area_name,
            area_type,
            signal_type,
            signal_value,
            latitude,
            longitude,
            longitude,
            latitude,
            confidence_weight,
            datetime.now(timezone.utc),
        ))
    conn.commit()


def refresh_city_risk_scores(conn):
    with conn.cursor() as cur:
        cur.execute("""
            insert into city_risk_scores (
              city_id,
              area_name,
              area_type,
              risk_score,
              risk_level,
              official_component,
              external_component,
              latitude,
              longitude,
              geometry,
              updated_at
            )
            with official_scores as (
              select
                asi.city_id,
                asi.area_name,
                asi.area_type,
                avg(asi.indicator_value * coalesce(sw.weight, 1) * coalesce(asi.normalized_weight, 1)) as official_component,
                avg(asi.latitude) as latitude,
                avg(asi.longitude) as longitude,
                min(asi.geometry) as geometry
              from area_safety_indicators asi
              left join source_weights sw
                on sw.city_id = asi.city_id
               and sw.source_id = asi.source_id
               and sw.is_active = true
              group by asi.city_id, asi.area_name, asi.area_type
            ),
            external_scores as (
              select
                es.city_id,
                es.area_name,
                es.area_type,
                avg(es.signal_value * coalesce(sw.weight, 1) * coalesce(es.confidence_weight, 1)) as external_component
              from external_signals es
              left join source_weights sw
                on sw.city_id = es.city_id
               and sw.source_id = es.source_id
               and sw.is_active = true
              where coalesce(es.is_test, false) = false
              group by es.city_id, es.area_name, es.area_type
            ),
            merged as (
              select
                coalesce(o.city_id, e.city_id) as city_id,
                coalesce(o.area_name, e.area_name) as area_name,
                coalesce(o.area_type, e.area_type) as area_type,
                coalesce(o.official_component, 0) as official_component,
                coalesce(e.external_component, 0) as external_component,
                o.latitude as latitude,
                o.longitude as longitude,
                o.geometry as geometry
              from official_scores o
              full outer join external_scores e
                on o.city_id = e.city_id
               and o.area_name = e.area_name
               and o.area_type = e.area_type
            )
            select
              city_id,
              area_name,
              area_type,
              (official_component + external_component) as risk_score,
              case
                when (official_component + external_component) >= 0.60 then 'high'
                when (official_component + external_component) >= 0.35 then 'medium'
                else 'low'
              end as risk_level,
              official_component,
              external_component,
              latitude,
              longitude,
              geometry,
              now()
            from merged
            on conflict (city_id, area_name, area_type)
            do update set
              risk_score = excluded.risk_score,
              risk_level = excluded.risk_level,
              official_component = excluded.official_component,
              external_component = excluded.external_component,
              latitude = excluded.latitude,
              longitude = excluded.longitude,
              geometry = excluded.geometry,
              updated_at = now();
        """)
    conn.commit()


def project_to_risk_cells(conn):
    with conn.cursor() as cur:
        cur.execute("""
            insert into risk_cells (
              city_id,
              cell_key,
              incident_count,
              avg_severity,
              recent_count,
              risk_score,
              risk_level,
              center_lat,
              center_lon,
              source_mix,
              strategy_used,
              updated_at
            )
            select
              crs.city_id,
              crs.area_name as cell_key,
              0 as incident_count,
              0 as avg_severity,
              0 as recent_count,
              crs.risk_score,
              crs.risk_level,
              crs.latitude as center_lat,
              crs.longitude as center_lon,
              'official+external' as source_mix,
              'district_projection' as strategy_used,
              now()
            from city_risk_scores crs
            join supported_cities sc on sc.id = crs.city_id
            where sc.city_name = 'Istanbul'
            on conflict (city_id, cell_key)
            do update set
              risk_score = excluded.risk_score,
              risk_level = excluded.risk_level,
              center_lat = excluded.center_lat,
              center_lon = excluded.center_lon,
              source_mix = excluded.source_mix,
              strategy_used = excluded.strategy_used,
              updated_at = now();
        """)
    conn.commit()


def main():
    if not NUMBEO_API_KEY:
        raise RuntimeError("NUMBEO_API_KEY is missing in .env")

    conn = get_db_connection()

    try:
        city_id, source_id = get_istanbul_city_and_source_ids(conn)

        istanbul_city = fetch_numbeo_city_id()
        numbeo_city_id = int(istanbul_city["city_id"])
        latitude = float(istanbul_city["latitude"])
        longitude = float(istanbul_city["longitude"])

        crime_payload = fetch_numbeo_crime_data(numbeo_city_id)

        # Endpoint alan isimleri planına göre değişebilir.
        # Bu yüzden birkaç alternatif anahtar deniyoruz.
        crime_index = extract_signal(
            crime_payload,
            ["crime_index", "crimeIndex", "crime", "crime_index_current"]
        )
        safety_index = extract_signal(
            crime_payload,
            ["safety_index", "safetyIndex", "safety", "safety_index_current"]
        )

        if crime_index is not None:
            upsert_external_signal(
                conn,
                city_id=city_id,
                source_id=source_id,
                area_name="Istanbul",
                area_type="city",
                signal_type="crime_index",
                signal_value=crime_index / 100.0 if crime_index > 1 else crime_index,
                latitude=latitude,
                longitude=longitude,
                confidence_weight=0.40,
            )

        if safety_index is not None:
            upsert_external_signal(
                conn,
                city_id=city_id,
                source_id=source_id,
                area_name="Istanbul",
                area_type="city",
                signal_type="safety_index",
                signal_value=safety_index / 100.0 if safety_index > 1 else safety_index,
                latitude=latitude,
                longitude=longitude,
                confidence_weight=0.40,
            )

        refresh_city_risk_scores(conn)
        project_to_risk_cells(conn)

        print("Numbeo Istanbul ingestion complete.")

    finally:
        conn.close()


if __name__ == "__main__":
    main()