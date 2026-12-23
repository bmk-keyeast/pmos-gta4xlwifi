# USB 호스트/가젯 전환 (SM-P610 / SM-P615)

> **실기에서 한 번도 돌려보지 않았다.** 태블릿 충전 칩의 5 V 출력을 켜는 코드라서,
> 첫 테스트는 아래 순서를 지킬 것.

메모리, 키보드, 허브를 꽂으면 태블릿이 호스트가 되어 5 V를 공급하고,
빼면 가젯(ADB, USB 네트워크)으로 돌아가게 하는 패치다.
조사 내용은 [findings](../docs/local/findings/2026-12-23-usb-otg.md)에 있다.

| 파일 | 내용 |
|---|---|
| `0300-gta4xl-usb-otg.patch` | Type-C 감지 드라이버, 5 V 부스트, PHY 호스트 모드, DTS |
| `usb-host.config` | xHCI, USB 저장장치, HID, FAT/exFAT |
| `prepare.sh` | 고정 커밋의 P610 메인라인 포트를 받아 위 둘을 추가 |
| `make-test-image.sh`, `test-init`, `test-image.config` | 테스트용 boot.img 빌드 |
| `check-test-image.py` | 만든 이미지의 헤더와 내용 검사 |
| `test-failures.sh`, `.c` | 통신 오류와 과전류를 흉내 내서 5 V가 꺼지는지 보는 시험 |

기반은 `main`의 linux-next 패키지가 아니라 Linux 7.3 기반
[Fabio-San/gta4xlwifi-mainline-pmos](https://github.com/Fabio-San/gta4xlwifi-mainline-pmos)다.
USB 가젯과 충전 드라이버가 이미 있는 쪽이라서다.

## 테스트 이미지
푸시할 때마다 GitHub Actions(`usb-otg`)가 `gta4xlwifi-otgtest-UNTESTED`를 만든다.
RAM에서만 도는 진단용이고 postmarketOS를 부팅하지 않는다.
- 내장 저장소(UFS) 드라이버를 뺐고 아무것도 마운트하지 않는다. 소리, GPU, Wi-Fi도 없다.
- 화면에 커널 로그와 `OTGTEST:` 상태 줄이 나온다. USB 키보드가 잡히면 화면 셸에 입력된다.
- PC에 꽂으면 시리얼 포트(윈도우는 COM 포트)가 생기고 root 셸이 열린다.
- **볼륨 위** 버튼을 누르면 warm 재부팅한다. 로그가 ramoops에 남는다.

직접 만들려면 리눅스에서
(clang, lld, llvm, flex, bison, bc, libelf, libssl, lz4, 정적 arm64 busybox 필요):
```sh
sh otg/prepare.sh port
sh otg/make-test-image.sh port ./busybox
python3 otg/check-test-image.py port
```

Fabio-San 포트의 `--persistent` 이미지(설치된 pmOS 부팅용)는 만들지 않는다.
그 저장소에는 빌드 스크립트가 찾는 파일 몇 개와 Wi-Fi 모듈 빌드가 빠져 있다.

## 안전장치
- 외부 전원(VBUS)이 이미 있거나 배터리가 3.5 V 미만이거나 온도 한계면 5 V를 켜지 않는다.
- 5 V를 내보내는 동안은 충전을 끈다.
- 과전류, 단락, 과전압이 잡히면 끄고, 케이블을 뺄 때까지 다시 켜지 않는다.
- 끄는 명령이 통신 오류로 실패하면 꺼질 때까지 0.25초마다 다시 보낸다.
- 절전, 재부팅, 드라이버 제거 때 5 V를 끈다.
- 출력 값(5.1 V, 900 mA)은 삼성 드라이버의 USB OTG 항목과 같다. 메인 전원 칩(PMIC)은 건드리지 않는다.

남는 위험: 커널이 멈추면 이 감시도 멈춘다. 그때 충전 칩의 자체 보호가 어떻게 동작하는지는
❌ 미확인이다.

## 지원하지 않는 것
USB PD, 꽂은 채 충전(전원 공급형 허브), E-marker 케이블용 VCONN, USB 3, USB killer 검사.

## 첫 확인 절차
처음 한 번은 진단용 이미지로 전압부터 잰다. Fedora/Arch의 `boot.img`에도 같은 OTG 코드가 있으니,
이걸 통과하기 전에는 거기서도 USB 장치를 꽂지 않는다(PC 연결은 괜찮다).

**준비물**
- USB-C OTG 어댑터(C 수 → A 암). 피복이 벗겨졌거나 헐거운 것은 쓰지 않는다.
- 전압이 표시되는 USB-A 전류계
- 작은 USB 메모리(지워져도 되는 것)나 유선 키보드
- 배터리 50% 이상

**쓰지 말 것**: 전원이 따로 들어가는 허브, 충전하면서 쓰는 OTG 어댑터, 외장 하드.

### 1. 백업하고 플래시
recovery에서:
```sh
adb pull /dev/block/by-name/boot boot-backup.img
```
fastbootd에서(`dtbo`는 건드리지 않는다):
```sh
fastboot flash boot boot-otgtest-UNTESTED.img
fastboot reboot
```

### 2. 아무것도 꽂지 않고 화면 확인
USB 케이블을 뺀다. 화면에 다음이 나와야 한다.
```
OTGTEST: Type-C driver OK
OTGTEST: role=device udc=...
```
`FAILED to bind`가 나오거나 꽂은 게 없는데 `role=host`면 **멈추고 6번으로 간다.**

### 3. 어댑터와 전류계만 꽂기
전류계를 어댑터에 먼저 끼운 다음 태블릿에 꽂는다. 2~3초 기다린다.

| 볼 것 | 정상 | 바로 뺄 것 |
|---|---|---|
| 화면 | `role=host` | `VBUS source fault`, `Host mode stopped` |
| 전압 | 약 5.1 V (4.75~5.25 V) | 5.5 V 초과, 또는 계속 출렁임 |
| 전류 | 거의 0 A | 아무것도 안 꽂았는데 0.1 A 이상 |
| 태블릿, 어댑터 | 차가움 | 뜨거움, 냄새 |

### 4. 뺐을 때 꺼지는지 확인
어댑터를 뺀다. 화면에 `USB device mode`가 나오고 `role=device`로 돌아와야 한다.
`USB device mode`는 5 V 끄기에 성공한 다음에만 나오는 문구다.

`VBUS off failed`가 나오거나 5초가 지나도 `USB device mode`가 없으면 **멈추고**
아무것도 꽂지 않은 채 6번으로 간다. 정상이면 꽂고 빼기를 5번 반복한다.

### 5. 장치 꽂기
전류계는 끼운 채로 한다.
1. USB 메모리: `sda: read 8 MiB OK`가 나온다. 0.9 A를 넘지 않아야 한다.
2. 유선 키보드: 화면 셸에 글자가 찍힌다.
3. 다 빼고 PC에 연결: `udc=configured`가 나오고 PC에 시리얼 포트(COM 포트)가 생긴다.

### 6. 로그 뽑고 되돌리기
성공해도 로그를 남긴다. **볼륨 위**를 눌러 재부팅하면서 바로 recovery로 들어가:
```sh
adb pull /sys/fs/pstore/console-ramoops-0
```
전원 버튼을 길게 눌러 끄면 로그가 사라진다. 다만 뜨겁거나 냄새가 나면 로그는 포기하고
어댑터를 뺀 뒤 바로 끈다.

그다음 fastbootd에서 `boot-backup.img`(안드로이드)나 `distro`의 `boot.img`(Fedora/Arch)를 플래시한다.
