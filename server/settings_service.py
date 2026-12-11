import sqlite3
import time

from contextlib import closing
from database import DB_PATH


# 시스템 설정 조회
def get_settings(room_id="room001"):

    with closing(sqlite3.connect(DB_PATH)) as conn:

        conn.row_factory = sqlite3.Row

        with conn:

            conn.execute("""
                INSERT OR IGNORE INTO system_settings (room_id)
                VALUES (?)
            """, (room_id,))

            row = conn.execute("""
                SELECT *
                FROM system_settings
                WHERE room_id = ?
            """, (room_id,)).fetchone()

    return dict(row)


# 설정값 유효성 검사
def validate_settings(
    room_name,
    exit_delay_seconds,
    calibration_seconds,
    intrusion_threshold
):

    if not isinstance(room_name, str):
        raise ValueError("공간 이름은 문자열이어야 합니다.")

    if not 1 <= len(room_name.strip()) <= 30:
        raise ValueError("공간 이름은 1~30자여야 합니다.")

    if type(exit_delay_seconds) is not int:
        raise ValueError("외출 대기 시간은 정수여야 합니다.")

    if not 10 <= exit_delay_seconds <= 300:
        raise ValueError("외출 대기 시간은 10~300초여야 합니다.")

    if type(calibration_seconds) is not int:
        raise ValueError("캘리브레이션 시간은 정수여야 합니다.")

    if not 60 <= calibration_seconds <= 180:
        raise ValueError("캘리브레이션 시간은 60~180초여야 합니다.")

    if type(intrusion_threshold) is not int:
        raise ValueError("침입 감지 기준은 정수여야 합니다.")

    if not 1 <= intrusion_threshold <= 5:
        raise ValueError("침입 감지 기준은 1~5회여야 합니다.")


# 시스템 설정 변경
def update_settings(
    room_name,
    exit_delay_seconds,
    calibration_seconds,
    intrusion_threshold,
    room_id="room001"
):

    validate_settings(
        room_name,
        exit_delay_seconds,
        calibration_seconds,
        intrusion_threshold
    )

    now = time.time()

    with closing(sqlite3.connect(DB_PATH)) as conn:

        with conn:

            # 다른 DB 쓰기 작업과의 충돌 방지
            conn.execute("BEGIN IMMEDIATE")

            conn.execute("""
                INSERT OR IGNORE INTO security_status (
                    room_id,
                    mode,
                    updated_at,
                    exit_deadline
                )
                VALUES (?, 'DISARMED', ?, NULL)
            """, (room_id, now))

            row = conn.execute("""
                SELECT mode
                FROM security_status
                WHERE room_id = ?
            """, (room_id,)).fetchone()

            # 경비 작동 중 설정 변경 금지
            if row[0] != "DISARMED":
                raise RuntimeError(
                    "경비 모드를 해제한 후 설정을 변경해 주세요."
                )

            conn.execute("""
                INSERT OR IGNORE INTO system_settings (room_id)
                VALUES (?)
            """, (room_id,))

            conn.execute("""
                UPDATE system_settings
                SET room_name = ?,
                    exit_delay_seconds = ?,
                    calibration_seconds = ?,
                    intrusion_threshold = ?,
                    updated_at = ?
                WHERE room_id = ?
            """, (
                room_name.strip(),
                exit_delay_seconds,
                calibration_seconds,
                intrusion_threshold,
                now,
                room_id
            ))

    return get_settings(room_id)