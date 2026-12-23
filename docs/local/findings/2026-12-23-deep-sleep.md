# 깊은 절전(suspend-to-RAM) 진입 방법 조사 (2026-12-23)

기준 소스: LineageOS `android_kernel_samsung_gta4xl` 8d1f7a6, Fabio-San 포트 340ed6d.
소스 분석만 했다. **실기에서 시험한 것은 없다.**

## 결론
- ✅ 못 들어가는 이유: 이 기기의 펌웨어는 PSCI v0.1(`logs/last_kmsg.log`)이라 `SYSTEM_SUSPEND`가 없다.
  그래서 메인라인은 `deep`을 등록하지 않고 `s2idle`만 보여준다.
- ✅ 삼성 커널은 `CPU_SUSPEND`(0xC4000001)에 자기들만의 power_state를 넣어 들어간다.
  그 전에 AP가 PMU(0x11860000) 레지스터를 직접 써서 어디까지 끌지 정한다.
- ✅ 진입할 때 ACPM에 보내는 IPC 메시지는 없다. `exynos-pm.c`는 ACPM에서 메모리 전원 차단 횟수
  (`mifdn_count`)를 읽어 성공했는지 확인만 한다.
- 🟡 실제 메모리 전원 차단은 PMU 시퀀서와 APM 펌웨어가 한다고 본다. ACPM이 살아 있다는
  2026-08-29 실측이 그래서 의미가 있다.

## 단계별 상태
power_state는 `psci_suspend_customized_finisher()`의 계산식에서 나온 값이다. ✅

| 상태 | power_state | 꺼지는 것 | 진입 전 PMU 쓰기 | 저장·복구할 레지스터 |
|---|---|---|---|---|
| WFI (지금) | 없음 | 없음 | 0 | 0 |
| C2 | `0x00010000` | CPU 코어 | 코어마다 1 | 0 |
| CPD | `0x01000000` | CPU 클러스터 | 클러스터0: 3, 클러스터1: 4 | 0 |
| SICD | `0x00000001` | 시스템 클럭, 메모리 | 141 | 0 |
| SLEEP | `0x03000000` | 거의 전부 | 143 | 422개 항목 |

SICD에서는 CPU를 뺀 전원 도메인이 켜져 있다(`DISPAUD`, `G3D`, `USB` 등 SYS_PWR_REG = 0xF).
SLEEP에서는 0이라 꺼지므로, 그 안의 장치 드라이버가 모두 상태를 되살려야 한다.

## 순서 (`exynos-powermode.c`, `pmucal_system.c`, `exynos-pm.c`)
1. 깨울 수 있는 것을 정한다: EINT 마스크 0x650, 깨우기 마스크 0x610/0x614/0x618.
2. 저장 목록을 읽어둔다(SLEEP만).
3. 진입 목록을 쓴다. 마지막이 `CENTRAL_SEQ_CONFIGURATION`(0x200) bit16 = 0.
4. `cpu_suspend()`로 CPU 상태를 저장하고 위 power_state로 SMC를 부른다.
5. 바로 돌아오면(early wakeup) `earlywkup` 목록을, 깨어나면 `exit` 목록을 쓰고 저장값을 복구한다.
6. `mifdn_count`가 늘었으면 메모리까지 꺼진 것이다.

## 메인라인 포트에 없는 것
- C2: 진입 직전 `CLUSTERx_CPUy_CONFIGURATION` 쓰기와 그것을 하는 cpuidle 상태. 지금은 WFI뿐이다.
- CPD: 마지막으로 잠드는 CPU를 가려내는 처리(`exynos-cpupm.c`).
- SICD: 위 목록과, 모든 장치가 쉬는지 확인하는 처리. 화면 전송(DSIM)이 계속 돌고 있으면 못 들어갈 수 있다(🟡).
- SLEEP: `platform_suspend_ops`, CMU/GPIO 저장·복구, UFS·USB·GPU·Wi-Fi·터치의 콜드 복귀.
  화면이 가장 큰 장벽이다. 포트의 DSIM 콜드 초기화는 교착 문제로 꺼져 있어
  (`DISPLAY.md`), DISPAUD가 한 번 꺼지면 화면을 되살리지 못한다. ✅

## 할 순서
1. **C2를 s2idle에만 연결.** 가장 작고 되돌리기 쉽다.
2. CPD.
3. SICD. 메모리까지 쉬므로 SLEEP 없이도 대기 소모를 크게 줄일 수 있다(🟡, 소모 전류 측정 필요).
4. SLEEP은 DSIM 콜드 초기화를 고친 다음.

실패하면 멈추거나 재부팅된다. 화면의 전원 + 볼륨 아래로 강제 재부팅하고 `/sys/fs/pstore`를 확인한다.
삼성 목록에 없는 PMU 주소나 값은 쓰지 않는다. 0x12C0/0x12C4(`EXT_REGULATOR_*`)는 외부
레귤레이터를 다루므로 SLEEP 단계 전에는 0으로 만들지 않는다.
