import requests
import psycopg2
from psycopg2.extras import Json
import os
import requests
import psycopg2
from psycopg2.extras import Json
from dotenv import load_dotenv

load_dotenv()

DATABASE_URL = os.getenv("DATABASE_URL")
if not DATABASE_URL:
    raise ValueError("DATABASE_URL not found. Set it in your environment or .env file.")

API_URL = "https://data.cityofnewyork.us/resource/5uac-w243.json?$limit=100"

def get_city_id(conn):
    with conn.cursor() as cur:
        cur.execute("SELECT id FROM supported_cities WHERE city_name = 'New York City'")
        row = cur.fetchone()
        if not row:
            raise Exception("New York City not found in supported_cities")
        return row[0]

def fetch_data():
    response = requests.get(API_URL, timeout=30)
    response.raise_for_status()
    return response.json()

def insert_data(conn, city_id, records):
    with conn.cursor() as cur:
        for r in records:
            try:
                lat_raw = r.get("latitude")
                lon_raw = r.get("longitude")

                if not lat_raw or not lon_raw:
                    continue

                lat = float(lat_raw)
                lon = float(lon_raw)

                cur.execute("""
                    INSERT INTO incidents_raw (city_id, raw_json)
                    VALUES (%s, %s)
                    RETURNING id
                """, (city_id, Json(r)))

                raw_id = cur.fetchone()[0]

                cur.execute("""
                    INSERT INTO incidents_normalized (
                        city_id,
                        source_record_id,
                        incident_time,
                        offense_category,
                        latitude,
                        longitude,
                        location,
                        raw_incident_id
                    )
                    VALUES (
                        %s,
                        %s,
                        %s,
                        %s,
                        %s,
                        %s,
                        ST_SetSRID(ST_MakePoint(%s, %s), 4326),
                        %s
                    )
                """, (
                    city_id,
                    r.get("cmplnt_num"),
                    r.get("cmplnt_fr_dt"),
                    r.get("ofns_desc"),
                    lat,
                    lon,
                    lon,
                    lat,
                    raw_id
                ))

            except Exception as e:
                print("Error:", e)

    conn.commit()

def main():
    conn = psycopg2.connect(DATABASE_URL)
    city_id = get_city_id(conn)
    data = fetch_data()
    insert_data(conn, city_id, data)
    conn.close()
    print("Done!")

if __name__ == "__main__":
    main()