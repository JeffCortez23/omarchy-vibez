#!/usr/bin/env python3
"""Fetch lyrics from LRCLIB as JSON for omarchy-vibez.

Queries LRCLIB (https://lrclib.net) with security validation and local caching.
Supports synced LRC lyrics and plain lyrics fallback.
"""

import argparse
import hashlib
import json
import os
import re
import stat
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import zlib

VERSION = "0.2.0"
UA = f"omarchy-vibez/{VERSION} (https://github.com/JeffCortez23/omarchy-vibez)"
API = "https://lrclib.net/api"

# Security bounds
MAX_RESPONSE_BYTES = 512 * 1024       # 512 KiB max raw HTTP response bytes
MAX_DECOMPRESSED_BYTES = 512 * 1024   # 512 KiB max decompressed JSON bytes
MAX_CACHE_ENTRY_BYTES = 512 * 1024    # 512 KiB max cache file size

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


def safe_decompress_gzip(raw: bytes, max_bytes: int = MAX_DECOMPRESSED_BYTES) -> bytes:
    """Decompress gzip content with bounded output length to prevent decompression bombs."""
    decompressor = zlib.decompressobj(16 + zlib.MAX_WBITS)
    decompressed = []
    total_decompressed = 0
    chunk_size = 32 * 1024

    for i in range(0, len(raw), chunk_size):
        part = decompressor.decompress(raw[i:i + chunk_size], max_bytes - total_decompressed + 1)
        total_decompressed += len(part)
        if total_decompressed > max_bytes:
            raise ValueError(f"Decompressed gzip content exceeded maximum limit of {max_bytes} bytes")
        decompressed.append(part)

    part = decompressor.flush(max_bytes - total_decompressed + 1)
    total_decompressed += len(part)
    if total_decompressed > max_bytes:
        raise ValueError(f"Decompressed gzip content exceeded maximum limit of {max_bytes} bytes")
    decompressed.append(part)

    return b"".join(decompressed)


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
            # Bound downloaded bytes from HTTP stream
            chunks = []
            total_read = 0
            while True:
                chunk = resp.read(32 * 1024)
                if not chunk:
                    break
                total_read += len(chunk)
                if total_read > MAX_RESPONSE_BYTES:
                    raise ValueError(f"HTTP response exceeded maximum limit of {MAX_RESPONSE_BYTES} bytes")
                chunks.append(chunk)
            raw = b"".join(chunks)

            # Bound gzip decompression if compressed
            if resp.headers.get("Content-Encoding") == "gzip":
                raw = safe_decompress_gzip(raw, MAX_DECOMPRESSED_BYTES)

            if len(raw) > MAX_DECOMPRESSED_BYTES:
                raise ValueError(f"Response payload exceeded maximum limit of {MAX_DECOMPRESSED_BYTES} bytes")

            return json.loads(raw.decode("utf-8", "replace"))
    except urllib.error.HTTPError as exc:
        if exc.code in (400, 404):
            return None
        raise


def open_secure_cache_dir(cache_path: str) -> int | None:
    """Open cache directory returning an owner-checked no-follow directory file descriptor."""
    try:
        os.makedirs(cache_path, mode=0o700, exist_ok=True)
        # Pre-check that path is a directory and not a symlink owned by current user
        st_l = os.lstat(cache_path)
        if stat.S_ISLNK(st_l.st_mode) or not stat.S_ISDIR(st_l.st_mode) or st_l.st_uid != os.getuid():
            return None

        flags = os.O_RDONLY | getattr(os, "O_DIRECTORY", 0) | getattr(os, "O_NOFOLLOW", 0)
        dir_fd = os.open(cache_path, flags)
        st = os.fstat(dir_fd)
        if st.st_uid != os.getuid() or not stat.S_ISDIR(st.st_mode):
            os.close(dir_fd)
            return None

        # Enforce owner-only permissions (0700)
        if (st.st_mode & 0o077) != 0:
            os.fchmod(dir_fd, 0o700)
        return dir_fd
    except OSError:
        return None


def read_cache_entry(dir_fd: int, filename: str, ttl: int) -> dict | None:
    """Read cache data through an owner-checked no-follow descriptor."""
    fd = -1
    try:
        flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0)
        fd = os.open(filename, flags, dir_fd=dir_fd)
        st = os.fstat(fd)
        if st.st_uid != os.getuid() or not stat.S_ISREG(st.st_mode):
            return None
        if st.st_size > MAX_CACHE_ENTRY_BYTES:
            return None
        if time.time() - st.st_mtime > ttl:
            return None
        raw = os.read(fd, MAX_CACHE_ENTRY_BYTES + 1)
        if len(raw) > MAX_CACHE_ENTRY_BYTES:
            return None
        return json.loads(raw.decode("utf-8", "replace"))
    except (OSError, ValueError, json.JSONDecodeError):
        return None
    finally:
        if fd >= 0:
            try:
                os.close(fd)
            except OSError:
                pass


def write_cache_entry(dir_fd: int, filename: str, data: dict) -> bool:
    """Publish cache data atomically through owner-checked no-follow descriptors."""
    tmp_name = f".tmp-{os.getpid()}-{time.time_ns()}-{hashlib.sha256(os.urandom(16)).hexdigest()[:8]}.json"
    tmp_fd = -1
    try:
        payload = json.dumps(data, ensure_ascii=False).encode("utf-8")
        if len(payload) > MAX_CACHE_ENTRY_BYTES:
            return False

        flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0)
        tmp_fd = os.open(tmp_name, flags, 0o600, dir_fd=dir_fd)
        st = os.fstat(tmp_fd)
        if st.st_uid != os.getuid() or not stat.S_ISREG(st.st_mode):
            return False

        total = 0
        while total < len(payload):
            written = os.write(tmp_fd, payload[total:])
            if written <= 0:
                break
            total += written

        if total != len(payload):
            return False

        os.fsync(tmp_fd)
        os.close(tmp_fd)
        tmp_fd = -1

        # Atomically replace destination file using dir_fd
        os.replace(tmp_name, filename, src_dir_fd=dir_fd, dst_dir_fd=dir_fd)
        return True
    except (OSError, ValueError):
        return False
    finally:
        if tmp_fd >= 0:
            try:
                os.close(tmp_fd)
            except OSError:
                pass
            try:
                os.unlink(tmp_name, dir_fd=dir_fd)
            except OSError:
                pass


def cached_fetch(key: str, ttl: int, produce_fn) -> dict:
    if not key or not isinstance(key, str):
        return produce_fn()

    # Use deterministic SHA256 hex digest for bounded filename
    filename = hashlib.sha256(key.encode("utf-8")).hexdigest() + ".json"

    dir_fd = open_secure_cache_dir(CACHE_DIR)
    if dir_fd is None:
        # Fallback without cache if secure cache directory cannot be verified
        return produce_fn()

    try:
        cached = read_cache_entry(dir_fd, filename, ttl)
        if cached is not None:
            return cached

        data = produce_fn()
        if data and isinstance(data, dict):
            write_cache_entry(dir_fd, filename, data)
        return data
    finally:
        try:
            os.close(dir_fd)
        except OSError:
            pass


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
