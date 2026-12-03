#!/usr/bin/env python3
"""Summarise a PD_STATS file (tiny386/fast/fast_pd_stats.h, written by ../host-stats.sh).

    pd_stats.py FILE              list the records (cycle count, first screen line)
    pd_stats.py FILE A B          what ran between record A and record B
"""
import re
import sys
from collections import defaultdict

FATES = ["none", "dead", "cond", "other", "exit", "classic"]


def load(path):
    recs, cur = [], None
    for line in open(path, errors="replace"):
        line = line.rstrip("\n")
        if line.startswith("== record"):
            p = line.split()
            cur = {"cycle": int(p[4]), "secs": float(p[6]), "uop": {}, "ctr": {}, "slowop": {},
                   "mode": (0, 0), "mem": (0, 0), "cover": [], "live": "", "screen": []}
            recs.append(cur)
        elif cur is None:
            continue
        elif line.startswith("uop "):
            p = line.split()
            cur["uop"][p[1]] = [int(x) for x in p[2:]]
        elif line.startswith("ctr "):
            p = line.split()
            cur["ctr"][p[1]] = int(p[2])
        elif line.startswith("slowop "):
            p = line.split()
            cur["slowop"][p[1]] = [int(x) for x in p[2:]]
        elif line.startswith("mem "):
            p = line.split()
            cur["mem"] = (int(p[1]), int(p[2]))
        elif line.startswith("mode "):
            p = line.split()
            cur["mode"] = (int(p[1]), int(p[2]))
        elif line.startswith("cover "):
            cur["cover"].append(line)
        elif line.startswith("live "):
            cur["live"] = line
        elif line.startswith("| "):
            cur["screen"].append(line[2:])
    return recs


def kind(name):
    """(operand size, memory use) of a uop from its handler's name."""
    size = "-"
    m = re.search(r"(?:_|^)(?:rr|rm|mr|ri|mi|rc|mc|r|m|i|dx)([bwd])$", name)
    if m:
        size = m.group(1)
    elif re.search(r"(16|32)[bwd]$", name):
        size = name[-1]
    elif name.endswith("w") and not name.endswith("zbw"):
        size = "w"
    elif name.endswith("d"):
        size = "d"
    stack = re.match(r"(push|pop|call|ret|enter|leave|pusha|popa|pushf)", name) is not None
    mem = "reg"
    if re.search(r"_(rm|m|mc)[bwd]?$", name) or re.search(r"_m[wd]$", name) or name.endswith("_m") \
            or re.match(r"(lods|x87_mem|les|mov_sm)", name):
        mem = "load"
    if re.search(r"_(mr|mi)[bwd]?$", name) or re.match(r"(stos|movs|mov_ms|setcc_m|pop_m)", name):
        mem = "store"
    if re.match(r"(cmp|test)_(mr|mi)", name):
        mem = "load"
    if re.match(r"(add|or|adc|sbb|and|sub|xor|inc|dec|not|neg|shl|shr|sar|rol|ror|rcl|rcr|xchg|shld|shrd)_(mr|mi|m|mc)",
                name):
        mem = "load+store"
    if stack:
        mem = "stack" if mem == "reg" else "stack+" + mem
    return size, mem


def pct(a, b):
    return "%5.1f%%" % (100.0 * a / b) if b else "   n/a"


def main():
    recs = load(sys.argv[1])
    if len(sys.argv) < 4:
        for i, r in enumerate(recs):
            print("%3d  cycle %12d  %7.2fs  %s" % (i, r["cycle"], r["secs"],
                                                   " / ".join(s.strip()[:50] for s in r["screen"][:2])))
        return
    a, b = recs[int(sys.argv[2])], recs[int(sys.argv[3])]
    ins = b["cycle"] - a["cycle"]
    uop = {}
    for n, v in b["uop"].items():
        o = a["uop"].get(n, [0] * len(v))
        d = [x - y for x, y in zip(v, o)]
        if sum(d):
            uop[n] = d
    ctr = {n: v - a["ctr"].get(n, 0) for n, v in b["ctr"].items()}
    tot = sum(sum(v) for v in uop.values())
    real = tot - sum(sum(uop.get(n, [0])) for n in ("end", "classic", "leave"))
    classic = sum(uop.get("classic", [0]))
    print("instructions      %d  (%.1f M/s on this machine)" % (ins, ins / 1e6 / max(b["secs"] - a["secs"], 1e-9)))
    print("  as uops         %s" % pct(real, ins))
    print("  classic         %s   (not decoded: the fast path's handler runs it from inside a block)" % pct(classic, ins))
    print("  outside blocks  %s   (fast-path handlers)" % pct(ins - real - classic, ins))
    print("  handed to tiny386's interpreter %s of all (from a uop: %s; the rest from handlers, classic included)"
          % (pct(ctr["slow"], ins), pct(ctr["pd_slow"], ins)))
    m0 = b["mode"][0] - a["mode"][0]
    m1 = b["mode"][1] - a["mode"][1]
    print("code              32-bit %s, 16-bit %s" % (pct(m0, m0 + m1), pct(m1, m0 + m1)))
    br = ctr["blocks_run"]
    print("blocks run        %d, %.2f uops each; entered by link %s, by hash lookup %s"
          % (br, real / br if br else 0, pct(ctr["link_hit"], br), pct(ctr["get"], br)))
    print("per 1000 instructions: " + ", ".join(
        "%s %.2f" % (n, 1000.0 * ctr[n] / ins) for n in ("tlb_miss", "mmio", "wrote", "same", "same_fail", "build",
                                                         "redo", "patch", "flush")))

    mn, mm = b["mem"][0] - a["mem"][0], b["mem"][1] - a["mem"][1]
    print("guest RAM accesses by uops: %.1f per 1000 instructions; misses in a 512 KB cache model: %.2f per 1000 (%s)"
          % (1000.0 * mn / ins, 1000.0 * mm / ins, pct(mm, mn)))
    print("\ntop uops (share of uops run)")
    for n, v in sorted(uop.items(), key=lambda kv: -sum(kv[1]))[:30]:
        print("  %-12s %s" % (n, pct(sum(v), tot)))

    sizes, mems = defaultdict(int), defaultdict(int)
    for n, v in uop.items():
        if n in ("end", "classic", "leave"):
            continue
        s, m = kind(n)
        sizes[s] += sum(v)
        mems[m] += sum(v)
    print("\noperand size      " + ", ".join("%s %s" % (k, pct(v, real)) for k, v in sorted(sizes.items(), key=lambda kv: -kv[1])))
    print("memory use        " + ", ".join("%s %s" % (k, pct(v, real)) for k, v in sorted(mems.items(), key=lambda kv: -kv[1])))

    fate = [sum(v[i] for v in uop.values()) for i in range(len(FATES))]
    wr = sum(fate[1:])
    print("\nflag-setting uops %s of uops; what becomes of the flags:" % pct(wr, real))
    for i in range(1, len(FATES)):
        print("  %-8s %s" % (FATES[i], pct(fate[i], wr)))
    print("  by uop (share of flag-setting uops: dead / cond / other / exit / classic)")
    for n, v in sorted(uop.items(), key=lambda kv: -sum(kv[1][1:]))[:14]:
        w = sum(v[1:])
        if w:
            print("    %-12s %s : %s" % (n, pct(w, wr), " ".join(pct(x, w) for x in v[1:])))

    so = {}
    for n, v in b["slowop"].items():
        d = [x - y for x, y in zip(v, a["slowop"].get(n, [0] * len(v)))]
        if d[0]:
            so[n] = d
    if so:
        print("\ninstructions to tiny386, by opcode (share of instructions; count by modrm reg field /0../7)")
        for n, v in sorted(so.items(), key=lambda kv: -kv[1][0])[:12]:
            print("  %-5s %s  %s" % (n, pct(v[0], ins), " ".join(str(x) for x in v[1:])))

    print("\n" + b["live"])
    for c in b["cover"]:
        print(c)
    print("\nscreen at record %s:" % sys.argv[3])
    for s in b["screen"][:8]:
        print("  " + s)


if __name__ == "__main__":
    main()
