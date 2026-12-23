#!/usr/bin/env python3
"""Turns Spotify links into the song list that LyricsCheck reads.

  python3 scripts/songs-from-spotify.py links.txt > songs.tsv

links.txt holds song links, one per line. In Spotify, select songs and press Command-C, then paste them there.
A link to a public playlist works too. Only the public pages of those songs are read, without a login.
"""
import concurrent.futures
import html
import json
import re
import sys
import urllib.request


def page(path):
    request = urllib.request.Request(f"https://open.spotify.com/{path}", headers={"User-Agent": "Mozilla/5.0"})
    return urllib.request.urlopen(request, timeout=20).read().decode()


def entity(kind, name):
    data = re.search(r'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>', page(f"embed/{kind}/{name}"), re.S)
    return json.loads(data.group(1))["props"]["pageProps"]["state"]["data"]["entity"]


def song(name):
    try:
        track = entity("track", name)
        # "Artist · Album · Song · Year"
        about = re.search(r'<meta property="og:description" content="([^"]*)"', page(f"track/{name}"))
        parts = html.unescape(about.group(1)).split(" · ") if about else []
        album = " · ".join(parts[1:-2]) if len(parts) >= 4 else ""
        # Spotify tells an app on this Mac only the first artist.
        fields = [track["name"], track["artists"][0]["name"], album, str(track["duration"] / 1000)]
        return "\t".join(field.replace("\t", " ") for field in fields)
    except Exception as error:
        print(f"Skipped {name}: {type(error).__name__}", file=sys.stderr)


names = []
for kind, name in re.findall(r"(track|playlist)[/:]([A-Za-z0-9]{22})", open(sys.argv[1]).read()):
    if kind == "track":
        names.append(name)
    else:
        names += [item["uri"].split(":")[-1] for item in entity("playlist", name)["trackList"] if ":track:" in item["uri"]]

with concurrent.futures.ThreadPoolExecutor(4) as pool:
    for line in pool.map(song, dict.fromkeys(names)):
        if line:
            print(line)
