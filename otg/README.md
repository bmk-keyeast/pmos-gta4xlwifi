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
(clang, lld, llvm, flex, bison, bc, libelf, libssl, mkbootimg, 정적 arm64 busybox 필요):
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
- 과전류, 단락, 과전압이 잡히면 끄고, 케이블을 뺄 때까지 다시 시도하지 않는다.
- 절전, 재부팅, 드라이버 제거 때 5 V를 끈다.

## 지원하지 않는 것
USB PD, 꽂은 채 충전(전원 공급형 허브), E-marker 케이블용 VCONN, USB 3, USB killer 검사.

## 첫 테스트 순서
준비: USB-C OTG 어댑터, USB 전류계, USB 메모리나 유선 키보드.

1. 지금 `boot` 파티션을 백업한다. recovery에서:
   `adb pull /dev/block/by-name/boot boot-backup.img`
2. fastbootd에서 `fastboot flash boot boot-otgtest-UNTESTED.img`, 이어서 `fastboot reboot`.
   `dtbo`는 건드리지 않는다. 바깥 DTB가 다운스트림 것이라 stock dtbo와 맞는다
   (no-op dtbo로도 될 것으로 보지만 🟡 추정).
3. 아무것도 꽂지 않고 화면에서 `OTGTEST: Type-C driver OK`를 확인한다.
   `FAILED`면 I2C 배선 추정이 틀렸을 가능성이 크다. 여기서 멈추고 6번으로 간다.
4. OTG 어댑터에 전류계만 꽂는다. `role=host`가 뜨고 약 5.1 V여야 한다. 빼면 0 V, `role=device`.
   5.5 V를 넘거나 뺐는데도 전압이 남으면 중단한다.
5. USB 메모리: `sda: read 8 MiB OK`. 키보드: 화면 셸에 글자가 찍힌다.
   그다음 PC에 꽂아 `udc=configured`와 시리얼 포트를 확인한다.
6. 볼륨 위로 재부팅하면서 recovery로 들어가 로그를 뺀다:
   `adb pull /sys/fs/pstore/console-ramoops-0`.
   전원 버튼을 길게 눌러 강제로 끄면 로그가 사라진다.
7. 되돌리기: `fastboot flash boot boot-backup.img`.
