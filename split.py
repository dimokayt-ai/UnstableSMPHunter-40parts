import os

SRC = r"C:\Users\yadix\.config\opencode\UnstableSMPHunter_full.lua"
OUT = r"C:\Users\yadix\.config\opencode\github_loader\parts"
N = 40
os.makedirs(OUT, exist_ok=True)

with open(SRC, "r", encoding="utf-8") as f:
    lines = f.readlines()

total = sum(len(x.encode("utf-8")) for x in lines)
target = total / N
parts, cur, size = [], [], 0
for line in lines:
    b = len(line.encode("utf-8"))
    if cur and size + b > target and len(parts) < N - 1:
        parts.append(cur)
        cur, size = [], 0
    cur.append(line)
    size += b
if cur:
    parts.append(cur)

for i, chunk in enumerate(parts, 1):
    with open(os.path.join(OUT, f"part{i:02d}.lua"), "w", encoding="utf-8", newline="\n") as f:
        f.writelines(chunk)

print(f"parts={len(parts)} bytes={total} lines={len(lines)}")
print("min_lines", min(len(p) for p in parts), "max_lines", max(len(p) for p in parts))
