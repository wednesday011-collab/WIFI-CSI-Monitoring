import paho.mqtt.client as mqtt
import time
import csv
import sys
import os

from pathlib import Path
from database import init_db, save_result

from calibration_service import (
    CalibrationService,
    save_baseline
)

from security_service import (
    get_security_status,
    begin_calibration,
    complete_calibration,
    fail_calibration,
    stop_security,
    IntrusionDetector
)

from settings_service import get_settings


# ① 모델 경로 설정
BASE_DIR = Path(__file__).resolve().parent.parent
MODEL_DIR = BASE_DIR / "csi_handoff"

sys.path.insert(0, str(MODEL_DIR))

from csi_infer import Detector, parse_line


# ② MQTT 설정
BROKER = "127.0.0.1"
PORT = 1883
TOPIC = "home/room001/device001/csi"

ROOM_ID = "room001"
DEVICE_ID = "device001"

STATUS_CHECK_INTERVAL = 0.5
WARMUP_TIMEOUT = 45
MAX_PACKET_GAP = 2.0


# ③ 기존 모델 초기화
detector = Detector(
    model=str(MODEL_DIR / "csi_model.pkl"),
    baseline=str(MODEL_DIR / "baseline.json")
)

calibration = CalibrationService(
    n_sc=detector.n_sc
)

intrusion_detector = IntrusionDetector()

calibration_id = None
pending_detector = None
pending_baseline = None

warmup_started_at = None
warmup_last_packet_at = None

last_status_check = 0

print("CSI 분석 모델 로딩 완료!")


# ④ 캘리브레이션 작업 초기화
def reset_calibration():

    global calibration_id
    global pending_detector
    global pending_baseline
    global warmup_started_at
    global warmup_last_packet_at

    calibration.cancel()

    calibration_id = None
    pending_detector = None
    pending_baseline = None

    warmup_started_at = None
    warmup_last_packet_at = None


# ⑤ 캘리브레이션 실패 처리
def abort_calibration(reason):

    print("\n[CALIBRATION FAILED]")
    print("Reason:", reason)

    if calibration_id is not None:

        fail_calibration(
            calibration_id,
            ROOM_ID
        )

    reset_calibration()


# ⑥ 경비 상태 확인
def check_security():

    global last_status_check
    global calibration_id
    global pending_detector
    global pending_baseline
    global warmup_started_at
    global warmup_last_packet_at

    now = time.monotonic()

    if now - last_status_check < STATUS_CHECK_INTERVAL:
        return

    last_status_check = now

    status = get_security_status(ROOM_ID)

    mode = status["mode"]

    # 기존 캘리브레이션 작업 취소 확인
    if calibration_id is not None:

        if (
            mode != "CALIBRATING"
            or status["updated_at"] != calibration_id
        ):

            print("\n[CALIBRATION CANCELLED]")
            reset_calibration()

    # 외출 대기 종료 확인
    if mode == "EXIT_DELAY":

        if status["calibration_required"]:

            new_id = begin_calibration(ROOM_ID)

            if new_id is not None:

                calibration_id = new_id

                try:

                    settings = get_settings(ROOM_ID)

                    calibration.start(
                        duration=settings["calibration_seconds"]
                    )

                except Exception as e:

                    abort_calibration(str(e))

        return

    # 캘리브레이션 진행
    if mode == "CALIBRATING":

        if calibration_id is None:

            fail_calibration(
                status["updated_at"],
                ROOM_ID
            )

            return

        try:

            if calibration.active:

                if calibration.has_packet_gap():

                    raise ValueError(
                        "CSI 데이터 수신 중단"
                    )

                if calibration.is_finished():

                    (
                        pending_baseline,
                        pending_detector
                    ) = calibration.finish()

                    warmup_started_at = time.monotonic()
                    warmup_last_packet_at = warmup_started_at

                    print("\n[DETECTOR WARMUP]")
                    print("신규 Detector 분석 준비 중...")

            elif pending_detector is not None:

                if (
                    now - warmup_last_packet_at
                    > MAX_PACKET_GAP
                ):

                    raise TimeoutError(
                        "분석 준비 중 CSI 수신 중단"
                    )

                if (
                    now - warmup_started_at
                    > WARMUP_TIMEOUT
                ):

                    raise TimeoutError(
                        "Detector 분석 준비 시간 초과"
                    )

        except Exception as e:

            abort_calibration(str(e))


# ⑦ MQTT 연결 콜백
def on_connect(
    client,
    userdata,
    flags,
    reason_code,
    properties
):

    if reason_code.is_failure:

        print("MQTT 연결 실패:", reason_code)
        return

    print("MQTT Broker 연결 성공!")

    client.subscribe(TOPIC)

    print("구독 Topic:", TOPIC)


# ⑧ MQTT 데이터 수신 콜백
def on_message(client, userdata, msg):

    global detector
    global warmup_last_packet_at

    data = msg.payload.decode(
        "utf-8",
        errors="replace"
    )

    if not data.startswith("CSI_DATA,"):
        return

    try:

        fields = next(csv.reader([data]))

    except (csv.Error, StopIteration):

        return

    if len(fields) != 25:
        return

    # 20Hz 패킷 선별
    if fields[20] != "83":
        return

    # CSI 배열 검증
    values = parse_line(data)

    if values is None:
        return

    if len(values) != 2 * detector.n_sc:
        return

    if not all(type(v) is int for v in values):
        return

    # 캘리브레이션 데이터 수집
    if calibration.active:

        try:

            calibration.add_packet(data)

        except Exception as e:

            abort_calibration(str(e))

    # 신규 Detector 분석 준비
    if pending_detector is not None:

        try:

            if (
                time.monotonic() - warmup_last_packet_at
                > MAX_PACKET_GAP
            ):

                raise TimeoutError(
                    "분석 준비 중 CSI 수신 중단"
                )

            warmup_last_packet_at = time.monotonic()

            new_result = pending_detector.feed(values)

            if new_result is not None:

                status = get_security_status(ROOM_ID)

                if (
                    status["mode"] == "CALIBRATING"
                    and status["updated_at"] == calibration_id
                ):

                    save_baseline(pending_baseline)

                    if complete_calibration(
                        calibration_id,
                        ROOM_ID
                    ):

                        detector = pending_detector

                        print("\n[CALIBRATION SUCCESS]")
                        print("신규 Detector 적용 완료!")
                        print("경비 모드: ARMED")

                        reset_calibration()

                        save_result(
                            device_id=DEVICE_ID,
                            room_id=ROOM_ID,
                            result=new_result
                        )

                        return

                reset_calibration()

        except Exception as e:

            abort_calibration(str(e))

    # 기존 CSI 분석 기능 유지
    result = detector.feed(values)

    if result is not None:
        print("\n[CSI ANALYSIS RESULT]")
        print("State:", result["state"])
        print("Confidence:", result["confidence"])
        print("Probabilities:", result["probs"])

        save_result(
            device_id=DEVICE_ID,
            room_id=ROOM_ID,
            result=result
        )

        print("Database 저장 완료!")

        intrusion_detector.process(
            result=result,
            room_id=ROOM_ID,
            device_id=DEVICE_ID
        )


# ⑨ 메인 실행 함수
def main():

    mqtt_password = os.getenv("MQTT_PASSWORD")
    if not mqtt_password:
        raise RuntimeError("MQTT_PASSWORD 환경변수를 설정해 주세요.")

    init_db()

    # 서버 재시작 시 이전 경비 작업 해제
    stop_security(ROOM_ID)

    client = mqtt.Client(
        callback_api_version=mqtt.CallbackAPIVersion.VERSION2,
        client_id="CSI_Python_Server"
    )

    client.on_connect = on_connect
    client.on_message = on_message

    client.username_pw_set(
        username="csi_user",
        password=mqtt_password
    )

    print("MQTT Broker 접속 시도...")

    try:

        client.connect(BROKER, PORT, 60)

        while True:

            rc = client.loop(timeout=0.1)

            if rc != mqtt.MQTT_ERR_SUCCESS:

                intrusion_detector.reset()

                abort_calibration(
                    "MQTT 연결 중단"
                )

                stop_security(ROOM_ID)

                print("MQTT 재접속 시도...")

                time.sleep(3)

                try:

                    client.reconnect()

                except OSError as e:

                    print("재접속 실패:", e)

                continue

            check_security()

    except KeyboardInterrupt:

        print("\nMQTT Client 종료")

    finally:

        reset_calibration()
        stop_security(ROOM_ID)
        client.disconnect()


if __name__ == "__main__":
    main()