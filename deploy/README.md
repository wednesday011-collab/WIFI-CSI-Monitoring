# Cloud Deployment Guide

Microsoft Azure 및 Ubuntu 기반 Wi-Fi CSI Monitoring System
클라우드 배포 가이드이다.

## 1. Server Environment

| Item | Configuration |
|---|---|
| Cloud Provider | Microsoft Azure |
| Operating System | Ubuntu 24.04 LTS |
| CPU | 2 vCPU |
| Memory | 4 GB |
| Python | 3.14 |
| MQTT Broker | Mosquitto |
| Web Server | Nginx |
| Database | SQLite |
| Service Manager | systemd |

## 2. Network Configuration

| Port | Protocol | Access |
|---|---|---|
| 22 | SSH | Authorized administrator IP |
| 80 | HTTP | Public / ACME Challenge |
| 443 | HTTPS / WSS | Public with authentication |
| 8883 | MQTTS | Authorized device network |
| 1883 | MQTT | Localhost only |
| 8000 | FastAPI | Localhost only |

Azure Network Security Group을 이용하여 접근 권한을 설정한다.

1883 및 8000 포트는 외부 네트워크에 직접 공개하지 않는다.

## 3. Required Packages

```bash
sudo apt update

sudo apt install -y \
    git \
    curl \
    build-essential \
    mosquitto \
    mosquitto-clients \
    nginx \
    apache2-utils \
    certbot \
    python3-certbot-nginx
```

별도로 Python 3.14 실행 환경을 준비한다.

## 4. Python Environment

프로젝트를 다음 경로에 배치한다.

```text
/home/azureuser/CSI_project
```

다른 사용자 계정이나 프로젝트 경로를 사용하는 경우
systemd 서비스 파일의 User, Group, WorkingDirectory,
ExecStart 항목을 함께 변경해야 한다.

```bash
cd ~/CSI_project

python3.14 -m venv .venv
source .venv/bin/activate

python -m pip install -r requirements.txt
```

## 5. MQTT Broker Configuration

설정 파일:

```text
deploy/mosquitto/csi.conf
deploy/mosquitto/acl.example
```

MQTT 사용자를 생성한다.

```bash
sudo mosquitto_passwd -c /etc/mosquitto/passwd csi_user
sudo mosquitto_passwd /etc/mosquitto/passwd csi_device
```

-c 옵션은 최초 비밀번호 파일 생성 시에만 사용한다.
기존 비밀번호 파일이 존재하면 -c 옵션을 사용하지 않는다.

ACL 설정 파일을 복사한다.

```bash
sudo cp deploy/mosquitto/acl.example /etc/mosquitto/acl
```

MQTT TLS 통신에 필요한 인증서 및 개인키를 준비한다.

```text
/etc/mosquitto/certs/ca.crt
/etc/mosquitto/certs/server.crt
/etc/mosquitto/certs/server.key
```

서버 인증서의 SAN은 ESP32가 접속하는 서버 IP 또는
도메인과 일치해야 한다.

ESP32 펌웨어에는 해당 서버 인증서를 검증할 수 있는
공개 CA 인증서를 적용한다.

Mosquitto가 필요한 파일을 읽을 수 있도록 소유권 및
접근 권한을 설정한 후 설정 파일을 적용한다.

```bash
sudo cp deploy/mosquitto/csi.conf \
    /etc/mosquitto/conf.d/csi.conf

sudo systemctl enable mosquitto
sudo systemctl restart mosquitto
sudo systemctl status mosquitto
```

## 6. Python Service Configuration

환경변수 설정 파일을 생성한다.

```bash
sudo install -d -m 700 /etc/csi

sudo install -m 600 \
    deploy/systemd/worker.env.example \
    /etc/csi/worker.env

sudo nano /etc/csi/worker.env
```

MQTT_PASSWORD 항목에 실제 csi_user 비밀번호를 입력한다.

서비스 설정 파일을 복사한다.

```bash
sudo cp deploy/systemd/csi-worker.service \
    /etc/systemd/system/

sudo cp deploy/systemd/csi-api.service \
    /etc/systemd/system/
```

서비스 등록 및 실행:

```bash
sudo systemctl daemon-reload

sudo systemctl enable --now csi-worker
sudo systemctl enable --now csi-api
```

서비스 상태 확인:

```bash
systemctl is-active mosquitto csi-worker csi-api
```

로그 확인:

```bash
sudo journalctl -u csi-worker -f
sudo journalctl -u csi-api -f
```

## 7. HTTPS Certificate

서버의 공개 IP에 연결되는 DNS 도메인을 설정한다.

Let's Encrypt 인증서를 발급하기 위해 HTTP 포트와
ACME Challenge 경로를 준비한다.

```bash
sudo mkdir -p /var/www/letsencrypt/.well-known/acme-challenge
```

Nginx에 HTTP 전용 임시 설정을 먼저 적용하여
ACME Challenge 경로에 외부에서 접근할 수 있도록 한다.

이후 인증서를 발급한다.

```bash
sudo certbot certonly --webroot \
    -w /var/www/letsencrypt \
    -d YOUR_SERVER_HOST
```

인증서 발급 이후 최종 HTTPS 설정을 적용한다.

## 8. Nginx Configuration

설정 템플릿:

```text
deploy/nginx/csi-app.conf.example
```

YOUR_SERVER_HOST를 실제 서버 도메인으로 변경한다.

Basic Authentication 사용자 파일을 생성한다.

```bash
sudo htpasswd -c -B /etc/nginx/.htpasswd csi_admin

sudo chown root:www-data /etc/nginx/.htpasswd
sudo chmod 640 /etc/nginx/.htpasswd
```

웹 애플리케이션 배포 디렉터리를 생성한다.

```bash
sudo mkdir -p /var/www/csi-app
```

Nginx 설정 파일을 적용한다.

```bash
sudo cp deploy/nginx/csi-app.conf.example \
    /etc/nginx/sites-available/csi-app

sudo ln -s /etc/nginx/sites-available/csi-app \
    /etc/nginx/sites-enabled/csi-app
```

기존 기본 사이트와 listen 설정이 충돌하지 않는지 확인한다.

```bash
sudo nginx -t
sudo systemctl reload nginx
```

## 9. Flutter Web Deployment

로컬 개발 환경에서 서버 주소를 설정한다.

```text
mobile_app/lib/config/server_config.dart
```

Flutter Web을 빌드한다.

```powershell
cd mobile_app
flutter pub get
flutter build web --release
```

빌드 결과물 전체를 서버의 다음 디렉터리에 배포한다.

```text
/var/www/csi-app/
```

Nginx 실행 계정이 배포 파일을 읽을 수 있도록
파일 및 디렉터리 권한을 설정한다.

## 10. System Verification

서비스 상태 확인:

```bash
systemctl is-active \
    nginx mosquitto csi-worker csi-api
```

내부 API 확인:

```bash
curl http://127.0.0.1:8000/status
```

ESP32에서 분석 가능한 CSI 데이터가 수신된 이후
최신 분석 결과가 JSON 형식으로 반환되어야 한다.

외부 웹 접속 확인:

```text
https://YOUR_SERVER_HOST
```

다음 항목을 확인한다.

- 사용자 인증 동작
- 실시간 재실 상태 갱신
- WebSocket 연결
- 재실 이력 및 통계 조회
- 경비 모드 활성화 및 해제
- 시스템 설정 저장
- 스마트폰 외부 네트워크 접속

인증서 자동 갱신 테스트:

```bash
sudo certbot renew --dry-run
```

인증서 갱신 후 Nginx가 새 인증서를 사용하도록
reload deploy hook을 구성한다.

## 11. Service Management

```bash
sudo systemctl restart csi-worker
sudo systemctl restart csi-api
sudo systemctl restart mosquitto
sudo systemctl reload nginx
```

## 12. Security Notes

- 실제 인증 정보는 Git 저장소에 포함하지 않는다.
- TLS 및 SSH 개인키는 외부에 공개하지 않는다.
- MQTT 사용자별 Topic 접근 권한을 제한한다.
- 내부 MQTT 및 FastAPI 포트를 외부에 공개하지 않는다.
- 서버 및 패키지의 보안 업데이트를 적용한다.
- 클라우드 서버 사용 종료 시 비용 발생 여부를 확인한다.

본 문서는 기존 프로젝트의 Azure 배포 환경을 기반으로
작성된 구성 가이드이다.

인증서 발급, 파일 권한, DNS, 방화벽, Python 설치 등은
실제 서버 환경에 맞게 추가 설정해야 한다.