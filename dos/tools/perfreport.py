#!/usr/bin/env python3.11
"""Report on a profile taken by the firmware's perfdbg.c (PERF_DEBUG).

    perfreport.py <serial log> [<elf>] [-n LINES] [-f FUNCTIONS]

The log is one that holds "perf: begin" ... "perf: end" (bench.sh's .log).
The ELF (default ../tiny386/esp/build/tiny386.elf, the build that ran) gives
the names: nm for functions, addr2line for source lines.
"""
import bisect, collections, os, re, subprocess, sys, glob

args = [a for a in sys.argv[1:] if not a.startswith('-')]
top = int(sys.argv[sys.argv.index('-n') + 1]) if '-n' in sys.argv else 40
if '-n' in sys.argv:
    args.remove(str(top))
nfunc = int(sys.argv[sys.argv.index('-f') + 1]) if '-f' in sys.argv else 25
if '-f' in sys.argv:
    args.remove(str(nfunc))
if not args:
    sys.exit(__doc__)
here = os.path.dirname(os.path.abspath(__file__))
elf = args[1] if len(args) > 1 else os.path.join(here, '../../tiny386/esp/build/tiny386.elf')
tools = sorted(glob.glob(os.path.expanduser(
    '~/.espressif/tools/riscv32-esp-elf/*/riscv32-esp-elf/bin')))[-1]

text = open(args[0], 'rb').read().decode('latin1')
m = re.search(r'perf: begin (\d+) samples, (\d+) us apart, (\d+) ms(.*?)perf: end', text, re.S)
if not m:
    sys.exit('no complete "perf: begin" ... "perf: end" in ' + args[0])
nsamples, period, ms, body = int(m[1]), int(m[2]), int(m[3]), m[4]
cyc, ins, guest = map(int, re.search(r'perf: cycles (\d+) instructions (\d+)(?: guest (\d+))?', body).groups(0))
cnt = {}
for line in re.findall(r'perf: c (\d+) (\d+) (\d+) (\d+) (\d+)', body):
    i = int(line[0])
    for k in range(4):
        cnt[i + k] = int(line[1 + k])
hist = {'p': collections.Counter(), 'r': collections.Counter()}
for tag, rest in re.findall(r'perf: ([pr])((?: [0-9a-f]+:\d+)+)', body):
    for a, c in re.findall(r'([0-9a-f]+):(\d+)', rest):
        hist[tag][int(a, 16)] += int(c)
got = sum(hist['p'].values())

print(f'{nsamples} samples in {ms} ms ({period} us apart); {got} read from the log'
      + ('' if got == nsamples else '  ** SOME LOST **'))
print(f'core 1: {cyc / 1e6:.0f} million cycles ({cyc / ms / 1e3:.0f} MHz), '
      f'{ins / 1e6:.0f} million instructions, {ins / cyc:.2f} instructions a cycle')
if guest:
    print(f'guest: {guest / 1e6:.0f} million instructions, {guest / ms / 1e3:.1f} million a second, '
          f'{cyc / guest:.1f} cycles and {ins / guest:.1f} host instructions each')

# the cache's counters (perfdbg.c: 36 for L1, then 36 for L2)
print('\ncache counters (millions; "miss" seems to count waiting, not misses: see PERFORMANCE.md)')
print(f'{"":22}{"hit":>10}{"miss":>10}{"conflict":>10}{"fills":>10}{"writes":>10}   miss/cycles')
for lvl, base in (('L1', 0), ('L2', 36)):
    for side, bus in (('instr', 0), ('instr', 1), ('data', 0), ('data', 1)):
        at = base + (4 * bus if side == 'instr' else 16 + 5 * bus)
        v = [cnt.get(at + k, 0) for k in range(5 if side == 'data' else 4)]
        row = ''.join(f'{x / 1e6:10.2f}' for x in v) + (' ' * 10 if side == 'instr' else '')
        share = f'   {100 * v[1] / cyc:5.1f}%' if bus == 1 else ''
        print(f'{lvl} {side:5} core {bus}      {row}{share}')

# functions
syms = []
out = subprocess.run([tools + '/riscv32-esp-elf-nm', '-S', '-n', elf],
                     capture_output=True, text=True).stdout
for line in out.splitlines():
    f = line.split()
    if len(f) == 4 and f[2] in 'tTwW':
        syms.append((int(f[0], 16), int(f[1], 16), f[3]))
starts = [s[0] for s in syms]

def func(a):
    i = bisect.bisect_right(starts, a) - 1
    if i >= 0 and a < syms[i][0] + max(syms[i][1], 1):
        return syms[i][2]
    if 0x48000000 <= a < 0x4c000000:
        return '(PSRAM: JIT code)'
    return '(%08x)' % (a & ~0xfff)

def table(title, counter, n):
    byf = collections.Counter()
    for a, c in counter.items():
        byf[func(a)] += c
    print(f'\n{title}')
    for name, c in byf.most_common(n):
        print(f'{100 * c / got:6.2f}%  {name}')
    return byf

byf = table('where the emulator was (functions)', hist['p'], nfunc)
table('return address at that moment (the caller, when in a leaf function)', hist['r'], 12)

# source lines, all functions together
addrs = [a for a, _ in hist['p'].most_common()]
out = subprocess.run([tools + '/riscv32-esp-elf-addr2line', '-e', elf, '-i', '-a']
                     + ['%x' % a for a in addrs], capture_output=True, text=True).stdout
byline, cur, first = collections.Counter(), None, False
for line in out.splitlines():
    if line.startswith('0x'):
        cur, first = int(line, 16), True
    elif first:     # the innermost (inlined) place comes first
        first = False
        loc = re.sub(r'^.*/(tiny386|esp-idf[^/]*)/', '', line).split(' (')[0]
        byline[loc] += hist['p'][cur]
print('\nsource lines (innermost inlined function)')
for loc, c in byline.most_common(top):
    print(f'{100 * c / got:6.2f}%  {loc}')

# instruction addresses, hottest first: the place to look in the disassembly
print('\nhottest addresses')
for a, c in hist['p'].most_common(15):
    print(f'{100 * c / got:6.2f}%  {a:08x}  {func(a)}')
