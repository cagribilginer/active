import requests
import psycopg2
from psycopg2.extras import Json

import os
import requests
import psycopg2
from dotenv import load_dotenv

load_dotenv()

DATABASE_URL = os.getenv("DATABASE_URL")
if not DATABASE_URL:
    raise ValueError("DATABASE_URL not found. Set it in your .env file.")

OVERPASS_URL = "https://overpass-api.de/api/interpreter"

query = """
[out:json][timeout:60];
rel["name"="İstanbul"]["boundary"="administrative"]["admin_level"="4"];
map_to_area->.searchArea;

(
  node["amenity"="bar"](area.searchArea);
  node["amenity"="nightclub"](area.searchArea);
  node["amenity"="police"](area.searchArea);
  node["amenity"="hospital"](area.searchArea);
  way["amenity"="bar"](area.searchArea);
  way["amenity"="nightclub"](area.searchArea);
  way["amenity"="police"](area.searchArea);
  way["amenity"="hospital"](area.searchArea);
);

out center;
"""

def get_db():
    return psycopg2.connect(DATABASE_URL)

def fetch_osm():
    response = requests.post(
        OVERPASS_URL,
        data={"data": query},
        headers={"Accept": "application/json", "User-Agent": "ACTIVE-Safety/1.0"},
        timeout=90
    )

    print("Status:", response.status_code)
    if response.status_code != 200:
        print("Response text:", response.text[:1000])

    response.raise_for_status()
    return response.json()

def main():
    conn = get_db()
    cur = conn.cursor()

    cur.execute("""
        select sc.id, cs.id
        from supported_cities sc
        join city_sources cs on cs.city_id = sc.id
        where sc.city_name = 'Istanbul'
          and cs.source_type = 'osm'
        limit 1;
    """)
    row = cur.fetchone()
    if not row:
        raise ValueError("No Istanbul + osm source found in city_sources.")

    city_id, source_id = row

    data = fetch_osm()

    inserted = 0

    for el in data.get("elements", []):
        tags = el.get("tags", {})

        lat = el.get("lat")
        lon = el.get("lon")

        if lat is None or lon is None:
            center = el.get("center")
            if center:
                lat = center.get("lat")
                lon = center.get("lon")

        if lat is None or lon is None:
            continue

        amenity = tags.get("amenity")

        if amenity in ["bar", "nightclub"]:
            signal = 0.7
        elif amenity == "police":
            signal = -0.5
        elif amenity == "hospital":
            signal = -0.3
        else:
            continue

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
                %s, %s, %s, %s, %s, %s, %s, %s,
                ST_SetSRID(ST_MakePoint(%s, %s), 4326),
                %s, now(), false
            );
        """, (
            city_id,
            source_id,
            "Istanbul",
            "city",
            amenity,
            signal,
            lat,
            lon,
            lon,
            lat,
            0.6,
        ))
        inserted += 1

    conn.commit()
    cur.close()
    conn.close()

    print(f"OSM data inserted! Rows: {inserted}")

if __name__ == "__main__":
    main()