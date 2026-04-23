import json
import os
import psycopg2
from dotenv import load_dotenv

load_dotenv()

DATABASE_URL = os.getenv("DATABASE_URL")
if not DATABASE_URL:
    raise ValueError("DATABASE_URL not found in .env")

GEOJSON_PATH = "istanbul-districts.json"  # dosyanın safety-ingestion içindeki yolu

def main():
    with open(GEOJSON_PATH, "r", encoding="utf-8") as f:
        geojson = json.load(f)

    conn = psycopg2.connect(DATABASE_URL)
    cur = conn.cursor()

    inserted = 0

    for feature in geojson["features"]:
        name = feature.get("properties", {}).get("name")
        geometry = feature.get("geometry")

        if not name or not geometry:
            continue

        cur.execute("""
            insert into istanbul_districts (name, geometry)
            values (
                %s,
                ST_Multi(ST_SetSRID(ST_GeomFromGeoJSON(%s), 4326))
            )
            on conflict (name)
            do update set geometry = excluded.geometry;
        """, (name, json.dumps(geometry)))
        inserted += 1

    conn.commit()
    cur.close()
    conn.close()

    print(f"Districts loaded: {inserted}")

if __name__ == "__main__":
    main()