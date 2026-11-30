# agent.py : 사전학습 자료 + 코드를 Gemini에 넣고, 검증 평가 대화를 이어가는 스크립트
#
# 폴더 구조 (gemini-app 안)
#   .env                  GEMINI_API_KEY=...
#   agent.py              이 파일
#   사전학습_자료/         01~05 .md + code/*.v  (zip 압축 해제한 폴더)
#   검증자료/              (2단계용, 없어도 됨) 시나리오·Expectation·결과 파일
#   logs/                 세션 기록이 자동 저장됨
#
# 실행 : python agent.py
#   - 실행할 때마다 새 세션 (세션 1, 2, 3 비교용)
#   - 입력창 명령
#       /file 경로   : 파일 내용을 그대로 보냄 (긴 프롬프트, 시뮬레이션 로그 등)
#       /exit        : 종료

import os
import glob
import datetime
from dotenv import load_dotenv
from google import genai
from google.genai import types

MODEL = "gemini-3.8-flash"      # test.py에서 동작한 모델 이름과 같게 맞추기
PRETRAIN_DIR = "사전학습_자료"
VERIFY_DIR = "검증자료"
LOG_DIR = "logs"


def read_text(path):
    # 한글 주석이 깨진 파일이 있어도 멈추지 않도록 errors="replace"
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()


def build_knowledge():
    """02~05 문서 + code/*.v (+ 검증자료/) 를 하나의 텍스트로 합친다."""
    parts = []
    for name in ["02_이론_설계검증규칙.md", "03_프로토콜_인터페이스.md",
                 "04_프로젝트_스펙.md", "05_역할분담_RnR.md"]:
        p = os.path.join(PRETRAIN_DIR, name)
        parts.append(f"\n\n===== 파일: {name} =====\n" + read_text(p))

    for p in sorted(glob.glob(os.path.join(PRETRAIN_DIR, "code", "*.v"))):
        # 각 줄 앞에 행 번호를 붙여서 보냄 (Gemini가 행 번호를 직접 세다 틀리지 않도록)
        lines = read_text(p).splitlines()
        numbered = "\n".join(f"{i:4d}| {line}" for i, line in enumerate(lines, 1))
        parts.append(f"\n\n===== 코드: {os.path.basename(p)} (각 줄 앞 숫자 = 행 번호) =====\n```verilog\n"
                     + numbered + "\n```")

    if os.path.isdir(VERIFY_DIR):
        for p in sorted(glob.glob(os.path.join(VERIFY_DIR, "*"))):
            if os.path.isfile(p):
                parts.append(f"\n\n===== 검증자료: {os.path.basename(p)} =====\n" + read_text(p))
    return "".join(parts)


START_PROMPT = """첨부한 자료는 Basys3 FPGA 최종 통합 프로젝트(Watch, Stopwatch, UART, DHT11, HC-SR04)의
검증 평가를 위한 사전학습 자료야.

1) 시스템 지침의 역할과 규칙을 따라 이 프로젝트의 검증 평가관으로 동작해줘.
   코드 각 줄 앞의 "숫자|"는 행 번호야. 행 번호를 인용할 때는 이 숫자를 그대로 써줘 (코드의 일부가 아님).
2) 지금은 사전학습 단계야. 아직 점수는 매기지 말고, 자료를 모두 읽은 뒤 아래를 정리해줘.
   - 타깃 환경과 모듈 계층 구조 요약
   - 사용 프로토콜(UART, DHT11, HC-SR04)의 핵심 타이밍
   - 모드 선택 규칙과 UART 명령 목록
   - 검증 기준 5개와 각 기준에서 앞으로 확인할 항목
   - 자료가 부족하거나 서로 맞지 않는 부분
"""


def main():
    load_dotenv()
    client = genai.Client()

    # 01_에이전트_지침.md -> 시스템 지침 (세션 내내 유지되는 역할)
    system_text = read_text(os.path.join(PRETRAIN_DIR, "01_에이전트_지침.md"))
    knowledge = build_knowledge()

    chat = client.chats.create(
        model=MODEL,
        config=types.GenerateContentConfig(
            system_instruction=system_text,
            temperature=0.2,          # 낮을수록 같은 자료에 비슷한 점수 (일관성)
        ),
    )

    os.makedirs(LOG_DIR, exist_ok=True)
    stamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
    log_path = os.path.join(LOG_DIR, f"session_{stamp}.md")

    def log(role, text):
        with open(log_path, "a", encoding="utf-8") as f:
            f.write(f"\n\n## {role}\n\n{text}\n")

    def send(text, show_text=None):
        log("나", show_text or text)
        resp = chat.send_message(text)
        print("\n=== Gemini ===\n" + resp.text + "\n")
        log("Gemini", resp.text)

    print(f"[세션 시작] 모델 {MODEL} / 기록 파일 {log_path}")
    print(f"[사전학습] 자료 {len(knowledge):,}자 전송 중...")

    # 첫 메시지 : 학습 자료 전체 + 시작 프롬프트
    send(knowledge + "\n\n" + START_PROMPT,
         show_text=f"(사전학습 자료 {len(knowledge):,}자 전송)\n\n" + START_PROMPT)

    while True:
        try:
            msg = input("나> ").strip()
        except (EOFError, KeyboardInterrupt):
            break
        if not msg:
            continue
        if msg == "/exit":
            break
        if msg.startswith("/file "):
            path = msg[6:].strip().strip('"')
            if not os.path.isfile(path):
                print(f"[오류] 파일 없음 : {path}")
                continue
            send(read_text(path), show_text=f"(파일 전송 : {path})\n\n" + read_text(path))
            continue
        send(msg)

    print(f"[세션 종료] 기록 : {log_path}")


if __name__ == "__main__":
    main()
