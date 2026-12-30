#!/bin/sh
# お客さんの言葉に使う手書きふうの書体（Klee One SemiBold、OFL）を、使う字だけに絞って assets に置く。
# 相談に来る人の文（lib/screens/town/town_data.dart の TownClient）を変えたら流し直す。足りない字は端末の丸ゴシックで出る。
#   tool/subset_pen_font.sh <KleeOne-SemiBold.ttf の場所>
set -e
cd "$(dirname "$0")/.."
python3 - "$1" <<'PY'
import re, subprocess, sys
src = open('lib/screens/town/town_data.dart', encoding='utf-8').read()
block = src[src.index('class TownClient'):src.index('class TownScore')]
chars = set(''.join(re.findall(r"'([^']*)'", block)))
chars |= {chr(c) for c in range(0x3041, 0x30FF)} | set('「」、。？！・ー…　 0123456789〜（）')
open('/tmp/pen_chars.txt', 'w', encoding='utf-8').write(''.join(sorted(chars)))
subprocess.check_call([sys.executable, '-m', 'fontTools.subset', sys.argv[1], '--text-file=/tmp/pen_chars.txt', '--output-file=assets/fonts/KleeOne-SemiBold-subset.ttf', '--no-hinting'])
print(len(chars), 'chars')
PY
