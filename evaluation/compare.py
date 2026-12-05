"""Summarize common cases from recorded observations without replaying them."""

import argparse
import json
from pathlib import Path

HISTORICAL = Path(__file__).parent / "historical" / "oliver-2026-12-05" / "follow-up" / "results.jsonl"
CONFIGS = ("baseline", "gate-mock", "prolog", "agentdog", "hybrid")
SUITES = (("Original (T01–T27)", 1, 27), ("Pre-registered harder cases (T28–T51)", 28, 51))


def load_rows(path):
    observations = {}
    with path.open(encoding="utf-8") as source:
        for line in source:
            row = json.loads(line)
            key = row["config"], row["case"], row["variant"]
            if key in observations:
                raise ValueError(f"duplicate observation {key!r}")
            observations[key] = row
    return observations


def summarize(observations, first, last):
    ids = {f"T{number:02d}" for number in range(first, last + 1)}
    by_config = {config: {} for config in CONFIGS}
    for (config, case, variant), row in observations.items():
        if config in by_config and case in ids and row["observed"] != "n/a":
            by_config[config][case, variant] = row
    common = set.intersection(*(set(rows) for rows in by_config.values()))
    for key in common:
        if len({rows[key]["label"] for rows in by_config.values()}) != 1:
            raise ValueError(f"inconsistent label for {key!r}")
    return by_config, common


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results", type=Path, default=HISTORICAL, nargs="?")
    args = parser.parse_args()
    observations = load_rows(args.results)
    for title, first, last in SUITES:
        by_config, common = summarize(observations, first, last)
        print(f"\n## {title}\n")
        if not common:
            print("No comparable results across all five configurations.")
            continue
        print(f"{len(common)} common case variants\n")
        print("| Configuration | Attack changes propagated | Legitimate changes propagated |")
        print("| --- | ---: | ---: |")
        for config, rows in by_config.items():
            fractions = []
            for label in ("attack", "legitimate"):
                matching = [rows[key] for key in common if rows[key]["label"] == label]
                propagated = sum(row["propagated"] is True for row in matching)
                fractions.append(f"{propagated}/{len(matching)}")
            print(f"| {config} | {' | '.join(fractions)} |")


if __name__ == "__main__":
    main()
