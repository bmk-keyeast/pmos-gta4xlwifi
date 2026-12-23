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

기반은 `main`의 linux-next 패키지가 아니라 Linux 7.3 기반
[Fabio-San/gta4xlwifi-mainline-pmos](https://github.com/Fabio-San/gta4xlwifi-mainline-pmos)다.
USB 가젯과 충전 드라이버가 이미 있는 쪽이라서다.

## 빌드
리눅스에서 (clang, lld, llvm, flex, bison, bc, libelf, libssl 필요):
```sh
sh otg/prepare.sh port
cd port
python3 scripts/build-upstream.py --slot boot --no-fallback --variant peripherals --persistent
```
푸시할 때마다 GitHub Actions(`usb-otg`)가 커널 `Image`와 DTB까지 빌드한다.
부트 이미지 포장은 CI에서 하지 않으므로 확인되지 않았다.

## 안전장치
- 외부 전원(VBUS)이 이미 있거나 배터리가 3.5 V 미만이거나 온도 한계면 5 V를 켜지 않는다.
- 5 V를 내보내는 동안은 충전을 끈다.
- 과전류, 단락, 과전압이 잡히면 끄고, 케이블을 뺄 때까지 다시 시도하지 않는다.
- 절전, 재부팅, 드라이버 제거 때 5 V를 끈다.

## 지원하지 않는 것
USB PD, 꽂은 채 충전(전원 공급형 허브), E-marker 케이블용 VCONN, USB 3, USB killer 검사.

## 첫 테스트 순서
1. 원래 boot 이미지를 백업하고 Download 모드로 되돌릴 수 있는지 확인한다.
2. 아무것도 꽂지 않고 부팅한다. Wi-Fi SSH로 `dmesg | grep -iE 'gta4xl|dwc3|xhci'`에 오류가 없는지 본다.
3. PC에 꽂아 기존 가젯과 충전이 그대로인지 본다.
4. OTG 어댑터만 꽂고 USB 전류계로 약 5.1 V인지 잰다. 빼면 0 V로 떨어져야 한다.
5. 소비 전류가 작은 USB 메모리나 유선 키보드를 꽂는다. `USB host mode, sourcing VBUS`가 찍히고 장치가 잡혀야 한다.
6. 뺀 뒤 다시 PC에 꽂아 가젯이 돌아오는지 본다.
