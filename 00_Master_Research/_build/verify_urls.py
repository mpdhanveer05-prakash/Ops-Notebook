"""Verify every URL in the resource data files.

- Web pages: HTTP GET (redirects followed), capture status, final URL, <title>, og:title, meta description.
- GitHub repositories/orgs: GitHub REST API (exists, archived flag, last push, stars, description).
- YouTube videos/playlists: oEmbed endpoint (returns title/author only if the video is public).
Results are merged into verification_results.json (existing entries are kept unless re-checked).

Usage:  python verify_urls.py            # verify all URLs
        python verify_urls.py URL [URL]  # re-verify specific URLs
"""
import concurrent.futures as cf
import datetime as dt
import gzip
import html
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import zlib

BUILD = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(BUILD, "data")
OUT = os.path.join(BUILD, "verification_results.json")
UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/130.0 Safari/537.36")
URL_RE = re.compile(r"https?://[^\s;,|)\]]+")
SOFT404 = re.compile(r"(\b404\b|page not found|not found|doesn.t exist|does not exist|"
                     r"no longer available|page unavailable|video unavailable)", re.I)
TODAY = dt.date.today().isoformat()


def load_records():
    recs = []
    for fn in sorted(os.listdir(DATA)):
        if not (fn.startswith("res_") and fn.endswith(".txt")):
            continue
        with open(os.path.join(DATA, fn), encoding="utf-8") as fh:
            for ln, line in enumerate(fh, 1):
                line = line.rstrip("\n")
                if not line.strip() or line.lstrip().startswith("#"):
                    continue
                parts = line.split("|")
                if len(parts) == 21:
                    parts.append("")
                if len(parts) != 22:
                    print(f"[FORMAT] {fn}:{ln} has {len(parts)} fields", file=sys.stderr)
                    continue
                recs.append({"key": parts[0].strip(), "url": parts[4].strip(), "notes": parts[21]})
    return recs


def all_urls(recs):
    urls = []
    for r in recs:
        urls.append(r["url"])
        urls.extend(u.rstrip(".") for u in URL_RE.findall(r["notes"]))
    seen, uniq = set(), []
    for u in urls:
        if u not in seen:
            seen.add(u)
            uniq.append(u)
    return uniq


def _read(resp, limit=600_000):
    raw = resp.read(limit)
    enc = (resp.headers.get("Content-Encoding") or "").lower()
    try:
        if enc == "gzip":
            raw = gzip.decompress(raw)
        elif enc == "deflate":
            raw = zlib.decompress(raw)
    except Exception:
        pass
    charset = resp.headers.get_content_charset() or "utf-8"
    try:
        return raw.decode(charset, errors="replace")
    except LookupError:
        return raw.decode("utf-8", errors="replace")


def _get(url, accept="text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8", timeout=30):
    req = urllib.request.Request(url, headers={
        "User-Agent": UA, "Accept": accept, "Accept-Language": "en-US,en;q=0.9",
        "Accept-Encoding": "gzip, deflate"})
    return urllib.request.urlopen(req, timeout=timeout)


def meta(text, prop):
    m = re.search(r'<meta[^>]+(?:property|name)=["\']%s["\'][^>]*content=["\']([^"\']*)' % re.escape(prop), text, re.I)
    if not m:
        m = re.search(r'<meta[^>]+content=["\']([^"\']*)["\'][^>]*(?:property|name)=["\']%s["\']' % re.escape(prop), text, re.I)
    return html.unescape(m.group(1)).strip() if m else ""


def check_web(url):
    res = {"url": url, "method": "HTTP GET", "checked": TODAY}
    for attempt in range(2):
        t0 = time.time()
        try:
            with _get(url) as resp:
                text = _read(resp)
                res.update(status=resp.status, final_url=resp.geturl(),
                           content_type=resp.headers.get("Content-Type", ""),
                           last_modified=resp.headers.get("Last-Modified", ""))
            m = re.search(r"<title[^>]*>(.*?)</title>", text, re.I | re.S)
            title = html.unescape(re.sub(r"\s+", " ", m.group(1))).strip() if m else ""
            res["title"] = title[:200]
            res["og_title"] = meta(text, "og:title")[:200]
            res["description"] = meta(text, "description")[:300] or meta(text, "og:description")[:300]
            if "application/pdf" in res["content_type"]:
                res["title"] = res["title"] or "(PDF document)"
            res["elapsed_s"] = round(time.time() - t0, 2)
            label = (res["title"] + " " + res["og_title"]).strip()
            res["result"] = "SOFT404?" if label and SOFT404.search(label) and len(label) < 90 else "OK"
            return res
        except urllib.error.HTTPError as e:
            res.update(status=e.code, final_url=getattr(e, "url", url), error=str(e.reason)[:200])
            body = ""
            try:
                body = _read(e, 200_000)
            except Exception:
                pass
            if e.code in (403, 429, 503) and re.search(r"cloudflare|captcha|challenge|access denied|bot", body, re.I):
                res["result"] = "BLOCKED"
            elif e.code in (403, 429, 503, 999):
                res["result"] = "BLOCKED?"
            else:
                res["result"] = "BROKEN"
            return res
        except Exception as e:  # timeouts, DNS, TLS
            res.update(status=None, error=f"{type(e).__name__}: {e}"[:300], result="ERROR")
            time.sleep(2)
    return res


def check_github(url):
    p = urllib.parse.urlparse(url)
    parts = [x for x in p.path.split("/") if x]
    if len(parts) >= 2:
        api = f"https://api.github.com/repos/{parts[0]}/{parts[1]}"
    else:
        api = f"https://api.github.com/users/{parts[0]}"
    res = {"url": url, "method": "GitHub API", "checked": TODAY}
    try:
        with _get(api, accept="application/vnd.github+json") as resp:
            data = json.loads(_read(resp))
        if len(parts) >= 2:
            res.update(status=200, result="OK", final_url=data.get("html_url", url),
                       title=data.get("full_name", ""), description=(data.get("description") or "")[:300],
                       archived=bool(data.get("archived")), pushed_at=data.get("pushed_at", ""),
                       stars=data.get("stargazers_count"), license=(data.get("license") or {}).get("spdx_id", ""))
            if data.get("archived"):
                res["result"] = "ARCHIVED"
        else:
            res.update(status=200, result="OK", final_url=data.get("html_url", url),
                       title=data.get("login", ""), description=(data.get("bio") or data.get("name") or "")[:300],
                       public_repos=data.get("public_repos"))
        return res
    except urllib.error.HTTPError as e:
        if e.code in (403, 429):  # rate limited -> fall back to HTML
            r = check_web(url)
            r["method"] = "HTTP GET (GitHub API rate-limited)"
            return r
        res.update(status=e.code, result="BROKEN", error=str(e.reason))
        return res
    except Exception as e:
        res.update(status=None, result="ERROR", error=f"{type(e).__name__}: {e}"[:300])
        return res


def check_youtube(url):
    res = {"url": url, "method": "YouTube oEmbed", "checked": TODAY}
    if "/@" in url:  # channel handle: plain page fetch
        r = check_web(url)
        r["method"] = "HTTP GET (YouTube channel)"
        return r
    api = "https://www.youtube.com/oembed?format=json&url=" + urllib.parse.quote(url, safe="")
    try:
        with _get(api, accept="application/json") as resp:
            data = json.loads(_read(resp))
        res.update(status=200, result="OK", final_url=url, title=data.get("title", ""),
                   description="by " + data.get("author_name", ""))
    except urllib.error.HTTPError as e:
        res.update(status=e.code, result="BROKEN", error=f"oEmbed {e.code} (video private/removed/invalid)")
    except Exception as e:
        res.update(status=None, result="ERROR", error=f"{type(e).__name__}: {e}"[:300])
    return res


def check(url):
    host = urllib.parse.urlparse(url).netloc.lower()
    if host in ("github.com", "www.github.com"):
        return check_github(url)
    if host.endswith("youtube.com") or host == "youtu.be":
        return check_youtube(url)
    return check_web(url)


def main():
    recs = load_records()
    targets = sys.argv[1:] or all_urls(recs)
    existing = {}
    if os.path.exists(OUT):
        with open(OUT, encoding="utf-8") as fh:
            existing = json.load(fh)
    print(f"Records: {len(recs)}  URLs to check: {len(targets)}")
    with cf.ThreadPoolExecutor(max_workers=12) as ex:
        for res in ex.map(check, targets):
            existing[res["url"]] = res
    with open(OUT, "w", encoding="utf-8") as fh:
        json.dump(existing, fh, indent=1, ensure_ascii=False)
    tally = {}
    for u in targets:
        r = existing[u]
        tally[r["result"]] = tally.get(r["result"], 0) + 1
    print("Summary:", tally)
    for u in targets:
        r = existing[u]
        if r["result"] != "OK":
            print(f"  [{r['result']}] {r.get('status')} {u} -> {r.get('final_url','')} | {r.get('title','')[:70]} | {r.get('error','')}")


if __name__ == "__main__":
    main()
