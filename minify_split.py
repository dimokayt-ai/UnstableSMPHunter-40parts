from pathlib import Path

SRC = Path(r"C:\Users\yadix\.config\opencode\UnstableSMPHunter_full.lua")
OUTDIR = Path(r"C:\Users\yadix\.config\opencode\github_loader\parts")
N = 40

s = SRC.read_text(encoding="utf-8")
lines = [ln.strip() for ln in s.splitlines() if not ln.lstrip().startswith("--")]
clean = "\n".join(lines) + "\n"
Path(r"C:\Users\yadix\.config\opencode\github_loader\clean.lua").write_text(clean, encoding="utf-8", newline="\n")

total = len(clean.encode("utf-8"))
target = total / N
parts, cur, size = [], [], 0
for line in clean.splitlines(True):
    b = len(line.encode("utf-8"))
    if cur and size + b > target and len(parts) < N - 1:
        parts.append(cur)
        cur, size = [], 0
    cur.append(line)
    size += b
if cur:
    parts.append(cur)

for i, chunk in enumerate(parts, 1):
    (OUTDIR / f"part{i:02d}.lua").write_text("".join(chunk), encoding="utf-8", newline="\n")

joined = "".join((OUTDIR / f"part{i:02d}.lua").read_text(encoding="utf-8") for i in range(1, N + 1))
print("clean", total, "parts", len(parts), "equal", joined == clean)
