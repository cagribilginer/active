import os
import pandas as pd
import psycopg2
from dotenv import load_dotenv

load_dotenv()

DATABASE_URL = os.getenv("DATABASE_URL")
if not DATABASE_URL:
    raise ValueError("DATABASE_URL not found in .env")

TOPLANMA_MIKTARI_FILE = "mahalle_afet_toplanma_alanlari_miktari.csv"
KISI_BASI_FILE = "mahallelere_gore_kisi_basi_toplanma_alani.csv"


def clean_numeric(series):
    return (
        series.astype(str)
        .str.replace(".", "", regex=False)
        .str.replace(",", ".", regex=False)
        .str.strip()
        .replace("", None)
    )


def main():
    conn = psycopg2.connect(DATABASE_URL)
    cur = conn.cursor()

    # 1) Mahalle afet toplanma alanlari miktari
    df1 = pd.read_csv(TOPLANMA_MIKTARI_FILE, sep=";")
    df1.columns = [c.strip() for c in df1.columns]
    df1 = df1.rename(columns={
        "Mahalle": "mahalle",
        "Adet": "adet",
        "Toplanma_Alani_(m²)": "toplanma_alani_m2"
    })
    df1["mahalle"] = df1["mahalle"].astype(str).str.strip()
    df1["adet"] = pd.to_numeric(clean_numeric(df1["adet"]), errors="coerce").fillna(0).astype(int)
    df1["toplanma_alani_m2"] = pd.to_numeric(clean_numeric(df1["toplanma_alani_m2"]), errors="coerce")

    for _, row in df1.iterrows():
        cur.execute("""
            insert into kadikoy_toplanma_alani_miktari_raw (
                mahalle, adet, toplanma_alani_m2
            )
            values (%s, %s, %s)
            on conflict (mahalle)
            do update set
                adet = excluded.adet,
                toplanma_alani_m2 = excluded.toplanma_alani_m2;
        """, (
            row["mahalle"],
            int(row["adet"]),
            None if pd.isna(row["toplanma_alani_m2"]) else float(row["toplanma_alani_m2"])
        ))

    # 2) Mahallelere gore kisi basi toplanma alani
    df2 = pd.read_csv(KISI_BASI_FILE, sep=";")
    df2.columns = [c.strip() for c in df2.columns]
    df2 = df2.rename(columns={
        "Mahalle": "mahalle",
        "Toplanma_Alani_(m²)": "toplanma_alani_m2",
        "Nufus_(2022)": "nufus_2022",
        "Kisi_Basina_Dusen_(m²)": "kisi_basi_dusen_m2"
    })
    df2["mahalle"] = df2["mahalle"].astype(str).str.strip()
    df2["toplanma_alani_m2"] = pd.to_numeric(clean_numeric(df2["toplanma_alani_m2"]), errors="coerce")
    df2["nufus_2022"] = pd.to_numeric(clean_numeric(df2["nufus_2022"]), errors="coerce")
    df2["kisi_basi_dusen_m2"] = pd.to_numeric(clean_numeric(df2["kisi_basi_dusen_m2"]), errors="coerce")

    for _, row in df2.iterrows():
        cur.execute("""
            insert into kadikoy_kisi_basi_toplanma_raw (
                mahalle, toplanma_alani_m2, nufus_2022, kisi_basi_dusen_m2
            )
            values (%s, %s, %s, %s)
            on conflict (mahalle)
            do update set
                toplanma_alani_m2 = excluded.toplanma_alani_m2,
                nufus_2022 = excluded.nufus_2022,
                kisi_basi_dusen_m2 = excluded.kisi_basi_dusen_m2;
        """, (
            row["mahalle"],
            None if pd.isna(row["toplanma_alani_m2"]) else float(row["toplanma_alani_m2"]),
            None if pd.isna(row["nufus_2022"]) else float(row["nufus_2022"]),
            None if pd.isna(row["kisi_basi_dusen_m2"]) else float(row["kisi_basi_dusen_m2"])
        ))

    conn.commit()
    cur.close()
    conn.close()

    print("Kadikoy CSVs loaded successfully.")


if __name__ == "__main__":
    main()