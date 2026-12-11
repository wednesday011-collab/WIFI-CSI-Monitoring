import sqlite3
from datetime import datetime, timedelta, timezone

from database import DB_PATH


# 한국 표준시
KST = timezone(timedelta(hours=9))

# 정상적인 분석 결과 생성 주기
SAMPLE_INTERVAL = 5.0

# 허용 가능한 최대 데이터 간격
MAX_GAP = 10.0


def get_occupancy_statistics(room_id="room001", period="today"):

    now = datetime.now(KST)

    today = now.replace(
        hour=0,
        minute=0,
        second=0,
        microsecond=0
    )

    # 조회 기간 설정
    if period == "today":
        start = today
        bucket_count = 24
        bucket_seconds = 3600

        labels = [
            f"{hour:02d}:00"
            for hour in range(24)
        ]

    elif period == "week":
        start = today - timedelta(days=6)
        bucket_count = 7
        bucket_seconds = 86400

        labels = [
            (start + timedelta(days=i)).strftime("%m/%d")
            for i in range(7)
        ]

    else:
        raise ValueError("Invalid period")

    start_ts = start.timestamp()
    end_ts = now.timestamp()

    # 시간대별 누적 시간
    occupied = [0.0] * bucket_count
    empty = [0.0] * bucket_count

    # 데이터베이스 조회
    conn = sqlite3.connect(DB_PATH)

    try:
        cursor = conn.execute("""
            SELECT timestamp, state
            FROM csi_results
            WHERE room_id = ?
              AND timestamp >= ?
              AND timestamp <= ?
            ORDER BY timestamp ASC, id ASC
        """, (
            room_id,
            start_ts - MAX_GAP,
            end_ts
        ))

        rows = cursor.fetchall()

    finally:
        conn.close()

    # 각 분석 결과의 지속 시간 계산
    for i in range(len(rows)):

        timestamp, state = rows[i]

        if i < len(rows) - 1:
            next_timestamp = rows[i + 1][0]
            duration = next_timestamp - timestamp

            # 장시간 데이터가 끊긴 경우
            if duration > MAX_GAP:
                duration = SAMPLE_INTERVAL

        else:
            # 마지막 데이터는 최대 5초까지만 반영
            duration = min(
                SAMPLE_INTERVAL,
                end_ts - timestamp
            )

        if duration <= 0:
            continue

        interval_start = max(timestamp, start_ts)

        interval_end = min(
            timestamp + duration,
            end_ts
        )

        # 시간대 경계를 넘는 구간 분리
        while interval_start < interval_end:

            index = int(
                (interval_start - start_ts)
                // bucket_seconds
            )

            if index >= bucket_count:
                break

            bucket_end = (
                start_ts
                + (index + 1) * bucket_seconds
            )

            segment_end = min(
                interval_end,
                bucket_end
            )

            seconds = segment_end - interval_start

            if state in ("still", "walk"):
                occupied[index] += seconds

            elif state == "empty":
                empty[index] += seconds

            interval_start = segment_end

    # 전체 통계 계산
    total_occupied = sum(occupied)
    total_empty = sum(empty)

    total_monitored = total_occupied + total_empty

    elapsed = max(0, end_ts - start_ts)

    occupancy_rate = (
        total_occupied / total_monitored * 100
        if total_monitored > 0
        else None
    )

    # 시간대별 그래프 데이터 생성
    buckets = []

    for i in range(bucket_count):

        monitored = occupied[i] + empty[i]

        buckets.append({
            "label": labels[i],
            "occupied_minutes": round(
                occupied[i] / 60, 2
            ),
            "empty_minutes": round(
                empty[i] / 60, 2
            ),
            "monitored_minutes": round(
                monitored / 60, 2
            )
        })

    return {
        "room_id": room_id,
        "period": period,

        "total_occupied_seconds": round(
            total_occupied, 2
        ),

        "total_empty_seconds": round(
            total_empty, 2
        ),

        "total_monitored_seconds": round(
            total_monitored, 2
        ),

        "total_unmonitored_seconds": round(
            max(0, elapsed - total_monitored), 2
        ),

        "occupancy_rate": (
            round(occupancy_rate, 2)
            if occupancy_rate is not None
            else None
        ),

        "buckets": buckets
    }


# 단독 실행 테스트
if __name__ == "__main__":
    import json

    result = get_occupancy_statistics()

    print(json.dumps(
        result,
        indent=4,
        ensure_ascii=False
    ))