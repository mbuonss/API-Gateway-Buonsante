import os
import socket
import psycopg2
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

# instance for FastAPI and get the hostname of the Docker container for logging
app = FastAPI(title="Writer Microservice")
INSTANCE_ID = socket.gethostname()


class ItemIn(BaseModel):
    content: str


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
    return {"status": "healthy", "instance": INSTANCE_ID}

# opening connection to database and executing query to save records
@app.post("/", status_code=201)
def create_item(item: ItemIn):
    try:
        with get_connection() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "INSERT INTO items (content, created_by) "
                    "VALUES (%s, %s) RETURNING id, created_at;",
                    (item.content, INSTANCE_ID),
                )
                row = cur.fetchone()
            conn.commit()
        return {
            "status": "created",
            "written_by_instance": INSTANCE_ID,
            "id": row[0],
            "content": item.content,
            "created_at": row[1].isoformat(),
        }
    except Exception as exc:
        raise HTTPException(status_code=500, detail=str(exc))