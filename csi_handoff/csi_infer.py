#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""CSI 재실감지 추론 모듈 — 서버/UI 쪽이 쓰는 인터페이스. 모델을 바꿔도 입출력은 그대로.

상태 3가지: empty(빈방) / still(사람이 머묾: 앉거나 누움, 폰 보기) / walk(걸어 다님).

빈방 보정이 핵심이다. 특징을 '그 방의 빈방' 대비로 바꿔 판단하므로, 방이 바뀌거나 방 안 물건(문, 의자, 이불)이
움직여 빈방 자체가 달라지면 다시 보정해야 한다. 보정이 오래되면 빈방을 still 로 잘못 보는 쪽으로 틀린다.
walk 로는 안 틀리게 2단계로 설계했다(walk 판단은 보정에 거의 안 흔들리는 움직임 특징만 씀, TwoStage 참고).
권장 = 방이 확실히 비는 순간마다 다시 보정 (예: 앱 '외출/경비 시작' -> 나갈 시간 준 뒤 60초 보정).

  1) 빈방 보정 (방 비우고 90초 = 보드 재접속 시간 + 실데이터 60초)
     python csi_infer.py -p COM5 --calibrate baseline.json
  2) 실행
     python csi_infer.py -p COM5 --baseline baseline.json
     python csi_infer.py --replay calib.csv --calibrate baseline.json      # 보드 없이 보정
     python csi_infer.py --replay empty.csv still.csv walk.csv --loop     # 20Hz 재생 (UI 개발용)
     python csi_infer.py --selfcheck

입력: ESP32 시리얼 한 줄  CSI_DATA,...,"[im0,re0,im1,re1,...]"  (csi_record.py CSV 의 한 줄과 동일)
출력: 윈도우마다 dict 1개 (CLI 는 JSON 한 줄씩 stdout)
  {"ts": 1764260000.123, "state": "still", "confidence": 0.93,
   "probs": {"empty": 0.05, "still": 0.93, "walk": 0.02}, "model": "two_stage-20261128-..."}
  - 첫 결과는 win 패킷(30초) 쌓인 뒤, 이후 step 패킷(5초)마다 1개 (값은 모델에 들어 있음).
  - 손상 줄/길이 다른 패킷은 조용히 버림. state 값 = 학습 때 라벨.
  - 시리얼 포트를 열면 보드가 재부팅될 수 있고 첫 5초는 게인이 안정되기 전이라 보정/판정 둘 다 버림.

파이썬 서버에서:
  from csi_infer import Detector, calibrate
  json.dump(calibrate(lines_60s), open('baseline.json', 'w'))   # UI '빈방 보정' 버튼
  det = Detector('csi_model.pkl', 'baseline.json')
  r = det.feed(line)        # 대부분 None, 윈도우 찰 때만 dict
  if r: push_to_ui(r)

모델 교체: csi_model.pkl (+특징이 바뀌었으면 이 파일도) 덮어쓰기. 특징이 바뀌면 보정도 다시.
설치: pip install numpy scikit-learn joblib pyserial   (모델 만든 sklearn 버전과 맞추기, 다르면 경고)
"""
import sys, csv, json, time, argparse
from collections import deque
import numpy as np

MODEL = 'csi_model.pkl'
BASELINE = 'baseline.json'
BAUD = 921600
FS = 20.0  # 펌웨어 ping 주파수. ponytail: 실제 패킷 간격 흔들림(18-77ms) 무시, Doppler 정밀도 필요하면 local_timestamp로 리샘플링
SKIP = 100  # 부팅 직후 패킷 100개(5초)는 게인 기준 잡기 전 상태(app_main.c CONFIG_GAIN_CONTROL) -> 버림
FEATURES = ['amp_std', 'dop_5-10', 'lh_ratio', 'fp_dist']
# 움직임 단계(walk 판단). 고른 기준(2026-11-28): 걷기일 때 환경마다 같은 방향으로 움직이고(envA·zip 2환경),
# 보정이 오래돼도 빈방 값이 walk 쪽으로 안 감. fade_decorr·doppler_hz·dop_2-5 등은 이 둘 중 하나를 못 지켜서 뺌.
MOTION = FEATURES[:-1]
PRESENCE = ['fp_dist']   # 재실 단계(still vs empty). 빈방 고정 채널과 다른 정도
N_SCALAR = len(FEATURES) - 1  # fp_dist 는 보정 '모양'과 비교해야 해서 normalize() 에서 계산


def parse_line(line):
    """시리얼/CSV 한 줄 -> data 배열(list[int]), CSI 줄이 아니거나 손상이면 None."""
    i = line.find('CSI_DATA')
    if i == -1:
        return None
    try:
        arr = json.loads(next(csv.reader([line[i:]]))[-1])
    except (json.JSONDecodeError, IndexError, StopIteration):
        return None
    return arr if isinstance(arr, list) else None


def to_complex(data):
    """[im0,re0,im1,re1,...] -> subcarrier별 복소 CSI (csi_quality.load_amplitude 와 같은 규칙)."""
    a = np.asarray(data, float)
    return a[1::2] + 1j * a[0::2]


def load_csi(lines, n_sc=None):
    """줄들(파일/리스트/제너레이터) -> 복소 CSI [패킷 x n_sc]. 손상 줄 버림, n_sc 없으면 최빈 길이."""
    rows = [d for d in map(parse_line, lines) if d is not None]
    if not rows:
        return np.empty((0, n_sc or 0), complex)
    L = 2 * n_sc if n_sc else max(set(map(len, rows)), key=[len(r) for r in rows].count)
    return np.array([to_complex(d) for d in rows if len(d) == L]).reshape(-1, L // 2)


def phys_k(idx, n_sc=64):
    """FFT 순서 인덱스(0..31, 32..63) -> 물리 subcarrier 번호(0..31, -32..-1)."""
    idx = np.asarray(idx)
    return np.where(idx < n_sc // 2, idx, idx - n_sc)


def active_sc(csi):
    """평균 진폭 > 0.5 인 칸(DC·보호대역 제외)을 물리 순서로 정렬한 인덱스."""
    idx = np.where(np.abs(csi).mean(0) > 0.5)[0]
    return idx[np.argsort(phys_k(idx, csi.shape[1]))]


def sanitize(h, k):
    """패킷마다 CFO(공통 위상)와 STO(주파수에 비례하는 위상 기울기) 제거.
    unwrap 대신 이웃 칸 복소곱의 진폭가중 각도로 기울기 추정 -> 깊은 페이딩 칸에 덜 흔들림.
    ESP32 데이터는 음/양 대역 절반 사이에 ~180도 고정 오프셋이 있어(샘플에서 확인) 공통 위상은 절반마다 따로 뺌."""
    adj = np.diff(k) == 1  # 바로 옆 칸 쌍만 (DC 틈 제외)
    slope = np.angle((h[:, 1:] * h[:, :-1].conj())[:, adj].sum(1))
    h = h * np.exp(-1j * slope[:, None] * k[None])
    for half in (k < 0, k > 0):
        h[:, half] *= np.exp(-1j * np.angle(h[:, half].sum(1)))[:, None]
    return h


def features(csi, active, fs=FS):
    """[win x n_sc] 복소 CSI -> 원시 특징 = 스칼라 3개(FEATURES 앞 3개) + 창 평균 진폭 '모양'(활성 SC 수만큼).
    학습/추론 공용, 바꾸면 모델 재학습. 대역 전체 요약값이라 subcarrier 하드코딩 없음(방 바뀌어도 의미 유지)."""
    k = phys_k(active, csi.shape[1])
    h = csi[:, active]
    amp = np.abs(h)
    W = len(amp)
    hs = sanitize(h, k)
    S = (np.abs(np.fft.fft(hs - hs.mean(0), axis=0)) ** 2).mean(1)  # 정지 경로(평균) 뺀 위상 Doppler 스펙트럼
    f = np.abs(np.fft.fftfreq(W, 1 / fs))
    fr = np.fft.rfftfreq(W, 1 / fs)
    A = np.abs(np.fft.rfft((amp - amp.mean(0)) * np.hanning(W)[:, None], axis=0)) ** 2  # 진폭 시간 변화 스펙트럼 [주파수 x SC]
    band = lambda a, b: A[(fr > a) & (fr <= b)].sum(0)
    z = (amp - amp.mean(1, keepdims=True)) / (amp.std(1, keepdims=True) + 1e-9)  # 패킷마다 정규화 -> 게인 변화 지움
    return np.r_[
        amp.std(0).mean(),                                      # amp_std: 진폭 시간 흔들림 크기
        S[f > 5].sum() / (S[f > 0.25].sum() + 1e-9),            # dop_5-10: 위상 변화 중 빠른 성분 비율 (걸으면 저역이 늘어 작아짐)
        np.median(band(0.1, 2) / (band(5, 10) + 1e-9)),         # lh_ratio: 사람 움직임(저역)/양자화 잡음(고역). 잡음 크기 바뀌어도 유지
        z.mean(0)]                                              # 모양: 고정 채널(지문). fp_dist 계산용


def windows(csi, active, win, step):
    """[패킷 x n_sc] -> 윈도우별 원시 특징 [n_win x (7 + 활성 SC 수)]. Detector 와 같은 정렬(0, step, 2step..)."""
    return np.array([features(csi[i:i + win], active)
                     for i in range(0, len(csi) - win + 1, step)]).reshape(-1, N_SCALAR + len(active))


def fp_dist(shapes, ref):
    """1 - 상관(창 평균 모양, 빈방 모양). 0 = 빈방과 같은 고정 채널, 머무는 사람이 있으면 커짐."""
    S = np.atleast_2d(shapes)
    Sc, rc = S - S.mean(1, keepdims=True), np.asarray(ref) - np.mean(ref)
    return 1 - (Sc @ rc) / (np.linalg.norm(Sc, axis=1) * np.linalg.norm(rc) + 1e-12)


def baseline(csi, m):
    """빈방 CSI -> 보정 dict = 스칼라 특징 중앙값 + 빈방 평균 모양 + 빈방 창들이 그 모양에서 벗어나는 정도(fp) 중앙값."""
    R = windows(csi, m['active'], m['win'], 10)  # 0.5초 간격으로 촘촘히 -> 30초 창 모델도 60초면 충분
    if len(R) < 10:
        raise ValueError(f'보정 데이터 부족: 창 {len(R)}개 < 10 (빈방 {m["win"] / FS + 5:.0f}초 이상 필요, 60초 권장)')
    shape = R[:, N_SCALAR:].mean(0)
    return {'median': np.median(R[:, :N_SCALAR], 0).tolist(), 'shape': shape.tolist(),
            'fp': float(np.median(fp_dist(R[:, N_SCALAR:], shape))), 'features': FEATURES, 'n_windows': len(R)}


def normalize(raw, base):
    """원시 특징(1개 또는 [창 x ..]) + 보정 dict -> FEATURES 순서 '빈방 대비 log 비율' (0 = 빈방과 같음).
    방·공유기 거리·게인이 달라도 기준이 같이 따라감."""
    R = np.atleast_2d(raw)
    sc = np.log((R[:, :N_SCALAR] + 1e-3) / (np.asarray(base['median']) + 1e-3))
    fp = np.log((fp_dist(R[:, N_SCALAR:], base['shape']) + 1e-4) / (base['fp'] + 1e-4))
    out = np.c_[sc, fp]
    return out[0] if np.ndim(raw) == 1 else out


class TwoStage:
    """2단계 판정 (sklearn 처럼 fit / predict_proba / predict / classes_).
    움직임 단계: walk 인지 -> MOTION 특징만. 보정이 오래돼 빈방 고정 채널이 바뀌어도 이 값들은 walk 쪽으로 안 감.
    재실 단계: walk 가 아니면 still 인지 empty 인지 -> fp_dist(빈방 고정 채널과 다른 정도).
    p(walk)=M, p(still)=(1-M)P, p(empty)=(1-M)(1-P). 라벨은 empty/still/walk 여야 함."""
    classes_ = np.array(['empty', 'still', 'walk'])

    def __init__(self, motion=MOTION, presence=PRESENCE):
        self.mi = [FEATURES.index(f) for f in motion]
        self.pi = [FEATURES.index(f) for f in presence]

    def fit(self, X, y):
        from sklearn.linear_model import LogisticRegression
        from sklearn.pipeline import make_pipeline
        from sklearn.preprocessing import StandardScaler
        y = np.asarray(y)
        lr = lambda: make_pipeline(StandardScaler(), LogisticRegression(max_iter=2000, class_weight='balanced'))
        self.m = lr().fit(X[:, self.mi], y == 'walk')
        nw = y != 'walk'
        self.p = lr().fit(X[nw][:, self.pi], y[nw] == 'still')
        return self

    def predict_proba(self, X):
        X = np.atleast_2d(X)
        M = self.m.predict_proba(X[:, self.mi])[:, 1]
        P = self.p.predict_proba(X[:, self.pi])[:, 1]
        return np.c_[(1 - M) * (1 - P), (1 - M) * P, M]

    def predict(self, X):
        return self.classes_[self.predict_proba(X).argmax(1)]


def load_model(model=MODEL):
    if isinstance(model, dict):
        return model
    import joblib, sklearn
    m = joblib.load(model)
    if m.get('sklearn') not in (None, sklearn.__version__):
        print(f'[경고] 모델은 sklearn {m["sklearn"]}로 만들어짐, 현재 {sklearn.__version__}', file=sys.stderr)
    return m


def calibrate(lines, model=MODEL):
    """빈방 60초의 줄들 -> 보정 dict (json 저장해서 Detector 에 넘김)."""
    m = load_model(model)
    return baseline(load_csi(lines, m['n_sc'])[SKIP:], m)


class Detector:
    """줄을 하나씩 넣으면 step 패킷마다 판정 dict 반환. baseline = 보정 파일 경로/dict."""

    def __init__(self, model=MODEL, baseline=BASELINE, skip=SKIP):
        m = load_model(model)
        self.skip = skip
        self.clf, self.win, self.step = m['clf'], m['win'], m['step']
        self.n_sc, self.active = m['n_sc'], np.asarray(m['active'])
        self.name = m.get('name', 'unknown')
        self.labels = [str(c) for c in self.clf.classes_]
        if isinstance(baseline, str):
            try:
                with open(baseline, encoding='utf-8') as f:
                    baseline = json.load(f)
            except FileNotFoundError:
                raise FileNotFoundError(f'{baseline} 없음 -> 빈방에서 먼저: python csi_infer.py -p COM5 --calibrate {baseline}') from None
        if baseline.get('features') != FEATURES or 'shape' not in baseline:
            raise ValueError('보정 파일이 이 모듈과 다른 형식(옛 모델용) -> 빈방에서 --calibrate 다시')
        self.base = baseline
        self.buf = deque(maxlen=self.win)
        self.since = 0

    def feed(self, line):
        data = parse_line(line) if isinstance(line, str) else line
        if data is None or len(data) != 2 * self.n_sc:
            return None
        if self.skip > 0:
            self.skip -= 1
            return None
        self.buf.append(to_complex(data)); self.since += 1
        if len(self.buf) < self.win or self.since < self.step:
            return None
        self.since = 0
        x = normalize(features(np.array(self.buf), self.active), self.base)
        p = self.clf.predict_proba(x[None])[0]
        k = int(p.argmax())
        return {'ts': round(time.time(), 3), 'state': self.labels[k], 'confidence': round(float(p[k]), 3),
                'probs': {l: round(float(v), 3) for l, v in zip(self.labels, p)}, 'model': self.name}


def emit(r):
    if r:
        print(json.dumps(r, ensure_ascii=False), flush=True)


def read_serial(port, seconds=float('inf')):
    import serial
    with serial.Serial(port, BAUD, timeout=1) as ser:
        t0 = time.time()
        while time.time() - t0 < seconds:
            yield ser.readline().decode('latin1', 'ignore')


def read_files(paths, loop=False, fast=True):
    """녹화 CSV 줄을 흘려보냄. fast=False 면 20Hz 속도로 (보드가 있는 것처럼). 재생 파일은 stderr 로 알림."""
    while True:
        for p in paths:
            print(f'# replay {p}', file=sys.stderr, flush=True)
            with open(p, encoding='latin1') as f:
                for line in f:
                    yield line
                    if not fast:
                        time.sleep(1 / FS)
        if not loop:
            return


def selfcheck():
    line = 'CSI_DATA,1,00:00:00:00:00:00,-60,11,1,7,0,1,1,0,0,0,1,-96,0,11,0,123,0,83,1,4,0,"[3,4,-12,5]"'
    assert parse_line(line) == [3, 4, -12, 5]
    assert parse_line(line.replace('-12,', ',')) is None      # ,, 손상 줄
    assert parse_line('I (123) wifi: connected') is None      # 부팅 로그
    assert np.allclose(to_complex([3, 4, -12, 5]), [4 + 3j, 5 - 12j])
    assert load_csi([line, 'junk', line]).shape == (2, 2)

    # 합성 채널: 고정 다중경로 3개 x 패킷마다 랜덤 CFO/STO + 잡음.
    # still = 머무는 사람 반사 경로 1개 추가(고정), walk = 4Hz Doppler 로 움직이는 반사 경로 1개
    rng = np.random.default_rng(0)
    k = phys_k(np.arange(64)); df = 312.5e3
    def sess(kind, n=40):
        rows = []
        for i in range(n):
            H = sum(a * np.exp(-2j * np.pi * k * df * tau) for a, tau in [(1, 0), (0.6, 30e-9), (0.4, 70e-9)])
            if kind == 'still':
                H = H + 0.5 * np.exp(-2j * np.pi * k * df * 55e-9)
            if kind == 'walk':
                H = H + 0.5 * np.exp(2j * np.pi * (4 * i / FS - k * df * 40e-9))
            H = 10 * H * np.exp(1j * (rng.uniform(-np.pi, np.pi) + rng.normal(0, 0.1) * k))
            H[k > 0] *= -1  # 실제 ESP32처럼 양쪽 대역 절반 사이 180도 오프셋
            H = H + rng.normal(0, 0.1, 64) + 1j * rng.normal(0, 0.1, 64)
            H[(k == 0) | (np.abs(k) > 26)] = 0
            rows.append(H)
        return np.array(rows)
    act = active_sc(sess('empty'))
    assert len(act) == 52 and list(phys_k(act)[:2]) == [-26, -25], act
    assert features(sess('empty'), act).shape == (N_SCALAR + 52,)
    raw = {c: features(sess(c), act) for c in ('empty', 'still', 'walk')}
    assert raw['walk'][FEATURES.index('dop_5-10')] < 0.2 < raw['empty'][FEATURES.index('dop_5-10')], raw
    # ^ 4Hz 경로 에너지가 5Hz 아래에 몰려야 (CFO/STO 제거가 되었다는 뜻), 빈방은 잡음뿐이라 고르게 퍼짐

    # 빈방 보정: 신호 세기가 3배인 다른 환경이어도 '빈방 대비' 값은 같아야
    m = {'active': act, 'win': 40, 'step': 20}
    calm = sess('empty', 240)
    b1, b3 = baseline(calm, m), baseline(3 * calm, m)
    walk = sess('walk')
    assert np.allclose(normalize(features(walk, act), b1), normalize(features(3 * walk, act), b3), atol=0.05)
    F = {c: dict(zip(FEATURES, normalize(raw[c], b1))) for c in raw}
    assert abs(F['empty']['amp_std']) < 0.3 and abs(F['empty']['fp_dist']) < 1.5, F['empty']   # 빈방은 0 근처
    assert F['still']['fp_dist'] > 3 and F['walk']['amp_std'] > 0.3, (F['still'], F['walk'])   # 머묾 = 모양, 걷기 = 흔들림

    # 2단계 모델: 합성 창으로 학습 -> 새 세션 판정
    X = np.vstack([normalize(windows(sess(c, 200), act, 40, 20), b1) for c in ('empty', 'still', 'walk')])
    y = np.repeat(['empty', 'still', 'walk'], len(X) // 3)
    clf = TwoStage().fit(X, y)
    for c in ('empty', 'still', 'walk'):
        assert (clf.predict(normalize(windows(sess(c, 120), act, 40, 20), b1)) == c).mean() > 0.8, c
    assert np.allclose(clf.predict_proba(X).sum(1), 1)

    class Dummy:  # predict_proba 흉내
        classes_ = np.array(['empty', 'still', 'walk'])
        def predict_proba(self, X): return np.array([[0.1, 0.8, 0.1]])
    det = Detector({'clf': Dummy(), 'win': 4, 'step': 2, 'n_sc': 64, 'active': act}, b1, skip=3)
    data = np.ravel(np.c_[calm[0].imag, calm[0].real]).round().astype(int).tolist()  # [im0,re0,...]
    out = [det.feed(data) for _ in range(11)][3:]             # 처음 3개는 부팅 직후라 버림
    assert [i for i, r in enumerate(out) if r] == [3, 5, 7]   # win 찬 뒤 첫 결과, 이후 step마다
    assert out[3]['state'] == 'still' and out[3]['probs'] == {'empty': 0.1, 'still': 0.8, 'walk': 0.1}
    assert det.feed(line) is None                             # 길이 다른 패킷 무시
    try:
        Detector({'clf': Dummy(), 'win': 4, 'step': 2, 'n_sc': 64, 'active': act}, {'median': [0] * 8, 'features': FEATURES})
        raise AssertionError('옛 형식 보정 파일을 받아들이면 안 됨')
    except ValueError:
        pass
    print('selfcheck OK')


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('-p', '--port', help='시리얼 포트 (예: COM5)')
    ap.add_argument('--replay', nargs='+', metavar='CSV', help='녹화 파일 재생')
    ap.add_argument('--calibrate', metavar='OUT.json', help='빈방 보정 파일 만들기 (방 비우고 실행)')
    ap.add_argument('--baseline', default=BASELINE, help='빈방 보정 파일')
    ap.add_argument('--seconds', type=float, default=90,
                    help='시리얼 보정 녹화 시간(초). 포트 열면 보드가 재부팅돼 WiFi 재접속에 10~20초 걸려서 90초 (실데이터 60초분)')
    ap.add_argument('--loop', action='store_true', help='재생 무한 반복')
    ap.add_argument('--fast', action='store_true', help='재생 대기 없이 최대 속도')
    ap.add_argument('--model', default=MODEL)
    ap.add_argument('--selfcheck', action='store_true')
    a = ap.parse_args()
    if a.selfcheck:
        selfcheck(); sys.exit()
    if not (a.port or a.replay):
        ap.error('-p 포트, --replay 파일, --selfcheck 중 하나 필요')
    if a.calibrate:
        if a.port:
            print(f'빈방 보정 {a.seconds:.0f}초: 방을 비워주세요', file=sys.stderr, flush=True)
        b = calibrate(read_serial(a.port, a.seconds) if a.port else read_files(a.replay), a.model)
        with open(a.calibrate, 'w', encoding='utf-8') as f:
            json.dump(b, f, indent=1)
        print(f'보정 저장: {a.calibrate} (창 {b["n_windows"]}개)', file=sys.stderr)
    else:
        try:
            det = Detector(a.model, a.baseline)
        except (FileNotFoundError, ValueError) as e:
            sys.exit(str(e))
        for line in (read_serial(a.port) if a.port else read_files(a.replay, a.loop, a.fast)):
            emit(det.feed(line))
