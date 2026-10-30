"""对比 B 站 playurl 返回值：HAR 文件（Chrome/HttpCanary 导出）或原始 JSON。

用法：
  python3 tool/playurl_har_summary.py <har 或 json> [--out 输出文件]

输出每个画质的 qn/quality/id、编码、码率、帧率、分辨率。用来确认两台设备或
与官方 App 播放同一视频时，拿到的码流是否一致（见 diagnostics/long-press-har-comparison.md）。
"""
import argparse
import json
import sys


def find_playurl(obj):
    found = []
    if isinstance(obj, dict):
        for key, value in obj.items():
            if key in ('video_info', 'dash', 'durl') and isinstance(value, dict):
                found.append(value)
            if key == 'data' and isinstance(value, dict) and 'dash' in value:
                found.append(value)
            found.extend(find_playurl(value))
    elif isinstance(obj, list):
        for item in obj:
            found.extend(find_playurl(item))
    return found


def frame_rate(item):
    for key in ('frameRate', 'frame_rate'):
        value = item.get(key)
        if isinstance(value, (int, float)):
            return str(value)
        if isinstance(value, str) and value.replace('.', '', 1).isdigit():
            return value
    return ''


def iter_entries(data):
    seen = set()
    for entry in find_playurl(data):
        dash = entry.get('dash') or entry.get('video_info', {}).get('dash')
        if not dash or id(dash) in seen:
            continue
        seen.add(id(dash))
        # accept_quality 与 accept_description 一一对应，给出 qn -> 名称
        names = {}
        for i, qn in enumerate(dash.get('accept_quality') or []):
            desc = (dash.get('accept_description') or [None] * (i + 1))[i]
            names[qn] = desc
        for kind in ('video', 'audio'):
            for item in dash.get(kind) or []:
                yield kind, names.get(item.get('id')), item


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('path')
    parser.add_argument('--out')
    args = parser.parse_args()

    with open(args.path, encoding='utf-8') as f:
        raw = json.load(f)

    docs = []
    if isinstance(raw, dict) and 'log' in raw:
        for entry in raw['log']['entries']:
            url = entry.get('request', {}).get('url', '')
            if 'playurl' not in url:
                continue
            text = (entry.get('response', {}).get('content', {}) or {}).get('text', '')
            if not text:
                continue
            try:
                docs.append((url, json.loads(text)))
            except ValueError:
                continue
    else:
        docs.append((args.path, raw))

    lines = []
    if not docs:
        lines.append('没有找到 playurl 响应。确认 HAR 里有 playurl 请求且响应正文已导出。')
    for url, doc in docs:
        lines.append(f'== {url[:160]}')
        for kind, name, item in iter_entries(doc):
            lines.append(
                '  {kind:5} qn={qn:<5} {name:<8} {codecs:<22} '
                '{bw:>8} {w}x{h} fps={fps}'.format(
                    kind=kind,
                    qn=item.get('id'),
                    name=name or '',
                    codecs=item.get('codecs', ''),
                    bw=item.get('bandwidth', ''),
                    w=item.get('width', ''),
                    h=item.get('height', ''),
                    fps=frame_rate(item),
                )
            )

    text = '\n'.join(lines)
    print(text)
    if args.out:
        with open(args.out, 'w', encoding='utf-8') as f:
            f.write(text + '\n')
    return 0


if __name__ == '__main__':
    sys.exit(main())
