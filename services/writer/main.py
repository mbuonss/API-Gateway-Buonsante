import os
import socket
import psycopg2
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

# instance for FastAPI and get the hostname of the Docker container for logging
app = FastAPI(title="Space Debris Writer Service")
INSTANCE_ID = socket.gethostname()


class SightingIn(BaseModel):
    object_code: str
    orbit_sector: str
    risk_level: str


def get_connection():
    return psycopg2.connect(
        host=os.getenv("DB_HOST", "db"),
        dbname=os.getenv("DB_NAME", "clouddb"),
        user=os.getenv("DB_USER", "clouduser"),
        password=os.getenv("DB_PASS", "cloudpass"),
    )


#in order to check if container is still working and ready
@app.get("/health")
def health():
    return {"status": "healthy", "service": "writer", "instance": INSTANCE_ID}

# opening connection to database and executing query to save records
@app.post("/", status_code=201)
def register_sighting(sighting: SightingIn):
    try:
        with get_connection() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "INSERT INTO sightings (object_code, orbit_sector, risk_level, detected_by) "
                    "VALUES (%s, %s, %s, %s) "
                    "RETURNING id, detected_at;",
                    (sighting.object_code, sighting.orbit_sector, sighting.risk_level, INSTANCE_ID),
                )
                row = cur.fetchone()
            conn.commit()
        return {
            "status": "registered",
            "written_by_instance": INSTANCE_ID,
            "id": row[0],
            "object_code": sighting.object_code,
            "orbit_sector": sighting.orbit_sector,
            "risk_level": sighting.risk_level,
            "created_at": row[1].isoformat(),
        }
    except Exception as exc:
        raise HTTPException(status_code=500, detail=str(exc))