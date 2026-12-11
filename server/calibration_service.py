import time
import json
import math
import sys

from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent
MODEL_DIR = BASE_DIR / "csi_handoff"
DATA_DIR = BASE_DIR / "data"

sys.path.insert(0, str(MODEL_DIR))

from csi_infer import Detector, calibrate, parse_line

MODEL_PATH = MODEL_DIR / "csi_model.pkl"
BASELINE_PATH = DATA_DIR / "baseline_room001.json"

DEFAULT_CALIBRATION_SECONDS = 60

MIN_PACKETS_PER_SECOND = 1100 / 60
MAX_PACKETS_PER_SECOND = 1500 / 60

MAX_PACKET_GAP = 2.0


class CalibrationService:

    def __init__(self, n_sc):

        self.n_sc = n_sc

        self.active = False
        self.started_at = None
        self.last_packet_at = None

        self.lines = []

        self.duration = DEFAULT_CALIBRATION_SECONDS

        self.min_packets = math.ceil(
            self.duration * MIN_PACKETS_PER_SECOND
        )

        self.max_packets = math.ceil(
            self.duration * MAX_PACKETS_PER_SECOND
        )

    def start(
        self,
        duration=DEFAULT_CALIBRATION_SECONDS
    ):

        if type(duration) is not int:
            raise ValueError("수집 시간은 정수여야 합니다.")

        if not 60 <= duration <= 180:
            raise ValueError(
                "캘리브레이션 시간은 60~180초여야 합니다."
            )

        self.duration = duration

        self.min_packets = math.ceil(
            duration * MIN_PACKETS_PER_SECOND
        )

        self.max_packets = math.ceil(
            duration * MAX_PACKETS_PER_SECOND
        )

        self.lines = []

        self.started_at = time.monotonic()
        self.last_packet_at = self.started_at

        self.active = True

        print("\n[CALIBRATION START]")
        print(f"{self.duration}초간 공실 CSI 데이터를 수집합니다.")
        print("최소 패킷 수:", self.min_packets)
        print("최대 패킷 수:", self.max_packets)

    def add_packet(self, line):

        if not self.active:
            return False

        if self.elapsed >= self.duration:
            return False

        data = parse_line(line)

        if data is None:
            return False

        if len(data) != 2 * self.n_sc:
            return False

        if not all(type(value) is int for value in data):
            return False

        if self.has_packet_gap():
            raise ValueError("CSI 데이터 수신 중단")

        if len(self.lines) >= self.max_packets:
            raise ValueError("CSI 패킷 수집량 초과")

        self.lines.append(line)

        self.last_packet_at = time.monotonic()

        return True

    @property
    def elapsed(self):

        if self.started_at is None:
            return 0

        return time.monotonic() - self.started_at

    @property
    def packet_count(self):

        return len(self.lines)

    @property
    def remaining_seconds(self):

        return max(0, self.duration - self.elapsed)

    def has_packet_gap(self):

        if not self.active:
            return False

        return (
            time.monotonic() - self.last_packet_at
            > MAX_PACKET_GAP
        )

    def is_finished(self):

        return (
            self.active
            and self.elapsed >= self.duration
        )

    def finish(self):

        if not self.is_finished():
            raise RuntimeError(
                "캘리브레이션 수집 시간 미완료"
            )

        try:

            if self.has_packet_gap():
                raise ValueError("CSI 데이터 수신 중단")

            if self.packet_count < self.min_packets:
                raise ValueError(
                    f"CSI 데이터 부족: {self.packet_count}개"
                )

            print("\n[CALIBRATION PROCESSING]")
            print("수집 시간:", self.duration)
            print("수집 패킷:", self.packet_count)

            new_baseline = calibrate(
                self.lines,
                model=str(MODEL_PATH)
            )

            values = (
                new_baseline["median"]
                + new_baseline["shape"]
                + [new_baseline["fp"]]
            )

            if not all(math.isfinite(v) for v in values):
                raise ValueError("유효하지 않은 Baseline")

            new_detector = Detector(
                model=str(MODEL_PATH),
                baseline=new_baseline
            )

            print("Baseline 생성 성공!")
            print("분석 윈도우:", new_baseline["n_windows"])

            return new_baseline, new_detector

        finally:

            self.cancel()

    def cancel(self):

        self.active = False
        self.started_at = None
        self.last_packet_at = None

        self.lines = []


# 검증 완료된 Baseline 파일 저장
def save_baseline(baseline):

    DATA_DIR.mkdir(exist_ok=True)

    temp_path = BASELINE_PATH.with_suffix(".tmp")

    with open(
        temp_path,
        "w",
        encoding="utf-8"
    ) as f:

        json.dump(
            baseline,
            f,
            indent=4,
            ensure_ascii=False,
            allow_nan=False
        )

    temp_path.replace(BASELINE_PATH)

    print("Baseline 저장 완료:", BASELINE_PATH)