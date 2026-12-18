"""nvim の <Leader> キーの割り当てが、設定の中で重ならないことを確かめる。"""

import re
from collections import defaultdict
from pathlib import Path

NVIM = Path(__file__).resolve().parent.parent / ".config" / "nvim"
KEY = re.compile(r'"(<Leader>[^"]+)"')


def test_leader_keys_are_unique() -> None:
    seen: dict[str, list[str]] = defaultdict(list)
    for path in sorted(NVIM.glob("lua/**/*.lua")):
        for line in path.read_text().splitlines():
            if line.lstrip().startswith("--"):
                continue
            for key in KEY.findall(line):
                seen[key].append(str(path.relative_to(NVIM)))
    # 同じファイル内の重複は、モードだけが違う割り当てなので許す
    dup = {k: v for k, v in seen.items() if len(set(v)) > 1}
    assert not dup, dup
