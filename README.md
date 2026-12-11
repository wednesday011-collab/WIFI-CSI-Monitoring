# Wi-Fi CSI Monitoring System

### Wi-Fi CSI 기반 실내 재실 상태 분류 및 경비 시스템

![ESP32](https://img.shields.io/badge/ESP32--S3-E7352C?style=flat-square&logo=espressif&logoColor=white)
![Python](https://img.shields.io/badge/Python-3776AB?style=flat-square&logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=flat-square&logo=fastapi&logoColor=white)
![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white)
![MQTT](https://img.shields.io/badge/MQTT-660066?style=flat-square&logo=mqtt&logoColor=white)
![SQLite](https://img.shields.io/badge/SQLite-003B57?style=flat-square&logo=sqlite&logoColor=white)
![Azure](https://img.shields.io/badge/Microsoft_Azure-0078D4?style=flat-square)
![Nginx](https://img.shields.io/badge/Nginx-009639?style=flat-square&logo=nginx&logoColor=white)

## 1. Project Overview

본 프로젝트는 Wi-Fi CSI(Channel State Information)를 활용하여
실내 공간의 재실 상태를 분류하고, 이를 기반으로 실시간
모니터링 및 경비 기능을 제공하는 시스템이다.

ESP32-S3를 이용하여 Wi-Fi 신호의 채널 정보를 수집하고,
MQTT 프로토콜을 통해 클라우드 서버로 전송한다.
서버에서는 수신한 CSI 데이터를 전처리하고 머신러닝 모델을
이용하여 실내 상태를 분류한다.

분류 결과는 데이터베이스에 저장되며, REST API와 WebSocket을
통해 Flutter 기반 웹 애플리케이션으로 전달된다.

카메라나 착용형 센서 없이 Wi-Fi 신호를 활용하여 실내 상태를
모니터링하는 것을 목표로 한다.

## 2. Key Features

### Real-time Occupancy Monitoring

- 실시간 CSI 데이터 수집 및 분석
- 공실(Empty), 정적 재실(Still), 동적 재실(Walk) 분류
- 상태별 분류 확률 및 신뢰도 표시
- 약 5초 주기의 분석 결과 갱신
- WebSocket 기반 실시간 데이터 전달
- 데이터 수신 상태 및 연결 상태 표시

### Occupancy History and Statistics

- 재실 및 공실 상태 이력 조회
- 시간대별 및 일별 재실 통계
- 상태 변화 이벤트 기록
- 일간 및 주간 재실 현황 시각화

### Security Mode

- 사용자 퇴실 대기 시간 설정
- 공실 환경 기반 자동 캘리브레이션
- 경비 모드 활성화 및 해제
- 연속 움직임 감지 결과를 기반으로 한 침입 판단
- 침입 의심 경보 및 이벤트 기록

### System Settings

- 모니터링 공간 이름 설정
- 퇴실 대기 시간 설정
- 캘리브레이션 시간 설정
- 침입 감지 민감도 설정
- 서버 연결 상태 확인

### Cloud-based Remote Monitoring

- Microsoft Azure 기반 클라우드 서버
- 외부 네트워크에서 웹 애플리케이션 접속
- PC 및 스마트폰 웹 브라우저 지원
- TLS 기반 MQTT 통신
- HTTPS 및 WSS 기반 데이터 통신
- 사용자 인증 및 MQTT 접근 권한 제어

## 3. System Architecture

```mermaid
flowchart TD
    A["Wi-Fi Router"] <-->|Wi-Fi Frames| B["ESP32-S3"]
    B -->|CSI Data / MQTTS| C

    subgraph Azure["Microsoft Azure Cloud Server"]
        C["Mosquitto MQTT Broker"]
        C --> D["Python MQTT Worker"]
        D --> E["CSI Preprocessing"]
        E --> F["Machine Learning Model"]
        F --> G["Occupancy Classification"]
        G --> H["Security Service"]
        G --> I[("SQLite Database")]
        H --> I
        I --> J["FastAPI"]
        J <-->|REST API / WebSocket| K["Nginx"]
    end

    K <-->|HTTPS / WSS| L["Flutter Web Application"]
    L --> M["PC / Smartphone"]
```

## 4. Data Processing Pipeline

1. ESP32-S3를 이용한 Wi-Fi CSI 데이터 수집
2. MQTT 기반 CSI 데이터 전송
3. Python 서버의 CSI 데이터 수신 및 파싱
4. CSI 데이터 전처리 및 특징 추출
5. 머신러닝 기반 실내 상태 분류
6. 분류 결과 및 경비 이벤트 데이터베이스 저장
7. REST API 및 WebSocket 기반 결과 전달
8. 웹 애플리케이션을 통한 실시간 모니터링

### Occupancy Classification

| State | Description |
|---|---|
| Empty | 사람이 없는 공실 상태 |
| Still | 사람이 존재하지만 움직임이 적은 정적 재실 상태 |
| Walk | 사람의 움직임이 감지되는 동적 재실 상태 |

### Processing Configuration

| Parameter | Value |
|---|---|
| CSI Sampling Rate | Approximately 20 Hz |
| Analysis Window | 600 samples (30 seconds) |
| Sliding Step | 100 samples (5 seconds) |
| Classification | Empty / Still / Walk |

위 수치는 현재 분석 모델의 설정을 기준으로 하며,
실제 데이터 수신 주기 및 분석 지연은 네트워크 환경에 따라
달라질 수 있다.

## 5. Security Mode

```mermaid
stateDiagram-v2
    [*] --> DISARMED
    DISARMED --> EXIT_DELAY: Start Security
    EXIT_DELAY --> CALIBRATING: Exit Timer Completed
    CALIBRATING --> ARMED: Calibration Successful
    CALIBRATING --> DISARMED: Calibration Failed
    ARMED --> ALERT: Intrusion Detected
    EXIT_DELAY --> DISARMED: Stop Security
    CALIBRATING --> DISARMED: Stop Security
    ARMED --> DISARMED: Stop Security
    ALERT --> DISARMED: Stop Security
```

| State | Description |
|---|---|
| DISARMED | 경비 모드 해제 |
| EXIT_DELAY | 사용자 퇴실 대기 |
| CALIBRATING | 공실 환경의 CSI 기준값 생성 및 분석 준비 |
| ARMED | 경비 모드 활성화 |
| ALERT | 침입 의심 움직임 감지 |

캘리브레이션은 설치 환경의 CSI 특성을 반영하기 위한
기준값(Baseline) 생성 과정이다.

기존 머신러닝 모델을 재학습하지 않고 환경별 기준값을
적용하여 분석을 수행한다. 캘리브레이션 중에는 사용자가
공간을 비워야 한다.

## 6. Technology Stack

| Layer | Technology |
|---|---|
| Hardware | ESP32-S3, Wi-Fi Router |
| Firmware | C, ESP-IDF |
| Communication | MQTT, MQTTS |
| Data Processing | Python, NumPy, SciPy |
| Machine Learning | Scikit-learn |
| Database | SQLite |
| Backend | FastAPI, Uvicorn |
| Frontend | Flutter, Dart |
| Real-time Communication | WebSocket |
| Cloud Infrastructure | Microsoft Azure, Ubuntu |
| Web Server | Nginx |
| Service Management | systemd |
| Transport Security | TLS, HTTPS, WSS |

## 7. Project Structure

```text
WiFi-CSI-Monitoring/
├── firmware/
│   ├── main/
│   │   ├── app_main.c
│   │   ├── csi_queue.c
│   │   ├── csi_queue.h
│   │   ├── mqtt_sender.c
│   │   ├── mqtt_sender.h
│   │   ├── mqtt_config.example.h
│   │   ├── ca.crt
│   │   └── idf_component.yml
│   ├── tools/
│   ├── CMakeLists.txt
│   ├── dependencies.lock
│   └── sdkconfig.defaults
│
├── server/
│   ├── api.py
│   ├── mqtt_client.py
│   ├── database.py
│   ├── calibration_service.py
│   ├── security_service.py
│   ├── settings_service.py
│   └── statistics_service.py
│
├── csi_handoff/
│   ├── csi_infer.py
│   ├── csi_model.pkl
│   ├── baseline.json
│   └── HANDOFF.md
│
├── mobile_app/
│   ├── lib/
│   │   ├── config/
│   │   ├── models/
│   │   ├── screens/
│   │   ├── services/
│   │   ├── widgets/
│   │   └── main.dart
│   ├── web/
│   ├── pubspec.yaml
│   └── pubspec.lock
│
├── deploy/
│   ├── mosquitto/
│   ├── nginx/
│   ├── systemd/
│   └── README.md
│
├── requirements.txt
├── .gitignore
└── README.md
```

## 8. Getting Started

### Prerequisites

- ESP32-S3
- 2.4 GHz Wi-Fi network
- ESP-IDF v5.5.5
- Python 3.14 development environment
- Flutter SDK
- Mosquitto MQTT Broker
- Git
- Ubuntu server for cloud deployment

### 8.1 ESP32 Firmware

ESP-IDF 터미널에서 firmware 디렉터리로 이동한다.

```powershell
cd firmware
Copy-Item main/mqtt_config.example.h main/mqtt_config.h
```

mqtt_config.h 파일에서 다음 항목을 설정한다.

- MQTT Broker URI
- MQTT Username
- MQTT Password
- MQTT Topic

서버 인증서에 대응하는 공개 CA 인증서를
main/ca.crt에 준비한다.

```powershell
idf.py set-target esp32s3
idf.py menuconfig
```

menuconfig에서 Wi-Fi SSID 및 비밀번호를 설정한다.

```powershell
idf.py build
idf.py -p COM3 flash monitor
```

COM 포트 번호는 사용자의 개발 환경에 맞게 변경한다.

### 8.2 Python Backend

프로젝트 루트 디렉터리에서 Python 가상환경을 생성한다.

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
```

Mosquitto Broker를 먼저 실행하고 MQTT 사용자 및
Topic 접근 권한을 설정한다.

MQTT 비밀번호는 소스 코드에 직접 작성하지 않고
MQTT_PASSWORD 환경변수로 제공한다.

MQTT Worker 실행:

```powershell
python server/mqtt_client.py
```

별도의 터미널에서 가상환경을 활성화한 후
FastAPI 서버를 실행한다.

```powershell
python -m uvicorn api:app --app-dir server --host 127.0.0.1 --port 8000
```

API 문서 확인:

```text
http://127.0.0.1:8000/docs
```

### 8.3 Flutter Web Application

```powershell
cd mobile_app
flutter pub get
```

다음 파일에서 서버 주소를 설정한다.

```text
lib/config/server_config.dart
```

클라우드 환경에서는 배포 서버의 HTTPS 및 WSS 주소를 사용한다.

로컬 개발 환경에서는 API 및 WebSocket 주소를
각각 http://127.0.0.1:8000 및 ws://127.0.0.1:8000으로
변경한 후 실행한다.

```powershell
flutter run -d chrome --web-hostname 127.0.0.1 --web-port 8080
```

웹 배포용 빌드:

```powershell
flutter build web --release
```

빌드 결과물은 mobile_app/build/web에 생성된다.

### 8.4 Cloud Deployment

클라우드 서버 구축 및 배포 방법은 다음 문서를 참고한다.

[Cloud Deployment Guide](deploy/README.md)

## 9. API Endpoints

| Method | Endpoint | Description |
|---|---|---|
| GET | /status | 최신 재실 상태 |
| GET | /history | 재실 상태 이력 |
| GET | /statistics | 상태별 통계 |
| GET | /occupancy | 일간 및 주간 재실 통계 |
| GET | /events | 상태 변화 이벤트 |
| GET | /security/status | 경비 상태 |
| POST | /security/start | 경비 모드 시작 |
| POST | /security/stop | 경비 모드 해제 |
| GET | /security/events | 경비 이벤트 조회 |
| GET | /settings | 시스템 설정 조회 |
| PUT | /settings | 시스템 설정 변경 |
| WS | /ws/{room_id} | 실시간 분석 결과 수신 |

클라우드 배포 환경에서는 Nginx Reverse Proxy를 통해
각 API 경로 앞에 /api가 추가된다.

## 10. Security Configuration

- TLS 기반 ESP32 및 MQTT Broker 통신
- MQTT 사용자 인증
- ACL 기반 Topic 접근 권한 제한
- HTTPS 및 WSS 기반 웹 통신
- Nginx Basic Authentication
- 환경변수를 이용한 서버 인증 정보 관리
- 클라우드 방화벽을 이용한 포트 접근 제한

실제 Wi-Fi 비밀번호, MQTT 비밀번호, TLS 개인키,
SSH 개인키 및 운영 데이터베이스는 저장소에 포함하지 않는다.

본 시스템은 연구 및 교육 목적의 프로토타입으로,
상용 보안 시스템 수준의 신뢰성이나 보안성을 보장하지 않는다.

## 11. Current Limitations

- 단일 ESP32 및 단일 공간 기반 모니터링
- 설치 환경에 따른 CSI 분류 성능 편차
- ESP32 및 공유기 배치에 따른 감지 범위 차이
- 공실 캘리브레이션 시 사용자의 퇴실 필요
- 장시간 네트워크 단절 후 자동 복구 안정성 검증 필요
- 네이티브 모바일 애플리케이션 미지원

## 12. Future Work

- 다중 ESP32 기반 공간별 모니터링
- 장치별 독립적인 CSI 분석 및 캘리브레이션
- 설치 환경 변화에 대한 모델 적응 성능 개선
- 재실 분류 및 침입 감지 정확도 향상
- 네트워크 장애 감지 및 자동 복구 기능 개선
- 사용자 및 장치 관리 기능
- 모바일 푸시 알림 기능
- Android 네이티브 애플리케이션 지원

## 13. Acknowledgements

본 프로젝트는 Wi-Fi CSI를 활용한 실내 상태 분류 및
경비 시스템 구현을 목적으로 개발된 학부 프로젝트이다.

ESP32 CSI 수집 펌웨어는 기존 ESP32 CSI 프로젝트를
기반으로 수정 및 확장하였다.

기존 프로젝트의 관련 문서는
firmware/README_official.md를 참고한다.

## 14. Third-Party Licenses

본 프로젝트의 ESP32 CSI 수집 펌웨어는 Espressif Systems의
기존 CSI 예제 코드를 기반으로 수정 및 확장하였다.

- Original Copyright: 2026 Espressif Systems (Shanghai) CO LTD
- SPDX-License-Identifier: Apache-2.0
- License: [Apache License 2.0](firmware/licenses/Apache-2.0.txt)

원본 소스 코드의 저작권 및 라이선스 고지를 유지한다.
기존 예제 코드에 명시된 Public Domain 및 CC0 관련 고지 역시
해당 소스 파일에 유지한다.

위 라이선스 표기는 해당 원본 펌웨어 코드에 관한 것이며,
본 저장소 전체에 동일한 라이선스를 적용한다는 의미는 아니다.