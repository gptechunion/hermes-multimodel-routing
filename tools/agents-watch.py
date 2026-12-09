#!/usr/bin/env python3
"""agents-watch — see which model did what in your Hermes chats.

Read-only: opens ~/.hermes/state.db in SQLite read-only mode and never writes.

  python3 agents-watch.py                 # recent chats with their subagents
  python3 agents-watch.py --watch         # live refresh in the terminal
  python3 agents-watch.py --serve         # live page at http://127.0.0.1:8765
  python3 agents-watch.py --session ID    # one chat only
"""
from __future__ import annotations

import argparse
import html
import json
import os
import sqlite3
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

def _hermes_home() -> Path:
    """Hermes home: $HERMES_HOME, else ~/.hermes, else the Windows location."""
    env = os.environ.get("HERMES_HOME")
    if env:
        return Path(env)
    default = Path.home() / ".hermes"
    if default.is_dir():
        return default
    local = os.environ.get("LOCALAPPDATA")
    if local and (Path(local) / "hermes").is_dir():
        return Path(local) / "hermes"
    return default


HERMES_HOME = _hermes_home()
DB = HERMES_HOME / "state.db"


# ---------------------------------------------------------------- data
def load_routes() -> dict[str, str]:
    """model -> route name, only when a model belongs to exactly one route."""
    global _ROUTES_CACHE
    if _ROUTES_CACHE and time.time() - _ROUTES_CACHE[0] < 60:
        return _ROUTES_CACHE[1]
    pairs: list[tuple[str, str]] = []
    try:
        import yaml  # type: ignore
        cfg = yaml.safe_load((HERMES_HOME / "config.yaml").read_text(encoding="utf-8")) or {}
        for o in cfg["delegation"]["backends"]["model_map"]["options"] or []:
            pairs.append((str(o.get("name", "")), str(o.get("model", ""))))
    except Exception:
        # No PyYAML: ask Hermes itself and read the route list line by line.
        import re
        import subprocess
        try:
            text = subprocess.run(["hermes", "config", "get", "delegation.backends.model_map.options"],
                                  capture_output=True, text=True, timeout=20).stdout
        except Exception:
            text = ""
        name = None
        for line in text.splitlines():
            m = re.match(r"^\s*-\s*name:\s*(\S+)", line)
            if m:
                name = m.group(1)
                continue
            m = re.match(r"^\s*model:\s*(\S+)", line)
            if m and name:  # first model: after a route name is the route's own model
                pairs.append((name, m.group(1)))
                name = None
    by_model: dict[str, list[str]] = {}
    for name, model in pairs:
        by_model.setdefault(model, []).append(name)
    result = {m: names[0] for m, names in by_model.items() if len(names) == 1}
    _ROUTES_CACHE = (time.time(), result)
    return result


_ROUTES_CACHE: tuple[float, dict[str, str]] | None = None


def connect() -> sqlite3.Connection:
    if not DB.exists():
        sys.exit(f"No Hermes database at {DB}")
    con = sqlite3.connect(f"file:{DB}?mode=ro", uri=True, timeout=5)
    con.row_factory = sqlite3.Row
    return con


COLS = ("id, parent_session_id, model, billing_provider, title, started_at, ended_at, "
        "end_reason, input_tokens, output_tokens, api_call_count")


def fetch(hours: float, session: str | None, limit: int) -> list[dict]:
    con = connect()
    try:
        if session:
            parents = con.execute(f"SELECT {COLS} FROM sessions WHERE id = ?", (session,)).fetchall()
        else:
            since = time.time() - hours * 3600
            parents = con.execute(
                f"""SELECT {COLS} FROM sessions s
                    WHERE parent_session_id IS NULL
                      AND (started_at >= ? OR id IN (SELECT parent_session_id FROM sessions WHERE started_at >= ?))
                      AND EXISTS (SELECT 1 FROM sessions c WHERE c.parent_session_id = s.id)
                    ORDER BY started_at DESC LIMIT ?""",
                (since, since, limit),
            ).fetchall()
        out = []
        for p in parents:
            kids = con.execute(
                f"SELECT {COLS} FROM sessions WHERE parent_session_id = ? ORDER BY started_at", (p["id"],)
            ).fetchall()
            out.append({"chat": dict(p), "agents": [dict(k) for k in kids]})
        return out
    finally:
        con.close()


def demo_data() -> list[dict]:
    """Made-up sample chats for screenshots and trying the viewer without Hermes."""
    now = time.time()

    def a(model, prov, start, length, tok, done=True):
        return {"model": model, "billing_provider": prov, "started_at": now - start,
                "ended_at": (now - start + length) if done else None, "end_reason": "agent_close",
                "input_tokens": tok * 900, "output_tokens": tok * 100}

    return [
        {"chat": {"id": "demo-1", "title": "Ship v2 of the billing service", "model": "gpt-6.2-sol",
                  "started_at": now - 900},
         "agents": [a("gpt-6-luna", "openai-codex", 880, 4, 7),
                    a("claude-opus-5-5", "anthropic", 860, 250, 58),
                    a("gpt-6.2-sol", "openai-codex", 600, 120, 33),
                    a("gpt-6.2-sol", "openai-codex", 90, 0, 21, done=False)]},
        {"chat": {"id": "demo-2", "title": "Summarize this week's support tickets", "model": "gpt-6.2-sol",
                  "started_at": now - 4000},
         "agents": [a("gpt-6-luna", "openai-codex", 3990, 6, 12), a("gpt-6-luna", "openai-codex", 3985, 5, 9)]},
    ]


DEMO_ROUTES = {"gpt-6-luna": "fast", "gpt-6.2-sol": "dev", "claude-opus-5-5": "deep"}


def status(row: dict) -> str:
    if not row.get("ended_at"):
        return "running"
    reason = (row.get("end_reason") or "").lower()
    return "failed" if any(w in reason for w in ("error", "fail", "interrupt")) else "done"


def duration(row: dict) -> str:
    start = row.get("started_at") or 0
    end = row.get("ended_at") or time.time()
    s = int(max(0, end - start))
    return f"{s // 60}m {s % 60:02d}s" if s >= 60 else f"{s}s"


def tokens(row: dict) -> str:
    n = (row.get("input_tokens") or 0) + (row.get("output_tokens") or 0)
    return f"{n / 1000:.1f}k" if n else "-"


# ---------------------------------------------------------------- terminal
C = {"running": "\033[1;33m", "done": "\033[1;32m", "failed": "\033[1;31m", "dim": "\033[2m", "end": "\033[0m"}


def render_text(data: list[dict], routes: dict[str, str]) -> str:
    if not data:
        return "No chats with subagents in this window. Ask Hermes to 'split this into subtasks' and run again."
    lines = []
    for item in data:
        chat = item["chat"]
        title = chat.get("title") or chat["id"][:24]
        when = time.strftime("%H:%M", time.localtime(chat.get("started_at") or 0))
        lines.append(f"\n{C['dim']}{when}{C['end']}  \033[1m{title}\033[0m  "
                     f"{C['dim']}main: {chat.get('model')}{C['end']}")
        agents = item["agents"]
        for i, a in enumerate(agents):
            st = status(a)
            branch = "└─" if i == len(agents) - 1 else "├─"
            route = routes.get(a.get("model") or "", "")
            route = f"[{route}]" if route else ""
            lines.append(f"  {branch} {route:<7}{a.get('model'):<20} {C[st]}{st:<8}{C['end']} "
                         f"{duration(a):>8}  {tokens(a):>7} tok  {C['dim']}{a.get('billing_provider') or ''}{C['end']}")
    return "\n".join(lines)


# ---------------------------------------------------------------- web
PAGE = """<!doctype html><html><head><meta charset="utf-8"><title>Hermes agents</title>
<style>
:root{color-scheme:light dark;--b:#8884;--m:#888}
body{font:14px/1.5 -apple-system,system-ui,sans-serif;max-width:960px;margin:32px auto;padding:0 16px}
h1{font-size:20px;margin:0 0 4px}.sub{color:var(--m);margin-bottom:24px}
.chat{border:1px solid var(--b);border-radius:12px;padding:14px 16px;margin:0 0 14px}
.t{font-weight:600}.meta{color:var(--m);font-size:12px}
table{width:100%;border-collapse:collapse;margin-top:8px;table-layout:fixed}
td:nth-child(1){width:70px}td:nth-child(2){width:32%}td:nth-child(4){width:90px}td{padding:5px 6px;border-top:1px solid var(--b)}
.pill{padding:1px 8px;border-radius:99px;font-size:12px;font-weight:600}
.running{background:#f5a62333;color:#c77d00}.done{background:#2ecc7133;color:#1e8449}.failed{background:#e74c3c33;color:#c0392b}
.route{font-family:ui-monospace,monospace;font-size:12px;border:1px solid var(--b);border-radius:6px;padding:0 6px}
.r{text-align:right;color:var(--m)}
</style></head><body>
<h1>Hermes agents</h1><div class="sub">Live, read-only. Refreshes every 3 s. Last updated <span id="u"></span>.</div>
<div id="root"></div>
<script>
async function tick(){
  const r = await fetch('/api'); const d = await r.json();
  document.getElementById('u').textContent = new Date().toLocaleTimeString();
  document.getElementById('root').innerHTML = d.html;
}
tick(); setInterval(tick, 3000);
</script></body></html>"""


def render_html(data: list[dict], routes: dict[str, str]) -> str:
    if not data:
        return "<p>No chats with subagents yet. Ask Hermes to “split this into subtasks”.</p>"
    out = []
    for item in data:
        chat = item["chat"]
        title = html.escape(chat.get("title") or chat["id"][:24])
        when = time.strftime("%Y-%m-%d %H:%M", time.localtime(chat.get("started_at") or 0))
        rows = []
        for a in item["agents"]:
            st = status(a)
            route = routes.get(a.get("model") or "", "")
            rows.append(
                f"<tr><td>{f'<span class=route>{html.escape(route)}</span>' if route else ''}</td>"
                f"<td>{html.escape(a.get('model') or '')}</td>"
                f"<td class=meta>{html.escape(a.get('billing_provider') or '')}</td>"
                f"<td><span class='pill {st}'>{st}</span></td>"
                f"<td class=r>{duration(a)}</td><td class=r>{tokens(a)} tok</td></tr>")
        out.append(f"<div class=chat><div class=t>{title}</div>"
                   f"<div class=meta>{when} · main model: {html.escape(chat.get('model') or '')} · "
                   f"{len(item['agents'])} subagent(s)</div><table>{''.join(rows)}</table></div>")
    return "".join(out)


def serve(args: argparse.Namespace) -> None:
    class H(BaseHTTPRequestHandler):
        def do_GET(self):  # noqa: N802
            if self.path.startswith("/api"):
                body = json.dumps({"html": render_html(fetch(args.hours, args.session, args.limit), load_routes())})
                ctype = "application/json"
            else:
                body, ctype = PAGE, "text/html; charset=utf-8"
            data = body.encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def log_message(self, *a):
            pass

    srv = ThreadingHTTPServer(("127.0.0.1", args.port), H)
    print(f"Open http://127.0.0.1:{args.port}  (Ctrl+C to stop)")
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


# ---------------------------------------------------------------- main
def main() -> None:
    ap = argparse.ArgumentParser(description="See which model did what in your Hermes chats (read-only).")
    ap.add_argument("--hours", type=float, default=24, help="look back this many hours (default 24)")
    ap.add_argument("--session", help="show one chat by session id")
    ap.add_argument("--limit", type=int, default=15, help="max chats to show (default 15)")
    ap.add_argument("--watch", action="store_true", help="refresh in the terminal every 3 s")
    ap.add_argument("--serve", action="store_true", help="serve a live page on 127.0.0.1")
    ap.add_argument("--port", type=int, default=8765)
    ap.add_argument("--demo", action="store_true", help="show made-up sample data (no database needed)")
    args = ap.parse_args()

    if args.demo:
        global fetch, load_routes
        fetch = lambda *_: demo_data()  # noqa: E731
        load_routes = lambda: DEMO_ROUTES  # noqa: E731

    if args.serve:
        serve(args)
        return
    if args.watch:
        try:
            while True:
                print("\033[2J\033[H", end="")
                print(render_text(fetch(args.hours, args.session, args.limit), load_routes()))
                print(f"\n{C['dim']}refreshing every 3 s · Ctrl+C to stop{C['end']}")
                time.sleep(3)
        except KeyboardInterrupt:
            return
    print(render_text(fetch(args.hours, args.session, args.limit), load_routes()))


if __name__ == "__main__":
    main()
