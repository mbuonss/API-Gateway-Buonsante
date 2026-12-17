import os
import socket
import time
import psycopg2
from fastapi import BackgroundTasks, FastAPI, HTTPException
from pydantic import BaseModel

# instance for FastAPI and get the hostname of the Docker container for logging
app = FastAPI(title="Space Debris Reader Service")
INSTANCE_ID = socket.gethostname()

def get_connection():
    return psycopg2.connect(
        host=os.getenv("DB_HOST", "db"),
        dbname=os.getenv("DB_NAME", "clouddb"),
        user=os.getenv("DB_USER", "clouduser"),
        password=os.getenv("DB_PASS", "cloudpass"),
    )

@app.get("/health")
def health():
    try:
        with get_connection() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT 1;")
        return {"status": "healthy", "service": "reader", "instance": INSTANCE_ID}
    except Exception as exc:
        raise HTTPException(status_code=503, detail=str(exc))

@app.get("/")
def list_sightings(risk_level: str | None = None):
    try:
        with get_connection() as conn:
            with conn.cursor() as cur:
                if risk_level:
                    cur.execute(
                        "SELECT id, object_code, orbit_sector, risk_level, detected_by, detected_at "
                        "FROM sightings "
                        "WHERE risk_level = %s "
                        "ORDER BY id DESC LIMIT 50;",
                        (risk_level.upper(),),
                    )
                else:
                    cur.execute(
                        "SELECT id, object_code, orbit_sector, risk_level, detected_by, detected_at "
                        "FROM sightings "
                        "ORDER BY id DESC LIMIT 50;"
                    )

                #fetches all rows from the query and gives them back as tuples to turn them into clean dictionaries
                rows = cur.fetchall()

        sightings = [
            {
                "id": row[0],
                "object_code": row[1],
                "orbit_sector": row[2],
                "risk_level": row[3],
                "detected_by": row[4],
                "created_at": row[5].isoformat(),
            }
            for row in rows
        ]
        return {
            "served_by": INSTANCE_ID,
            "count": len(sightings),
            "sightings": sightings,
        }
    except Exception as exc:
        raise HTTPException(status_code=500, detail=str(exc))


def _kill_process():
    time.sleep(0.2)
    os._exit(1)


@app.post("/api/crash")
#creating an action that starts right after the FastAPI response to client, in order to
#let it know which one of the 3 replicas has crashed
def simulate_crash(background_tasks: BackgroundTasks):
    background_tasks.add_task(_kill_process)
    return {
        "message": "Simulated crash triggered; Docker will restart this container.",
        "crashed_instance": INSTANCE_ID,
    }