import sqlite3
from pathlib import Path

import os

# 데이터베이스 저장 경로
BASE_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = BASE_DIR / "data"
DB_PATH = DATA_DIR / os.getenv("CSI_DB_NAME", "csi.db")


# 데이터베이스 및 테이블 생성
def init_db():
    DATA_DIR.mkdir(exist_ok=True)

    with sqlite3.connect(DB_PATH) as conn:
        conn.execute("""
            CREATE TABLE IF NOT EXISTS csi_results (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                device_id TEXT NOT NULL,
                room_id TEXT NOT NULL,
                timestamp REAL NOT NULL,
                state TEXT NOT NULL,
                confidence REAL NOT NULL,
                prob_empty REAL,
                prob_still REAL,
                prob_walk REAL
            )
        """)
        conn.execute("""
            CREATE TABLE IF NOT EXISTS security_status (
                room_id TEXT PRIMARY KEY,
                mode TEXT NOT NULL DEFAULT 'DISARMED',
                updated_at REAL NOT NULL,
                exit_deadline REAL
            )
        """)
        conn.execute("""
            CREATE TABLE IF NOT EXISTS security_events (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                room_id TEXT NOT NULL,
                device_id TEXT NOT NULL,
                timestamp REAL NOT NULL,
                event_type TEXT NOT NULL,
                state TEXT NOT NULL,
                confidence REAL NOT NULL,
                message TEXT NOT NULL
            )
        """)
        conn.execute("""
            CREATE TABLE IF NOT EXISTS system_settings (
                room_id TEXT PRIMARY KEY,
                room_name TEXT NOT NULL DEFAULT '내 방',
                exit_delay_seconds INTEGER NOT NULL DEFAULT 60
                    CHECK (exit_delay_seconds BETWEEN 10 AND 300),
                calibration_seconds INTEGER NOT NULL DEFAULT 60
                    CHECK (calibration_seconds BETWEEN 60 AND 180),
                intrusion_threshold INTEGER NOT NULL DEFAULT 2
                    CHECK (intrusion_threshold BETWEEN 1 AND 5),
                updated_at REAL NOT NULL DEFAULT 0
            )
        """)

        conn.execute("""
            INSERT OR IGNORE INTO system_settings (room_id)
            VALUES ('room001')
        """)

    print("데이터베이스 초기화 완료!")


# CSI 분석 결과 저장
def save_result(device_id, room_id, result):
    with sqlite3.connect(DB_PATH) as conn:
        conn.execute("""
            INSERT INTO csi_results (
                device_id,
                room_id,
                timestamp,
                state,
                confidence,
                prob_empty,
                prob_still,
                prob_walk
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        """, (
            device_id,
            room_id,
            result["ts"],
            result["state"],
            result["confidence"],
            result["probs"]["empty"],
            result["probs"]["still"],
            result["probs"]["walk"]
        ))


if __name__ == "__main__":
    init_db()