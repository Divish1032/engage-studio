#!/usr/bin/env python3
"""Compiles Ad Accelerator's HaGeZi ads.txt + popups.txt into a WebKit WKContentRuleList JSON file."""
import json
import re
import sys
from pathlib import Path

DOMAIN_RE = re.compile(
    r"^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+$"
)

def build_rules(filters_dir: Path, output_path: Path) -> None:
    domains = set()
    for name in ("ads.txt", "popups.txt"):
        p = filters_dir / name
        if not p.exists():
            continue
        for line in p.read_text(errors="ignore").splitlines():
            s = line.strip().lower()
            if s and not s.startswith("#") and not s.startswith("!") and DOMAIN_RE.match(s):
                domains.add(s)

    rules = []
    # Individual rules compile in ~1.3s in WebKit C++ (disjunctions `|` are unsupported by WKContentRuleList).
    for d in sorted(domains):
        escaped = d.replace(".", r"\.")
        rules.append({
            "trigger": {
                "url-filter": rf"^https?://([^/]+\.)?{escaped}[:/]",
                "load-type": ["third-party"],
            },
            "action": {"type": "block"},
        })

    # Conservative cosmetic rules for zero-flash hiding on high-traffic platforms.
    rules.extend([
        {
            "trigger": {"url-filter": ".*", "if-domain": ["*youtube.com"]},
            "action": {
                "type": "css-display-none",
                "selector": "ytd-display-ad-renderer, ytd-promoted-sparkles-web-renderer, ytd-in-feed-ad-layout-renderer, ytd-ad-slot-renderer, ytd-banner-promo-renderer, #masthead-ad, ytd-mealbar-promo-renderer",
            },
        },
        {
            "trigger": {"url-filter": ".*", "if-domain": ["*reddit.com"]},
            "action": {
                "type": "css-display-none",
                "selector": "shreddit-ad-post, shreddit-comments-page-ad, shreddit-dynamic-ad-link, .promotedlink",
            },
        },
    ])

    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(json.dumps(rules, separators=(",", ":")))
    print(f"Generated {len(rules)} WebKit content rules ({len(domains)} unique ads+popups domains) -> {output_path}")

if __name__ == "__main__":
    if len(sys.argv) != 3:
        print(f"Usage: {sys.argv[0]} <filters_dir> <output_json>", file=sys.stderr)
        sys.exit(1)
    build_rules(Path(sys.argv[1]), Path(sys.argv[2]))
