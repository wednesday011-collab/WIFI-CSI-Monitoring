import sqlite3
import time

from contextlib import closing
from database import DB_PATH

from settings_service import get_settings


# 현재 경비 상태 조회
def get_security_status(room_id="room001"):

    now = time.time()

    with closing(sqlite3.connect(DB_PATH)) as conn:

        conn.row_factory = sqlite3.Row

        with conn:

            conn.execute("""
                INSERT OR IGNORE INTO security_status
                (room_id, mode, updated_at, exit_deadline)
                VALUES (?, 'DISARMED', ?, NULL)
            """, (room_id, now))

            row = conn.execute("""
                SELECT *
                FROM security_status
                WHERE room_id = ?
            """, (room_id,)).fetchone()

    result = dict(row)

    deadline = result["exit_deadline"]

    remaining = 0

    if result["mode"] == "EXIT_DELAY":
        if deadline is not None:
            remaining = max(0, deadline - now)

    result["remaining_seconds"] = round(remaining, 2)

    result["calibration_required"] = (
        result["mode"] == "EXIT_DELAY"
        and remaining == 0
    )

    return result


# 경비 모드 시작
def start_security(room_id="room001"):

    with closing(sqlite3.connect(DB_PATH)) as conn:

        with conn:

            conn.execute("BEGIN IMMEDIATE")

            conn.execute("""
                INSERT OR IGNORE INTO system_settings (room_id)
                VALUES (?)
            """, (room_id,))

            row = conn.execute("""
                SELECT exit_delay_seconds
                FROM system_settings
                WHERE room_id = ?
            """, (room_id,)).fetchone()

            exit_delay_seconds = row[0]

            now = time.time()
            deadline = now + exit_delay_seconds

            conn.execute("""
                INSERT INTO security_status (
                    room_id,
                    mode,
                    updated_at,
                    exit_deadline
                )
                VALUES (?, 'EXIT_DELAY', ?, ?)

                ON CONFLICT(room_id) DO UPDATE SET
                    mode = excluded.mode,
                    updated_at = excluded.updated_at,
                    exit_deadline = excluded.exit_deadline

                WHERE security_status.mode = 'DISARMED'
            """, (room_id, now, deadline))

    return get_security_status(room_id)


# 경비 모드 해제
def stop_security(room_id="room001"):

    now = time.time()

    with closing(sqlite3.connect(DB_PATH)) as conn:

        with conn:

            conn.execute("""
                INSERT INTO security_status
                (room_id, mode, updated_at, exit_deadline)
                VALUES (?, 'DISARMED', ?, NULL)

                ON CONFLICT(room_id) DO UPDATE SET
                    mode = 'DISARMED',
                    updated_at = excluded.updated_at,
                    exit_deadline = NULL

            """, (room_id, now))

    return get_security_status(room_id)

# 외출 대기 종료 후 캘리브레이션 시작
def begin_calibration(room_id="room001"):

    now = time.time()

    with closing(sqlite3.connect(DB_PATH)) as conn:

        with conn:

            cursor = conn.execute("""
                UPDATE security_status
                SET mode = 'CALIBRATING',
                    updated_at = ?,
                    exit_deadline = NULL

                WHERE room_id = ?
                    AND mode = 'EXIT_DELAY'
                    AND exit_deadline <= ?

            """, (now, room_id, now))

            success = cursor.rowcount == 1

    return now if success else None

# 캘리브레이션 및 분석 준비 완료
def complete_calibration(
    calibration_id,
    room_id="room001"
):

    now = time.time()

    with closing(sqlite3.connect(DB_PATH)) as conn:

        with conn:

            cursor = conn.execute("""
                UPDATE security_status
                SET mode = 'ARMED',
                    updated_at = ?,
                    exit_deadline = NULL

                WHERE room_id = ?
                    AND mode = 'CALIBRATING'
                    AND updated_at = ?

            """, (now, room_id, calibration_id))

            success = cursor.rowcount == 1

    return success


# 캘리브레이션 실패 시 경비 해제
def fail_calibration(
    calibration_id,
    room_id="room001"
):

    now = time.time()

    with closing(sqlite3.connect(DB_PATH)) as conn:

        with conn:

            cursor = conn.execute("""
                UPDATE security_status
                SET mode = 'DISARMED',
                    updated_at = ?,
                    exit_deadline = NULL

                WHERE room_id = ?
                    AND mode = 'CALIBRATING'
                    AND updated_at = ?

            """, (now, room_id, calibration_id))

            success = cursor.rowcount == 1

    return success

# 침입 의심 감지 및 ALERT 상태 전환
def trigger_alert(
    armed_id,
    result,
    room_id="room001",
    device_id="device001"
):

    now = time.time()

    with closing(sqlite3.connect(DB_PATH)) as conn:

        with conn:

            cursor = conn.execute("""
                UPDATE security_status
                SET mode = 'ALERT',
                    updated_at = ?,
                    exit_deadline = NULL

                WHERE room_id = ?
                    AND mode = 'ARMED'
                    AND updated_at = ?

            """, (now, room_id, armed_id))

            if cursor.rowcount != 1:
                return False

            conn.execute("""
                INSERT INTO security_events (
                    room_id,
                    device_id,
                    timestamp,
                    event_type,
                    state,
                    confidence,
                    message
                )
                VALUES (?, ?, ?, ?, ?, ?, ?)

            """, (
                room_id,
                device_id,
                result["ts"],
                "INTRUSION",
                result["state"],
                result["confidence"],
                "침입 의심 움직임이 감지되었습니다."
            ))

    return True

# 침입 감지 설정
MAX_RESULT_GAP = 10.0


class IntrusionDetector:

    def __init__(self):

        self.walk_count = 0
        self.armed_id = None
        self.last_result_at = None
        self.threshold = None

    def reset(self):

        self.walk_count = 0
        self.armed_id = None
        self.last_result_at = None
        self.threshold = None

    def process(
        self,
        result,
        room_id="room001",
        device_id="device001"
    ):

        status = get_security_status(room_id)

        if status["mode"] != "ARMED":
            self.reset()
            return False

        # 새로운 경비 세션 시작
        if self.armed_id != status["updated_at"]:

            self.reset()

            settings = get_settings(room_id)

            self.threshold = settings["intrusion_threshold"]
            self.armed_id = status["updated_at"]

            print(
                "[SECURITY] 침입 감지 기준:",
                self.threshold
            )

        # 경비 시작 이전 분석 결과 제외
        if result["ts"] < self.armed_id:
            return False

        now = time.monotonic()

        if self.last_result_at is not None:

            if now - self.last_result_at > MAX_RESULT_GAP:
                self.walk_count = 0

        self.last_result_at = now

        # 연속 움직임 감지
        if result["state"] == "walk":

            self.walk_count += 1

            print(
                "[SECURITY] Walk detected:",
                f"{self.walk_count}/{self.threshold}"
            )

        else:
            self.walk_count = 0

        # 침입 감지 기준 충족
        if self.walk_count >= self.threshold:

            success = trigger_alert(
                armed_id=self.armed_id,
                result=result,
                room_id=room_id,
                device_id=device_id
            )

            self.reset()

            if success:

                print("\n[SECURITY ALERT]")
                print("침입 의심 움직임 감지!")
                print("경비 모드: ALERT")

            return success

        return False