"""Compare a local FTS5 prototype with current NetBuilder English retrieval."""

import argparse
import gzip
import json
from pathlib import Path
import re
import sqlite3
import time


STOP_WORDS = set(
    "a an and between can do does for how i in is it on the to using what".split()
)


def search(db, question):
    words = re.findall(r"[^\W_]+", question.lower())
    terms = dict.fromkeys(word for word in words if word not in STOP_WORDS)
    if not terms:
        return []
    query = " OR ".join(f'"{term}"' for term in terms)
    return [
        row[0]
        for row in db.execute(
            "SELECT id FROM knowledge WHERE knowledge MATCH ? "
            "ORDER BY bm25(knowledge, 0, 8, 5, 1), id LIMIT 5",
            (query,),
        )
    ]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("export", type=Path)
    parser.add_argument("sqlite_output", type=Path)
    args = parser.parse_args()
    source = args.export.read_bytes()
    corpus = json.loads(source)
    args.sqlite_output.touch(exist_ok=False)
    with sqlite3.connect(args.sqlite_output) as db:
        db.execute(
            "CREATE VIRTUAL TABLE knowledge USING fts5("
            "id UNINDEXED, title, terms, body, tokenize='unicode61')"
        )
        for kind in ("topics", "playbooks", "facts"):
            db.executemany(
                "INSERT INTO knowledge VALUES (?, ?, ?, ?)",
                (
                    (
                        f"{kind}:{item['id']}",
                        item["title"],
                        " ".join(item["terms"]),
                        json.dumps(item["sections"], ensure_ascii=False),
                    )
                    for item in corpus[kind]
                ),
            )
        query_started = time.perf_counter()
        current_correct, fts_correct, fts_top_five = 0, 0, 0
        for row in corpus["queries"]:
            expected = row["expected"]
            current = row["current"]
            results = search(db, row["query"])
            current_correct += expected == f"topics:{current}"
            fts_correct += results[:1] == [expected]
            fts_top_five += expected in results
            print(f"{expected:25} current={current or '-':22} fts={next(iter(results), '-')}")
        elapsed_ms = (time.perf_counter() - query_started) * 1000
        total = len(corpus["queries"])
        print(f"Current top 1: {current_correct}/{total}")
        print(f"FTS5 top 1: {fts_correct}/{total}, top 5: {fts_top_five}/{total}")
        print(f"FTS5 query batch: {elapsed_ms:.1f} ms")
    print(f"JSON: {len(source):,} bytes; gzip JSON: {len(gzip.compress(source)):,} bytes")
    print(f"Indexed database: {args.sqlite_output.stat().st_size:,} bytes")


if __name__ == "__main__":
    main()
