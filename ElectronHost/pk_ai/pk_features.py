"""紧凑观测 v2 → 43 维特征（与 ElectronHost/src/pk-obs.js features() 逐位一致）。

v2 增加“攻击就绪”并在网格部分保留全部 5 个方向（v1 曾把尾部两个方向截掉）。
"""
import math

FEATURE_VERSION = 2
FEATURE_SIZE = 43


def _num(value, fallback=0.0):
    try:
        number = float(value)
    except (TypeError, ValueError):
        return fallback
    return number if math.isfinite(number) else fallback


def _sign(value):
    return 1.0 if value > 0 else (-1.0 if value < 0 else 0.0)


def features(compact):
    if not isinstance(compact, dict) or not isinstance(compact.get('me'), list) or not isinstance(compact.get('en'), list):
        return [0.0] * FEATURE_SIZE
    me, en = compact['me'], compact['en']
    ax, ay = abs(_num(en[0])), abs(_num(en[1]))
    out = []
    hp = _num(me[0]) / 50.0 - 1.0
    mp = _num(me[1]) / 50.0 - 1.0
    ehp = _num(en[2]) / 50.0 - 1.0
    out.extend([hp, mp, ehp])
    out.append(hp - ehp)
    out.extend([min(ax, 600) / 300 - 1, min(ay, 150) / 75 - 1,
                min(math.hypot(ax, ay), 600) / 300 - 1])
    src = compact.get('src') or {}
    # 与 JS 相同：第 3 个分量取 en[6]（硬直），不是技能 ID。
    out.extend([1 if me[7] else -1, 1 if en[7] else -1, 1 if en[6] else -1])
    out.extend([1 if _num(me[6]) < 0 else -1, 1 if _num(en[5]) < 0 else -1])
    keys = compact.get('k') if isinstance(compact.get('k'), list) else [45, 120]
    j_range, kj_range = _num(keys[0], 45), _num(keys[1], 120)
    out.extend([1 if compact.get('c') else -1,
                1 if min(ax, 400) <= j_range else -1,
                1 if min(ax, 400) <= kj_range else -1,
                -1 if compact.get('ar') == 0 else 1])
    ready = {}
    for skill in compact.get('rd') or []:
        if isinstance(skill, list) and len(skill) >= 4:
            ready[int(_num(skill[0]))] = skill
    for slot in range(1, 7):
        skill = ready.get(slot)
        out.append(1 if skill else -1)
        out.append(min(_num(skill[2]), 600) / 300 - 1 if skill else 0.0)
        out.append(min(_num(skill[3]), 120) / 60 - 1 if skill else 0.0)
    hazards = compact.get('hz') or []
    near = hazards[0] if hazards and isinstance(hazards[0], list) and len(hazards[0]) >= 4 else None
    out.append(1 if near else -1)
    out.append(max(-2.0, min(2.0, 1 - _num(near[2]) / 600)) if near else 0.0)
    out.append(_sign(_num(near[0])) if near else 0.0)
    out.append(_sign(_num(near[1])) if near else 0.0)
    grid = compact.get('g') if isinstance(compact.get('g'), dict) else {}
    rows = grid.get('r') if isinstance(grid.get('r'), list) else []

    def cell(gx, gy):
        try:
            row = rows[2 + gy]
            return -1.0 if row[2 + gx] == '1' else 1.0
        except (IndexError, TypeError):
            return 1.0

    out.extend([cell(0, -1), cell(0, 1), cell(-1, 0), cell(1, 0), cell(0, 0)])
    while len(out) < FEATURE_SIZE:
        out.append(0.0)
    return [max(-2.0, min(2.0, float(v))) for v in out]


def features_from_compact_file(compact):
    return features(compact)


def main(argv=None):
    import json
    import sys
    argv = argv if argv is not None else sys.argv[1:]
    if '--check' in argv:
        path = argv[argv.index('--check') + 1]
        with open(path, 'r', encoding='utf-8') as handle:
            payload = json.load(handle)
        items = payload if isinstance(payload, list) else [payload]
        sys.stdout.write(json.dumps({'features': [features(item) for item in items]}, ensure_ascii=False))
        return 0
    sys.stderr.write('usage: python -m pk_ai.pk_features --check <compact-observations.json>\n')
    return 2


if __name__ == '__main__':
    import sys
    sys.exit(main())
