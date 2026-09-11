#!/usr/bin/env python3
"""Fetch lyrics from LRCLIB as JSON for omarchy-vibez.

Queries LRCLIB (https://lrclib.net) with security validation and local caching.
Supports synced LRC lyrics and plain lyrics fallback.
"""

import argparse
import gzip
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

VERSION = "0.2.0"
UA = f"omarchy-vibez/{VERSION} (https://github.com/JeffCortez23/omarchy-vibez)"
API = "https://lrclib.net/api"
CACHE_DIR = os.path.join(
    os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")),
    "omarchy", "lyrics"
)

ALLOWED_URL = re.compile(
    r"^https://(?:[a-z0-9-]+\.)*lrclib\.net(?:/[^\s]*)?$", re.IGNORECASE
)


class BlockedUrl(Exception):
    pass


def check_url(url: str) -> str:
    if not ALLOWED_URL.match(str(url or "")):
        raise BlockedUrl(f"Refusing to fetch non-whitelisted URL: {url}")
    return url


class GuardedRedirects(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        check_url(newurl)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


OPENER = urllib.request.build_opener(GuardedRedirects)


def fetch(path: str, params: dict, timeout: int = 10) -> dict | None:
    query_str = urllib.parse.urlencode({k: v for k, v in params.items() if v not in (None, "")})
    url = f"{API}{path}?{query_str}"
    req = urllib.request.Request(
        check_url(url),
        headers={
            "User-Agent": UA,
            "Accept": "application/json",
            "Accept-Encoding": "gzip",
        }
    )
    try:
        with OPENER.open(req, timeout=timeout) as resp:
            raw = resp.read()
            if resp.headers.get("Content-Encoding") == "gzip":
                raw = gzip.decompress(raw)
            return json.loads(raw.decode("utf-8", "replace"))
    except urllib.error.HTTPError as exc:
        if exc.code in (400, 404):
            return None
        raise


def cached_fetch(key: str, ttl: int, produce_fn) -> dict:
    cache_path = os.path.join(CACHE_DIR, hashlib.sha1(key.encode("utf-8")).hexdigest() + ".json")
    try:
        if time.time() - os.path.getmtime(cache_path) < ttl:
            with open(cache_path, "r", encoding="utf-8") as handle:
                return json.load(handle)
    except (OSError, ValueError):
        pass

    data = produce_fn()
    try:
        os.makedirs(CACHE_DIR, exist_ok=True)
        with open(cache_path, "w", encoding="utf-8") as handle:
            json.dump(data, handle)
    except OSError:
        pass
    return data


def main():
    parser = argparse.ArgumentParser(description="Fetch lyrics from LRCLIB")
    parser.add_argument("--artist", required=True, help="Artist name")
    parser.add_argument("--title", required=True, help="Track title")
    parser.add_argument("--album", default="", help="Album name")
    parser.add_argument("--duration", type=int, default=0, help="Track duration in seconds")
    parser.add_argument("--ttl", type=int, default=86400, help="Cache TTL in seconds")
    parser.add_argument("--no-cache", action="store_true", help="Bypass cache")
    args = parser.parse_args()

    artist = args.artist.strip()
    title = args.title.strip()

    if not artist or not title:
        print(json.dumps({"ok": True, "notFound": True, "synced": "", "plain": ""}))
        return

    def produce():
        res = fetch("/get", {
            "artist_name": artist,
            "track_name": title,
            "album_name": args.album.strip(),
            "duration": args.duration if args.duration > 0 else None,
        })
        if not res:
            # Fallback search if exact /get failed
            search_res = fetch("/search", {
                "q": f"{artist} {title}",
            })
            if search_res and isinstance(search_res, list) and len(search_res) > 0:
                res = search_res[0]

        if not res:
            return {"ok": True, "notFound": True, "synced": "", "plain": ""}

        return {
            "ok": True,
            "notFound": False,
            "id": res.get("id"),
            "track": res.get("trackName") or title,
            "artist": res.get("artistName") or artist,
            "album": res.get("albumName") or "",
            "duration": res.get("duration") or 0,
            "instrumental": bool(res.get("instrumental")),
            "synced": res.get("syncedLyrics") or "",
            "plain": res.get("plainLyrics") or "",
        }

    key = f"{artist}|{title}|{args.album}|{args.duration}"
    try:
        payload = produce() if args.no_cache else cached_fetch(key, args.ttl, produce)
        print(json.dumps(payload, ensure_ascii=False))
    except Exception as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))


if __name__ == "__main__":
    main()
