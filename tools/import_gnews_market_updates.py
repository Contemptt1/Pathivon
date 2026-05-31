#!/usr/bin/env python3

from __future__ import annotations

import argparse
import json
import os
import re
import ssl
import sys
import time
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any
from urllib.error import HTTPError
from urllib.parse import urlencode


ROOT = Path(__file__).resolve().parents[1]
CONFIG_PATH = ROOT / "data/market_update_sources/gnews_queries.json"
OUTPUT_DIR = ROOT / "data/market_update_candidates"
API_URL = "https://gnews.io/api/v4/search"
DEFAULT_EXCLUDED_KEYWORDS = [
    "accused",
    "arrested",
    "attacker",
    "attack",
    "shooting",
    "killed",
    "murder",
    "crime",
    "police",
    "lawsuit",
    "court",
    "correspondents’ dinner",
    "correspondents' dinner",
]


def slugify(value: str) -> str:
    normalized = re.sub(r"[^a-z0-9]+", "-", value.lower()).strip("-")
    return re.sub(r"-{2,}", "-", normalized)


def resolve_api_key(cli_value: str | None) -> str:
    if cli_value:
        return cli_value

    env_value = os.environ.get("GNEWS_API_KEY")
    if env_value:
        return env_value

    raise RuntimeError(
        "Missing GNews API key. Set GNEWS_API_KEY or pass --api-key."
    )


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Import GNews articles into Pathivon market update candidate JSON files."
    )
    parser.add_argument("--api-key", help="GNews API key. Prefer GNEWS_API_KEY env var.")
    parser.add_argument("--config", default=str(CONFIG_PATH), help="Path to query config JSON.")
    parser.add_argument("--output-dir", default=str(OUTPUT_DIR), help="Output directory for market update candidate JSON files.")
    parser.add_argument("--days-back", type=int, default=7, help="Only request articles newer than this many days.")
    parser.add_argument("--dry-run", action="store_true", help="Fetch and print what would be written without changing files.")
    parser.add_argument("--max-per-query", type=int, default=None, help="Override max articles per query from config.")
    return parser.parse_args()


def fetch_json(url: str, context: ssl.SSLContext) -> dict[str, Any]:
    request = urllib.request.Request(
        url,
        headers={"User-Agent": "Pathivon/1.0 (+https://pathivon.app)"},
    )
    delay = 2.0

    for attempt in range(6):
        try:
            with urllib.request.urlopen(request, context=context, timeout=60) as response:
                return json.load(response)
        except HTTPError as error:
            if error.code != 429 or attempt == 5:
                raise

            retry_after = error.headers.get("Retry-After")
            if retry_after and retry_after.isdigit():
                time.sleep(float(retry_after))
            else:
                time.sleep(delay)
                delay *= 2

    raise RuntimeError("Failed to fetch GNews payload")


def load_query_config(path: Path) -> list[dict[str, Any]]:
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, list):
        raise ValueError(f"{path} must contain a JSON array.")
    return data


def normalize_text(value: str | None) -> str:
    if not value:
        return ""
    return value.casefold()


def contains_keyword(text: str, keyword: str) -> bool:
    pattern = r"\b" + re.escape(keyword.casefold()) + r"\b"
    return re.search(pattern, text) is not None


def article_domain(article: dict[str, Any]) -> str:
    source_url = article.get("url")
    if not isinstance(source_url, str):
        return ""
    match = re.match(r"^https?://([^/]+)", source_url)
    return match.group(1).casefold() if match else ""


def domain_allowed(domain: str, allowed_domains: list[str]) -> bool:
    if not domain:
        return False

    for allowed in allowed_domains:
        allowed = allowed.casefold()
        if domain == allowed or domain.endswith(f".{allowed}"):
            return True

    return False


def passes_filters(article: dict[str, Any], query_config: dict[str, Any]) -> tuple[bool, str | None]:
    domain = article_domain(article)
    allowed_domains = [value.casefold() for value in query_config.get("allowed_domains", []) if isinstance(value, str)]
    if allowed_domains and not domain_allowed(domain, allowed_domains):
        return False, f"domain not allowed: {domain or 'unknown'}"

    title = normalize_text(article.get("title"))
    description = normalize_text(article.get("description"))
    content = normalize_text(article.get("content"))
    title_only = title
    title_and_description = " ".join(part for part in [title, description] if part)
    combined = " ".join(part for part in [title_and_description, content] if part)

    excluded_keywords = DEFAULT_EXCLUDED_KEYWORDS + [
        value for value in query_config.get("excluded_keywords", []) if isinstance(value, str)
    ]
    for keyword in excluded_keywords:
        if contains_keyword(title_only, keyword):
            return False, f"excluded keyword matched: {keyword}"

    required_in_text = [
        value.casefold()
        for value in query_config.get("required_terms_any_in_text", [])
        if isinstance(value, str)
    ]
    if required_in_text and not any(term in combined for term in required_in_text):
        return False, "missing required relevance terms in article text"

    required_in_title_or_description = [
        value.casefold()
        for value in query_config.get("required_terms_any_in_title_or_description", [])
        if isinstance(value, str)
    ]
    if required_in_title_or_description and not any(
        term in title_and_description for term in required_in_title_or_description
    ):
        return False, "missing required relevance terms in title/description"

    return True, None


def load_existing_updates(output_dir: Path) -> tuple[dict[str, dict[str, Any]], dict[str, Path]]:
    by_source_url: dict[str, dict[str, Any]] = {}
    by_slug: dict[str, Path] = {}

    for path in sorted(output_dir.glob("*.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            continue
        slug = data.get("slug")
        source_url = data.get("source_url")
        if isinstance(slug, str):
            by_slug[slug] = path
        if isinstance(source_url, str):
            by_source_url[source_url] = data | {"_path": str(path)}

    return by_source_url, by_slug


def choose_filename(
    article: dict[str, Any],
    query_slug_prefix: str,
    output_dir: Path,
    existing_by_source_url: dict[str, dict[str, Any]],
    existing_by_slug: dict[str, Path],
) -> tuple[str, Path]:
    source_url = article["url"]
    if source_url in existing_by_source_url:
        existing = existing_by_source_url[source_url]
        slug = existing["slug"]
        return slug, Path(existing["_path"])

    published_at = article.get("publishedAt", "")[:10]
    source_name = article.get("source", {}).get("name", "source")
    base_slug = slugify(f"{query_slug_prefix}-{published_at}-{source_name}-{article['title']}")
    slug = base_slug[:120].strip("-")
    counter = 2

    while slug in existing_by_slug:
        suffix = f"-{counter}"
        slug = f"{base_slug[: max(1, 120 - len(suffix))].strip('-')}{suffix}"
        counter += 1

    return slug, output_dir / f"{slug}.json"


def normalize_summary(article: dict[str, Any]) -> str:
    candidates = [
        article.get("description"),
        article.get("content"),
        article.get("title"),
    ]
    for candidate in candidates:
        if isinstance(candidate, str) and candidate.strip():
            return candidate.strip()
    return "Imported from GNews."


def normalize_update(
    article: dict[str, Any],
    query_config: dict[str, Any],
    slug: str,
) -> dict[str, Any]:
    summary = normalize_summary(article)
    source_name = article.get("source", {}).get("name") or "Unknown source"

    return {
        "slug": slug,
        "update_type": "news",
        "ingestion_source": "api",
        "source_name": source_name,
        "source_url": article["url"],
        "title": article["title"],
        "summary": summary,
        "pathivon_takeaway": summary,
        "published_at": article["publishedAt"],
        "is_featured": False,
        "is_active": True,
        "review_status": "imported_unreviewed",
        "import_metadata": {
            "provider": "gnews",
            "query": query_config["query"],
            "query_slug_prefix": query_config["slug_prefix"],
            "image": article.get("image"),
        },
        "tags": query_config["tags"],
    }


def fetch_articles(
    api_key: str,
    query_config: dict[str, Any],
    days_back: int,
    max_override: int | None,
    context: ssl.SSLContext,
) -> list[dict[str, Any]]:
    from_date = (datetime.now(timezone.utc) - timedelta(days=days_back)).replace(microsecond=0)
    params = {
        "apikey": api_key,
        "q": query_config["query"],
        "lang": query_config.get("lang", "en"),
        "country": query_config.get("country", "us"),
        "max": max_override or query_config.get("max", 5),
        "from": from_date.isoformat().replace("+00:00", "Z"),
    }
    url = f"{API_URL}?{urlencode(params)}"
    payload = fetch_json(url, context)
    articles = payload.get("articles", [])
    if not isinstance(articles, list):
        raise ValueError(f"Unexpected GNews response for query {query_config['query']!r}")
    return articles


def main() -> None:
    args = parse_args()
    api_key = resolve_api_key(args.api_key)
    config_path = Path(args.config)
    output_dir = Path(args.output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)

    query_configs = load_query_config(config_path)
    existing_by_source_url, existing_by_slug = load_existing_updates(output_dir)
    context = ssl.create_default_context()

    written = 0
    skipped = 0
    for query_config in query_configs:
        articles = fetch_articles(
            api_key=api_key,
            query_config=query_config,
            days_back=args.days_back,
            max_override=args.max_per_query,
            context=context,
        )

        for article in articles:
            article_url = article.get("url")
            article_title = article.get("title")
            if not isinstance(article_url, str) or not isinstance(article_title, str):
                continue

            passed, skip_reason = passes_filters(article, query_config)
            if not passed:
                skipped += 1
                print(f"Skipped: {article_title} [{skip_reason}]")
                continue

            slug, path = choose_filename(
                article=article,
                query_slug_prefix=query_config["slug_prefix"],
                output_dir=output_dir,
                existing_by_source_url=existing_by_source_url,
                existing_by_slug=existing_by_slug,
            )
            payload = normalize_update(article, query_config, slug)

            if args.dry_run:
                print(f"Would write {path.name}: {payload['title']}")
            else:
                path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
                print(f"Wrote {path.name}: {payload['title']}")

            existing_by_source_url[article_url] = payload | {"_path": str(path)}
            existing_by_slug[slug] = path
            written += 1
            time.sleep(0.2)

    if args.dry_run:
        print(f"Dry run complete. {written} files would be written or updated, {skipped} skipped.")
    else:
        print(f"Import complete. {written} candidate files written or updated in {output_dir}; {skipped} skipped.")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:  # pragma: no cover
        print(f"error: {error}", file=sys.stderr)
        raise
