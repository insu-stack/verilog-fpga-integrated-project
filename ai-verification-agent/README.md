# AI Verification Agent (Gemini)

Gemini API로 만든 FPGA 통합 프로젝트 검증 평가 agent입니다. 프로젝트의 설계 문서와 Verilog 소스를 컨텍스트로 주고, 검증 평가관 역할로 대화하며 검증 기준별로 평가합니다.

## How it works
- 평가 지침, 설계/검증 규칙, 프로토콜, 프로젝트 스펙 문서와 Verilog 소스(각 줄에 행 번호를 붙여서)를 하나의 컨텍스트로 구성합니다.
- 지침 문서는 system instruction으로, 나머지 자료는 첫 메시지로 전송합니다. (temperature 0.2)
- 이후 대화형 세션으로 이어지며, /file 명령으로 시뮬레이션 로그 같은 파일을 그대로 보낼 수 있습니다.
- 세션 대화는 logs/ 아래에 md 파일로 자동 저장됩니다.

## Usage
```
pip install -r requirements.txt
python agent.py
```
같은 폴더에 .env 파일을 만들고 GEMINI_API_KEY를 설정해야 합니다.

## Expected folder structure
```
agent.py
.env                 # GEMINI_API_KEY=... (저장소에 포함하지 않음)
사전학습_자료/        # 지침/규칙/스펙 문서 + code/*.v
검증자료/             # (선택) 시나리오, 기대값, 결과 파일
logs/                # 세션 기록 (자동 생성)
```

## Note
사전학습 자료, 세션 기록, API 키는 이 저장소에 포함하지 않습니다. 코드(agent.py)만 공개합니다.
