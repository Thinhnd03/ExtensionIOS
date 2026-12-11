"""Lists the texts of the Swift code that are shown to people (string literals with Vietnamese letters, plus a few
words). Used by strings.py to check that every one has its English and Chinese text."""
import glob
import io
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "Extension")
LITERAL = re.compile(r'(?<![A-Za-z_#])"((?:[^"\\\n]|\\.)*)"')
VIETNAMESE = re.compile(r"[À-ỹĐđ]")
WORDS = {"Chat", "Tag", "OK", "Email", "Video", "Admin", "Menu", "Ghi chi", "Rubik", "\\(turn) \\(angle)"}


def literals():
    found = {}
    for path in glob.glob(os.path.join(ROOT, "**", "*.swift"), recursive=True):
        for n, line in enumerate(io.open(path, encoding="utf-8"), 1):
            if line.strip().startswith("//"):
                continue
            code = re.split(r"\s//\s", line)[0]
            for m in LITERAL.finditer(code):
                text = m.group(1)
                before = code[: m.start()]
                if before.rstrip().endswith("verbatim:"):
                    continue
                if VIETNAMESE.search(text) or text in WORDS:
                    found.setdefault(text, f"{os.path.relpath(path, ROOT)}:{n}")
    return found


if __name__ == "__main__":
    import sys
    sys.stdout.reconfigure(encoding="utf-8")
    for text, where in sorted(literals().items()):
        print(f"{where}\t{text}")
