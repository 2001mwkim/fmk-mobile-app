"""앱에 싣는 Pretendard 를 한글 일부만 남겨 줄인다 (2026-12).

왜: 원본은 굵기마다 1.6MB(현대 한글 11,172자 전부)이고 여섯 굵기를 싣는다. 설치
용량(arm64 기준 약 18MB)의 3분의 1이 폰트였다. 남기는 한글은
  1) KS X 1001 완성형 2,350자 — 일반 한국어 글의 거의 전부
  2) 받침이 없거나 ㄱ·ㄴ·ㄹ·ㅁ·ㅂ·ㅅ·ㅇ 인 모든 음절 — 외래어 표기법이 쓰는 받침은
     이 일곱 개뿐이라, 뉴스·무전 자막에 나오는 외국 이름(드라이버·서킷)이 빠지지 않는다
  3) 앱에 들어 있는 글(lib/, assets/)에 실제로 나오는 음절
한글이 아닌 글자(라틴·숫자·기호)와 OpenType 기능(tnum 등)은 그대로 둔다.
빠진 음절은 기기 기본 글꼴로 그려진다(깨지지 않는다).

원본은 tool/fonts_src/ 에 있고 앱에는 실리지 않는다(pubspec 은 assets/fonts 만 본다).
남긴 음절 목록은 tool/font_hangul_set.txt 로 적어 test/font_coverage_test.dart 가
"앱 문구에 빠진 음절이 없는지" 확인한다 — 그 테스트가 실패하면 이 스크립트를 다시 돌린다.

실행:  pip install fonttools  &&  python tool/subset_fonts.py
"""
import glob
import os
import sys

from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "tool", "fonts_src")
OUT = os.path.join(ROOT, "assets", "fonts")
SET_FILE = os.path.join(ROOT, "tool", "font_hangul_set.txt")

HANGUL_FIRST, HANGUL_LAST = 0xAC00, 0xD7A3
# 종성 번호: 없음 0, ㄱ 1, ㄴ 4, ㄹ 8, ㅁ 16, ㅂ 17, ㅅ 19, ㅇ 21.
LOANWORD_FINALS = {0, 1, 4, 8, 16, 17, 19, 21}


def is_hangul(cp: int) -> bool:
    return HANGUL_FIRST <= cp <= HANGUL_LAST


def ksx1001() -> set[int]:
    found = set()
    for hi in range(0xB0, 0xC9):
        for lo in range(0xA1, 0xFF):
            try:
                found.add(ord(bytes([hi, lo]).decode("euc-kr")))
            except UnicodeDecodeError:
                pass
    return found


def loanword_syllables() -> set[int]:
    return {
        cp
        for cp in range(HANGUL_FIRST, HANGUL_LAST + 1)
        if (cp - HANGUL_FIRST) % 28 in LOANWORD_FINALS
    }


def bundled_syllables() -> set[int]:
    found = set()
    for pattern in ("lib/**/*.dart", "assets/**/*.json", "assets/**/*.svg"):
        for path in glob.glob(os.path.join(ROOT, pattern), recursive=True):
            with open(path, encoding="utf-8", errors="ignore") as handle:
                found.update(cp for cp in map(ord, handle.read()) if is_hangul(cp))
    return found


def main() -> int:
    sources = sorted(glob.glob(os.path.join(SRC, "*.otf")))
    if not sources:
        print(f"원본 폰트가 없다: {SRC}", file=sys.stderr)
        return 1
    hangul = ksx1001() | loanword_syllables() | bundled_syllables()
    os.makedirs(OUT, exist_ok=True)
    for source in sources:
        font = TTFont(source)
        keep = [cp for cp in font.getBestCmap() if not is_hangul(cp) or cp in hangul]
        options = subset.Options()
        options.layout_features = ["*"]  # tnum(고정폭 숫자) 등 전부 유지
        options.name_IDs = ["*"]
        options.notdef_outline = True
        options.glyph_names = False
        subsetter = subset.Subsetter(options)
        subsetter.populate(unicodes=keep)
        subsetter.subset(font)
        target = os.path.join(OUT, os.path.basename(source))
        font.save(target)
        before, after = os.path.getsize(source), os.path.getsize(target)
        print(f"{os.path.basename(source):28s} {before/1e6:5.2f} MB -> {after/1e6:5.2f} MB")
    with open(SET_FILE, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("".join(chr(cp) for cp in sorted(hangul)) + "\n")
    print(f"한글 {len(hangul):,}자 유지 -> {os.path.relpath(SET_FILE, ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
