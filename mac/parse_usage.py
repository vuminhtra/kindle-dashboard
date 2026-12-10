#!/usr/bin/env python3
"""Đọc kết quả OCR trang claude.ai Settings → Usage (từ ocr), in JSON giống API usage:
{"five_hour": {"utilization", "resets_at"}, "seven_day": {...}, "limits": [Fable], "source": "screen"}
Đầu vào (stdin): mỗi dòng  x <tab> y <tab> chữ."""
import json
import re
import sys
from datetime import datetime, timedelta

WEEKDAYS = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
MONTHS = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]


def read_items(lines):
    items = []
    for ln in lines:
        parts = ln.rstrip("\n").split("\t", 2)
        if len(parts) != 3:
            continue
        try:
            items.append((float(parts[0]), float(parts[1]), parts[2].strip()))
        except ValueError:
            continue
    return items


def parse_clock(s):
    m = re.search(r"(\d{1,2})(?::(\d{2}))?\s*([AaPp])\.?\s*[Mm]", s)
    if m:
        h, mi = int(m.group(1)) % 12, int(m.group(2) or 0)
        if m.group(3).lower() == "p":
            h += 12
        return h, mi
    m = re.search(r"\b(\d{1,2}):(\d{2})\b", s)
    if m:
        return int(m.group(1)), int(m.group(2))
    return None


def parse_reset(text, now):
    """'Resets at 11:40 AM' / 'Resets Wednesday 7:00 AM' / 'Resets in 2 hr 5 min' / 'Resets Dec 16, 7:00 AM'"""
    t = text.lower()
    m = re.search(r"in\s+(?:(\d+)\s*(?:d|day)s?)?\s*(?:(\d+)\s*(?:h|hr|hour)s?)?\s*(?:(\d+)\s*(?:m|min|minute)s?)?", t)
    if m and any(m.groups()):
        d, h, mi = (int(g or 0) for g in m.groups())
        return now + timedelta(days=d, hours=h, minutes=mi)
    clock = parse_clock(text) or (0, 0)
    base = now.replace(hour=clock[0], minute=clock[1], second=0, microsecond=0)
    for i, wd in enumerate(WEEKDAYS):
        if wd in t or re.search(r"\b" + wd[:3] + r"\b", t):
            delta = (i - now.weekday()) % 7
            r = base + timedelta(days=delta)
            return r + timedelta(days=7) if r <= now else r
    m = re.search(r"\b(" + "|".join(MONTHS) + r")[a-z]*\.?\s+(\d{1,2})", t)
    if m:
        r = base.replace(month=MONTHS.index(m.group(1)) + 1, day=int(m.group(2)))
        return r.replace(year=r.year + 1) if r < now - timedelta(days=1) else r
    if "tomorrow" in t:
        return base + timedelta(days=1)
    if parse_clock(text):
        return base + timedelta(days=1) if base <= now else base
    return None


def main():
    items = read_items(sys.stdin)
    now = datetime.now().astimezone()
    labels = {}
    names = {"current session": "five_hour", "this week": "seven_day", "fable": "fable",
             "chats": "_chats", "cowork": "_cowork", "other": "_other"}
    for x, y, s in items:
        key = re.sub(r"\s+", " ", re.sub(r"[^a-z ]", " ", s.lower())).strip()
        k = names.get(key)
        if k is None:
            # "This week ⌄" / "Current session ⓘ": OCR có thể đọc thêm ký tự lạ phía sau
            for name in ("current session", "this week"):
                if key.startswith(name) and len(key) <= len(name) + 3:
                    k = names[name]
        if k and k not in labels:
            labels[k] = (x, y)
    if "five_hour" not in labels and "seven_day" not in labels:
        sys.exit("Không thấy chữ 'Current session' / 'This week' trên màn hình")

    # Mỗi số % gán cho nhãn gần nhất theo chiều dọc (nằm bên phải nhãn)
    pct = {}
    for x, y, s in items:
        m = re.fullmatch(r"(\d{1,3}(?:[.,]\d+)?)\s*%(.*)", s)
        if not m:
            continue
        if "fable" in m.group(2).lower():          # "15% of Fable limit"
            pct.setdefault("fable", float(m.group(1).replace(",", ".")))
            continue
        cands = [(abs(y - ly), k) for k, (lx, ly) in labels.items() if x > lx + 0.05]
        if not cands:
            continue
        dy, k = min(cands)
        if dy < 0.06 and k not in pct:
            pct[k] = float(m.group(1).replace(",", "."))

    # Dòng "Resets …" gần nhất phía dưới mỗi nhãn chính
    resets = {}
    for k in ("five_hour", "seven_day", "fable"):
        if k not in labels:
            continue
        lx, ly = labels[k]
        below = [(y - ly, s) for x, y, s in items
                 if s.lower().startswith("reset") and 0 < y - ly < 0.08 and abs(x - lx) < 0.15]
        if below:
            r = parse_reset(min(below)[1], now)
            resets[k] = r.isoformat() if r else None

    # Không đọc được số "This week" thì lấy tổng Chats + Cowork + Other (bằng đúng số tuần)
    parts = [pct[k] for k in ("_chats", "_cowork", "_other") if k in pct]
    if "seven_day" not in pct and parts:
        pct["seven_day"] = round(sum(parts), 1)
        resets.setdefault("seven_day", resets.get("fable"))

    out = {"source": "screen"}
    for k in ("five_hour", "seven_day"):
        if k in pct:
            out[k] = {"utilization": pct[k], "resets_at": resets.get(k)}
    if "fable" in pct:
        out["limits"] = [{"kind": "weekly_scoped", "scope": {"model": {"display_name": "Fable"}},
                          "percent": pct["fable"], "resets_at": resets.get("fable") or resets.get("seven_day")}]
    if "five_hour" not in out and "seven_day" not in out:
        sys.exit("Thấy nhãn nhưng không đọc được số %")
    print(json.dumps(out))


if __name__ == "__main__":
    main()
