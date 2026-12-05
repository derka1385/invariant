"""Data loss prevention: find secrets, personal data and confidential markers in any string of a JSON body.

Detection is pattern-based and deliberately conservative. It runs on every string leaf of the
request (messages, system prompt, tools, metadata...) and of the provider's answer. Content it cannot
read (images, audio, files) is reported as `uninspectable` so the policy can refuse it.
ponytail: regexes + Luhn/mod-97 checks; add an ML/NER detector if recall on free-text PII matters.
"""
from __future__ import annotations

import re
from dataclasses import dataclass

PATTERNS: list[tuple[str, re.Pattern]] = [
    ("private_key", re.compile(r"-----BEGIN (?:[A-Z]+ )?PRIVATE KEY-----[\s\S]*?(?:-----END (?:[A-Z]+ )?PRIVATE KEY-----|$)")),
    ("api_key", re.compile(r"\bsk-(?:proj-|ant-[a-z0-9]{2,8}-)?[A-Za-z0-9_\-]{20,}")),
    ("api_key", re.compile(r"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b")),
    ("api_key", re.compile(r"\bgh[pousr]_[A-Za-z0-9]{30,}\b")),
    ("api_key", re.compile(r"\bgithub_pat_[A-Za-z0-9_]{40,}\b")),
    ("api_key", re.compile(r"\bhf_[A-Za-z0-9]{30,}\b")),
    ("api_key", re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{10,}")),
    ("api_key", re.compile(r"\bAIza[0-9A-Za-z_\-]{35}\b")),
    ("api_key", re.compile(r"\b(?:sk|rk)_live_[A-Za-z0-9]{20,}\b")),
    ("credential", re.compile(r"\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}")),
    ("credential", re.compile(r"\b[a-z][a-z0-9+.-]*://[^\s:/@]+:[^\s@/]+@[^\s/]+")),
    ("credential", re.compile(r"(?i)\b(?:password|passwd|pwd|mot de passe|secret|api[_-]?key|access[_-]?token|client[_-]?secret)\b\s*[:=]\s*['\"]?[^\s'\"]{6,}")),
    ("email", re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b")),
    ("iban", re.compile(r"\b[A-Z]{2}\d{2}(?: ?[A-Z0-9]{4}){2,7}(?: ?[A-Z0-9]{1,4})?\b")),
    ("payment_card", re.compile(r"(?<![\d-])(?:\d[ -]?){12,18}\d(?![\d-])")),
    ("national_id", re.compile(r"\b\d{3}-\d{2}-\d{4}\b")),
    ("national_id", re.compile(r"\b[12] ?\d{2} ?(?:0[1-9]|1[0-2]) ?(?:\d{2}|2[AB]) ?\d{3} ?\d{3} ?\d{2}\b")),
    ("phone", re.compile(r"(?<![\w+])(?:\+33 ?|0)[1-9](?:[ .-]?\d{2}){4}(?!\d)")),
    ("phone", re.compile(r"(?<![\w+])\+\d{1,3}[ .-]?\(?\d{2,4}\)?[ .-]?\d{3,4}[ .-]?\d{3,4}(?!\d)")),
    ("confidential", re.compile(r"(?i)\b(?:strictly confidential|confidential|internal only|do not distribute|"
                                r"confidentiel|diffusion restreinte|secret d[ée]fense|under nda)\b")),
]

UNINSPECTABLE_KEYS = {"image_url", "input_audio", "file", "input_image", "image", "document", "audio"}


@dataclass(frozen=True)
class Finding:
    category: str
    start: int
    end: int


def _luhn(digits: str) -> bool:
    total, alt = 0, False
    for ch in reversed(digits):
        d = int(ch)
        if alt:
            d = d * 2 - 9 if d > 4 else d * 2
        total += d
        alt = not alt
    return total % 10 == 0


def _iban_ok(raw: str) -> bool:
    s = raw.replace(" ", "")
    if not 15 <= len(s) <= 34:
        return False
    moved = s[4:] + s[:4]
    return int("".join(str(int(c, 36)) for c in moved)) % 97 == 1


def scan_text(text: str) -> list[Finding]:
    found: list[Finding] = []
    for category, pattern in PATTERNS:
        for m in pattern.finditer(text):
            raw = m.group(0)
            if category == "payment_card":
                digits = re.sub(r"\D", "", raw)
                if not (13 <= len(digits) <= 19 and _luhn(digits)):
                    continue
            if category == "iban" and not _iban_ok(raw):
                continue
            found.append(Finding(category, m.start(), m.end()))
    # Keep the first, longest finding where several overlap (a key inside "api_key=..." is one finding).
    found.sort(key=lambda f: (f.start, -(f.end - f.start)))
    kept: list[Finding] = []
    for f in found:
        if kept and f.start < kept[-1].end:
            continue
        kept.append(f)
    return kept


def redact_text(text: str, categories: set[str]) -> str:
    out, last = [], 0
    for f in scan_text(text):
        if f.category in categories:
            out.append(text[last:f.start])
            out.append(f"[REDACTED:{f.category}]")
            last = f.end
    out.append(text[last:])
    return "".join(out)


def _walk(value, on_text, on_dict):
    if isinstance(value, str):
        return on_text(value)
    if isinstance(value, list):
        return [_walk(v, on_text, on_dict) for v in value]
    if isinstance(value, dict):
        on_dict(value)
        return {k: _walk(v, on_text, on_dict) for k, v in value.items()}
    return value


def scan(body) -> dict[str, int]:
    """Category -> number of findings, over every string in the JSON body."""
    counts: dict[str, int] = {}

    def text(s):
        for f in scan_text(s):
            counts[f.category] = counts.get(f.category, 0) + 1
        return s

    def node(d):
        kind = d.get("type")
        if UNINSPECTABLE_KEYS & d.keys() or (isinstance(kind, str) and kind in UNINSPECTABLE_KEYS - {"file"} | {"image", "document"}):
            counts["uninspectable"] = counts.get("uninspectable", 0) + 1

    _walk(body, text, node)
    return counts


def redact(body, categories: set[str]):
    return _walk(body, lambda s: redact_text(s, categories), lambda d: None)
