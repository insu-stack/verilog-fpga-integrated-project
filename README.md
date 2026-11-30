# Verilog 기반 FPGA 통합 프로젝트 (Basys3)

디지털 시계, 스톱워치, UART(FIFO), 초음파(HC-SR04), 온습도(DHT11) 센서를 하나의 TOP으로 통합한 Verilog 프로젝트입니다.

## Features
- **Watch / Stopwatch**: 스위치로 모드 전환, 표시 형식(h:m / m:s) 전환, 시간 설정
- **UART (9600 bps, FIFO)**: PC에서 문자 명령(r c u w s a t b d)으로 제어하고 값을 문자열로 응답
- **HC-SR04**: 거리 측정 후 FND에 표시
- **DHT11**: 온도/습도 측정 후 FND에 표시
- **FND / LED 출력**, 버튼 디바운스

## Architecture
TOP 아래에서 control_unit이 버튼, 스위치, UART 명령을 받아 watch / stopwatch / sr04 / dht11로 분배하고, fnd_mux와 fnd_controller가 표시 값을 선택해 출력합니다.

| 모듈 | 역할 |
|---|---|
| top.v | 전체 통합, 공용 1us tick 생성 |
| control_unit.v | 입력(버튼/스위치/UART) 분배, UART 응답 생성 |
| watch.v, stopwatch.v | 시계 / 스톱워치 |
| sr04.v (sr04_cntr) | HC-SR04 거리 측정 FSM |
| dht11.v (dht11_controller) | DHT11 단선 통신 FSM |
| uart.v, uart_tx.v, uart_rx.v, fifo.v | UART + FIFO |
| fnd_mux.v, fnd_controller.v | 표시 선택 및 FND 구동 |

## Verification
- tb_integ_top.v: TOP 전체 self-checking 테스트 (UART 명령 경로, 모드 전환 시 버튼 격리, 센서 동시 ON 등), PASS/FAIL 집계
- tb_unit_edge.v: 단위 경계 조건 테스트
- tb_final_dht11.v: DHT11 응답 / 40bit 수신 테스트
- [ai-verification-agent/](ai-verification-agent): Gemini API 기반 AI 검증 평가 agent (코드만 공개)

## Environment
Vivado 2020.2 / Basys3 (Basys-3-Master.xdc)

## Demo
(사진 / 영상 / 파형 캡처 추가 예정)
