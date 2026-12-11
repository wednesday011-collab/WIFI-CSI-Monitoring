import sqlite3
import asyncio

from fastapi import (
    FastAPI,
    HTTPException,
    Query,
    WebSocket,
    WebSocketDisconnect
)

from database import DB_PATH
from fastapi.middleware.cors import CORSMiddleware
from statistics_service import get_occupancy_statistics

from security_service import (
    get_security_status,
    start_security,
    stop_security
)

from pydantic import BaseModel, Field
from settings_service import get_settings, update_settings

class SettingsRequest(BaseModel):

    room_name: str = Field(
        min_length=1,
        max_length=30
    )

    exit_delay_seconds: int = Field(
        ge=10,
        le=300,
        strict=True
    )

    calibration_seconds: int = Field(
        ge=60,
        le=180,
        strict=True
    )

    intrusion_threshold: int = Field(
        ge=1,
        le=5,
        strict=True
    )

app = FastAPI(
    title="WiFi CSI Monitoring API",
    description="WiFi CSI 기반 실내 재실 상태 모니터링 서버",
    version="1.0.0"
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=[
        "http://127.0.0.1:8080",
        "http://localhost:8080"
    ],
    allow_credentials=False,
    allow_methods=["GET", "POST", "PUT"],
    allow_headers=["*"],
)


# 데이터베이스 조회 함수
def query_db(sql, params=()):
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row

    try:
        cursor = conn.execute(sql, params)
        rows = cursor.fetchall()
        return [dict(row) for row in rows]
    finally:
        conn.close()


# 1. 서버 연결 확인
@app.get("/")
def root():
    return {
        "message": "CSI Monitoring Server",
        "status": "running"
    }


# 2. 최신 재실 상태 조회
@app.get("/status")
def get_status(room_id: str = "room001"):
    rows = query_db("""
        SELECT *
        FROM csi_results
        WHERE room_id = ?
        ORDER BY id DESC
        LIMIT 1
    """, (room_id,))

    if not rows:
        raise HTTPException(
            status_code=404,
            detail="No CSI data found"
        )

    result = rows[0]
    result["occupied"] = result["state"] in ["still", "walk"]

    return result


# 3. 과거 분석 결과 조회
@app.get("/history")
def get_history(
    room_id: str = "room001",
    limit: int = Query(default=100, ge=1, le=1000)
):
    rows = query_db("""
        SELECT *
        FROM csi_results
        WHERE room_id = ?
        ORDER BY id DESC
        LIMIT ?
    """, (room_id, limit))

    return {
        "room_id": room_id,
        "count": len(rows),
        "results": rows
    }


# 4. 재실 상태 통계 조회
@app.get("/statistics")
def get_statistics(room_id: str = "room001"):
    rows = query_db("""
        SELECT state, COUNT(*) AS count
        FROM csi_results
        WHERE room_id = ?
        GROUP BY state
    """, (room_id,))

    counts = {
        "empty": 0,
        "still": 0,
        "walk": 0
    }

    for row in rows:
        counts[row["state"]] = row["count"]

    total = sum(counts.values())
    occupied = counts["still"] + counts["walk"]

    return {
        "room_id": room_id,
        "total": total,
        "empty": counts["empty"],
        "still": counts["still"],
        "walk": counts["walk"],
        "occupancy_rate": round(
            occupied / total * 100, 2
        ) if total > 0 else 0
    }

# 5. 실시간 재실 상태 전송
@app.websocket("/ws/{room_id}")
async def websocket_endpoint(
    websocket: WebSocket,
    room_id: str
):
    await websocket.accept()

    print("WebSocket 연결:", room_id)

    last_id = None

    try:
        while True:
            rows = await asyncio.to_thread(
                query_db,
                """
                SELECT *
                FROM csi_results
                WHERE room_id = ?
                ORDER BY id DESC
                LIMIT 1
                """,
                (room_id,)
            )

            if rows:
                result = rows[0]

                # 새로운 분석 결과가 있을 때만 전송
                if result["id"] != last_id:

                    result["occupied"] = (
                        result["state"] in ["still", "walk"]
                    )

                    await websocket.send_json(result)

                    last_id = result["id"]

            await asyncio.sleep(1)

    except (WebSocketDisconnect, OSError):
        print("WebSocket 연결 종료:", room_id)



@app.get("/occupancy")
def get_occupancy(
    room_id: str = "room001",
    period: str = "today"
):
    if period not in ("today", "week"):
        raise HTTPException(
            status_code=400,
            detail="period must be 'today' or 'week'"
        )

    return get_occupancy_statistics(
        room_id=room_id,
        period=period
    )

@app.get("/events")
def get_events(
    room_id: str = "room001",
    limit: int = Query(default=100, ge=1, le=1000)
):
    rows = query_db(
        """
        WITH state_changes AS (
            SELECT *,
                LAG(state) OVER (
                    ORDER BY timestamp ASC, id ASC
                ) AS previous_state,

                LAG(timestamp) OVER (
                    ORDER BY timestamp ASC, id ASC
                ) AS previous_timestamp

            FROM csi_results
            WHERE room_id = ?
        )

        SELECT *
        FROM state_changes
        WHERE previous_state IS NULL
           OR state != previous_state
           OR timestamp - previous_timestamp > 10

        ORDER BY timestamp DESC, id DESC
        LIMIT ?
        """,
        (room_id, limit)
    )

    for row in rows:
        row["occupied"] = row["state"] in ["still", "walk"]

    return {
        "room_id": room_id,
        "count": len(rows),
        "results": rows
    }

# 경비 상태 조회
@app.get("/security/status")
def security_status(room_id: str = "room001"):

    return get_security_status(room_id)


# 경비 모드 시작
@app.post("/security/start")
def security_start(room_id: str = "room001"):

    return start_security(room_id)


# 경비 모드 해제
@app.post("/security/stop")
def security_stop(room_id: str = "room001"):

    return stop_security(room_id)


@app.get("/security/events")
def get_security_events(
    room_id: str = "room001",
    limit: int = Query(default=20, ge=1, le=100)
):

    results = query_db("""
        SELECT *
        FROM security_events
        WHERE room_id = ?
        ORDER BY timestamp DESC, id DESC
        LIMIT ?
    """, (room_id, limit))

    return {
        "room_id": room_id,
        "count": len(results),
        "results": results
    }

# 시스템 설정 조회
@app.get("/settings")
def read_settings(room_id: str = "room001"):

    return get_settings(room_id)


# 시스템 설정 변경
@app.put("/settings")
def change_settings(
    request: SettingsRequest,
    room_id: str = "room001"
):

    try:

        return update_settings(
            room_name=request.room_name,
            exit_delay_seconds=request.exit_delay_seconds,
            calibration_seconds=request.calibration_seconds,
            intrusion_threshold=request.intrusion_threshold,
            room_id=room_id
        )

    except ValueError as e:

        raise HTTPException(
            status_code=400,
            detail=str(e)
        )

    except RuntimeError as e:

        raise HTTPException(
            status_code=409,
            detail=str(e)
        )