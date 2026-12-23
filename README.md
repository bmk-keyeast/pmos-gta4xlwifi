# gta4xlwifi 메인라인 리눅스 (Fedora / Arch)

**Samsung Galaxy Tab S6 Lite Wi-Fi** (SM-P610, `gta4xlwifi`, Exynos 9611)에
메인라인 Linux 7.3과 GNOME(Wayland)을 올린다. USB 호스트/가젯 전환(OTG) 패치가 들어 있다.

> ⚠️ **이 브랜치의 이미지는 실기에서 부팅해본 적이 없다.** 확인한 것은 빌드와 CI 시험까지다.

이 문서는 `usb-otg` 브랜치용이다. 이전의 postmarketOS 포팅은
[`main` 브랜치](https://github.com/bmk-keyeast/pmos-gta4xlwifi/tree/main)에 그대로 있다.

## 상태 (2026-12-23)

| 항목 | 상태 |
|---|---|
| `boot.img` (Fedora/Arch 공용) | 빌드, 헤더, 커널 설정, 모듈 구성 확인 |
| Fedora 44 rootfs | 컨테이너에서 부팅, GNOME Shell 50 실행 확인 |
| Arch Linux ARM rootfs | 컨테이너에서 부팅, GNOME Shell 51 실행 확인 |
| USB OTG | 빌드와 고장 상황 시험까지. **실제 전압은 재보지 않음** |
| 태블릿에서 부팅, 화면, GPU, Wi-Fi | ❌ 미확인 |
| 내장 스피커, 마이크 | 안 됨 |

기반 커널 포트는 다른 사람들이 SM-P610과 SM-P615 실기에서 돌렸다고 밝힌 것이다.
기능별 내용은 [distro/README.md](distro/README.md#무엇이-되나)에 있다.

## 받기와 설치

1. [성공한 `distro` 빌드](https://github.com/bmk-keyeast/pmos-gta4xlwifi/actions/workflows/distro.yml?query=branch%3Ausb-otg+is%3Asuccess)
   중 맨 위를 열고 Artifacts에서 받는다. GitHub 로그인이 필요하고 90일 뒤 지워진다.
2. [설치 안내](distro/README.md)를 따른다. microSD에 설치하면 안드로이드 데이터가 남는다.
3. USB 메모리나 키보드를 꽂기 전에 **[OTG 첫 확인 절차](otg/README.md#첫-확인-절차)**를 먼저 한다.
   태블릿이 5 V를 직접 내보내는 기능이다.

## 구조

| 경로 | 내용 |
|---|---|
| [`distro/`](distro/README.md) | Fedora/Arch rootfs와 boot.img 빌드, 설치 안내 |
| [`otg/`](otg/README.md) | USB OTG 패치, 진단용 테스트 이미지, 고장 상황 시험 |
| [`docs/local/findings/`](docs/local/findings/) | 조사와 측정 기록 |
| `.github/workflows/` | 위 이미지를 만드는 GitHub Actions |
| `packages/`, `downstream/`, `scripts/`, `HANDOFF.md`, `SETUP.md` | 이전 postmarketOS 작업. 여기서는 쓰지 않는다 |

## 출처

- Linux 7.3 포트: [Fabio-San/gta4xlwifi-mainline-pmos](https://github.com/Fabio-San/gta4xlwifi-mainline-pmos)(P610),
  [arhammahajan/gta4xl-linux](https://github.com/arhammahajan/gta4xl-linux)(P615, Fedora + GNOME 선례)
- Wi-Fi/블루투스 드라이버, 센서 펌웨어, OTG 레지스터 값:
  [LineageOS/android_kernel_samsung_gta4xl](https://github.com/LineageOS/android_kernel_samsung_gta4xl)
- 부트로더: [uniLoader](https://github.com/ivoszbg/uniLoader)

## 라이선스

커널 패치 GPL-2.0 · 문서 CC BY-SA 4.0
