# Fedora / Arch Linux + GNOME (SM-P610)

> 2026-12-25에 SM-P610 한 대에서 Fedora 이미지(커밋 5f62eeb)를 내장 저장소에 설치해 확인했다. Arch는 실기 미확인이다.
> CI가 확인하는 것은 빌드, boot.img 구조, rootfs를 컨테이너에서 systemd로 부팅해
> GNOME Shell이 헤드리스로 뜨는지까지다. 그 뒤 커밋은 아래에 따로 적지 않은 한 실기 미확인이다.

메인라인 Linux 7.3과 GNOME(Wayland)이 들어간 이미지다. postmarketOS는 쓰지 않는다.
[USB 호스트/가젯 전환 패치](../otg/README.md)도 들어 있다.

## 받기
GitHub Actions의 `distro` 실행 결과에서 받는다(GitHub 로그인 필요, 90일 뒤 삭제).
| 이름 | 내용 |
|---|---|
| `gta4xlwifi-linux-boot-UNTESTED` | `boot.img`(Fedora/Arch 공용), 모듈, `install-firmware.sh` |
| `gta4xlwifi-fedora-rootfs-UNTESTED` | Fedora 44 rootfs |
| `gta4xlwifi-arch-rootfs-UNTESTED` | Arch Linux ARM rootfs |

boot와 rootfs는 **같은 실행**에서 받은 것끼리 쓴다. 커널 모듈이 짝이 맞아야 한다.
rootfs는 7-Zip으로 `.img.xz`를 풀어서 `.img`로 쓴다.

## 무엇이 되나
SM-P610에서 직접 확인한 것: ✅ GNOME(Wayland, Panfrost) 부팅, 터치, Wi-Fi, 충전 표시,
화면 끄기, 전원 버튼으로 절전하고 깨어나기, Waydroid. 🟡 블루투스는 장치가 잡히는 것까지.

아래 표는 같은 커널 패치로 다른 사람이 실기에서 확인했다고 적은 내용이다.
| 기능 | SM-P615 (arhammahajan, Fedora 44 + GNOME 50) | SM-P610 |
|---|---|---|
| KMS, Panfrost GPU | 됨 | 됨 (Fabio-San, XFCE/Xorg) |
| Wayland | 됨 (GNOME) | 됨 (Fabio-San 저장소 이슈 1, KDE). GNOME은 보고 없음 |
| 터치, 배터리, 충전 | 됨 | 됨 |
| Wi-Fi | 됨 (WPA3 포함) | 됨 |
| 블루투스 | 됨 | 보고 없음 |
| 화면 자동 회전 | 됨 | 보고 없음 |
| 내장 스피커, 마이크 | 안 됨 | 이 이미지에서는 안 됨 (드라이버 소스가 공개돼 있지 않음) |
| 카메라, 동영상 하드웨어 디코딩 | 일반 앱에서는 안 됨 | 안 됨 |
| 절전 | 대기(s2idle)만 됨. 전원 버튼과 터치로 깨어남 | 보고 없음. 같은 설정으로 켜둠 |

소리는 블루투스나 USB 오디오를 쓴다.

### 화면 끄기와 절전
- 5분 동안 쓰지 않으면 화면이 꺼지고 잠긴다. 자동으로 절전에 들어가지는 않는다.
- 전원 버튼을 누르면 절전에 들어가고, 전원 버튼이나 화면 터치로 깨어난다.
- **절전 중에는 충전이 멈춘다.** 배터리 온도를 커널이 감시하는데 절전 중에는 그 감시가 서기 때문이다.
- 원래 드라이버는 화면을 꺼도 백라이트를 켜둬서 `0310-exynos9610-backlight-blank.patch`로 고쳤다. ✅ SM-P610에서 확인.
- 깨어나지 않으면 전원 + 볼륨 아래를 길게 눌러 강제로 재부팅한다.

### 화면 갱신
처음 이미지는 창을 끌 때 버벅였다. SM-P610에서 원인 두 가지를 쟀다.
커밋 8b4bed0~9977423의 패치는 새 버퍼 주소가 적용되지 않아 **화면이 부팅 화면에 멈춘다.** 그 뒤에 고쳤다. ✅ 실기에서 하드웨어가 읽는 주소가 프레임마다 바뀌고 그 버퍼에 GNOME 화면이 있는 것을 확인했다.
- 화면 드라이버가 프레임마다 화면 전체를 CPU로 복사했다. `0320-exynos9610-page-flip.patch`는 GPU가 그린 버퍼를 프레임 시작에 맞춰 바로 내보낸다.
- `CONFIG_HIGH_RES_TIMERS`가 꺼져 있어 0.1 ms 대기도 4 ms가 걸렸고, GNOME이 프레임 시점을 놓쳤다.

GNOME 개요 화면을 여닫으며 잰 값이다(약 5.6초씩, 60 Hz 한 프레임은 16.7 ms).
| | 처음 | 고친 뒤 (2회) |
|---|---|---|
| 프레임당 커널 작업 시간 | 6.1 ms | 1.1~1.6 ms |
| 프레임 간격 중앙값 | 16 ms (4 ms 단위로만 움직임) | 16.7 ms |
| 프레임 간격 상위 10% | 36 ms | 약 32 ms |

### Waydroid
커널 옵션과 패키지가 들어 있다. ✅ SM-P610에서 안드로이드 부팅, GPU 가속, 인터넷 확인. 안드로이드 이미지는 인터넷에서 받아야 한다(1 GB 안팎).
```sh
sudo waydroid init -c https://ota.waydro.id/system -v https://ota.waydro.id/vendor
sudo systemctl enable --now waydroid-container
waydroid show-full-ui
```

## 설치
### 0. 백업
recovery에서 `adb pull /dev/block/by-name/boot boot-backup.img`

### 1-A. microSD에 설치 (추천)
내장 저장소의 안드로이드 데이터가 그대로 남는다. 8 GB 이상 카드의 **내용은 전부 지워진다.**
balenaEtcher나 Rufus로 rootfs `.img`를 카드 전체에 굽는다.

### 1-B. 내장 저장소에 설치
**안드로이드 userdata(앱, 사진, 설정)가 전부 지워진다.** fastbootd에서:
```sh
fastboot flash userdata gta4xlwifi-fedora.img
```

### 2. Wi-Fi 펌웨어 복사
삼성 펌웨어는 재배포하지 않으려고 이미지에 넣지 않았다. 태블릿에 있는 LineageOS의
vendor 파티션에서 복사한다. SD 카드를 꽂은 채 LineageOS recovery에서 ADB를 켜고:
```sh
adb push install-firmware.sh /tmp/
adb shell sh /tmp/install-firmware.sh
```
`Firmware installed`가 나와야 한다. `mx140.bin not found`가 나오면 recovery의
Advanced 메뉴에서 시스템을 마운트한 뒤 다시 해본다(🟡 추정). 건너뛰어도 부팅은 되고 Wi-Fi와 블루투스만 안 된다.
펌웨어와 기기 주소(EFS)는 읽기만 한다.

### 3. boot 플래시
```sh
fastboot flash boot boot.img
fastboot reboot
```
SD 카드와 내장 저장소 양쪽에 있으면 SD 카드가 먼저 부팅된다.

## 첫 부팅
- `linux` 사용자로 자동 로그인된다. 비밀번호는 `linux`이고 공개된 값이니 바로 `passwd`로 바꾼다.
- SSH는 꺼져 있다. 켜려면 비밀번호를 바꾼 뒤 `sudo systemctl enable --now sshd`.
- 한글 입력은 ibus-hangul, 화면 키보드는 켜져 있다.
- PC에 꽂으면 시리얼 포트(COM 포트)로 로그인할 수 있다. 화면이 안 나올 때 쓴다.
- 루트 파일시스템은 첫 부팅 때 파티션 크기로 늘어난다.
- rootfs를 못 찾으면 화면과 시리얼 포트에 복구 셸이 뜬다. 볼륨 위를 누르면 재부팅한다.

커널은 패키지로 갱신되지 않는다. 새 커널은 `boot.img`와 모듈을 함께 바꿔야 한다.

모션 센서 펌웨어는 공개된 LineageOS 커널 소스에 있는 것을 넣었다.

되돌리기: `fastboot flash boot boot-backup.img`. 1-B로 설치했다면 안드로이드는 데이터 초기화가 필요하다.
