#!/usr/bin/env python3
"""Live view of the OpenUI Lang a Tara hub streams to its round display.

For a split-screen shot: the laptop shows the raw OpenUI Lang typing out
while the hub's round screen builds the same card.

    python3 tools/openui_stream_viewer.py --demo                # no hub: replays a sample
    python3 tools/openui_stream_viewer.py --hub <host> [--user <name>]

Then open http://127.0.0.1:8765 (full screen it). The hub's event stream only
listens on its own loopback, so this reads it over ssh (key auth), with
`curl -N` on the hub. Standard library only; nothing is installed on the hub.
"""
import argparse
import json
import queue
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

LATEST = {"seq": 0, "text": "", "done": True, "at": 0.0}
LOCK = threading.Lock()
CLIENTS = []  # one queue.Queue per open browser stream


def publish(seq, text, done):
    with LOCK:
        LATEST.update(seq=seq, text=text, done=done, at=time.time())
        payload = json.dumps(LATEST)
        for q in list(CLIENTS):
            q.put(payload)


def read_hub(hub, user, url):
    cmd = [
        "ssh", "-o", "BatchMode=yes", "-o", "ServerAliveInterval=10",
        f"{user}@{hub}", f"curl -sN {url}",
    ]
    while True:
        print(f"[viewer] connecting to {user}@{hub} ...", flush=True)
        try:
            proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True, bufsize=1)
            event, data = "", []
            for line in proc.stdout:
                line = line.rstrip("\r\n")
                if line.startswith("event:"):
                    event = line[6:].strip()
                elif line.startswith("data:"):
                    data.append(line[5:].lstrip())
                elif line == "":
                    if event == "genui" and data:
                        try:
                            d = json.loads("\n".join(data))
                            publish(int(d.get("seq", 0)), str(d.get("text", "")), bool(d.get("done")))
                        except (ValueError, TypeError):
                            pass
                    event, data = "", []
            proc.wait()
        except OSError as e:
            print(f"[viewer] ssh failed: {e}", flush=True)
        print("[viewer] stream ended; reconnecting in 3 s", flush=True)
        time.sleep(3)


def demo_loop(sample):
    seq = 0
    while True:
        seq += 1
        publish(seq, "", False)
        time.sleep(1.5)
        for i in range(0, len(sample) + 1, 6):
            publish(seq, sample[:i], False)
            time.sleep(0.08)
        publish(seq, sample, True)
        time.sleep(8)


PAGE = r"""<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<title>Tara answers in OpenUI Lang</title>
<style>
  :root { --bg:#0e0f11; --panel:#16181b; --ink:#f3efe8; --dim:#8a857c;
          --copper:#c8834a; --green:#6faf7c; --red:#d9663d; --blue:#8fb4d9; }
  * { box-sizing:border-box; }
  html,body { margin:0; height:100%; background:var(--bg); color:var(--ink);
    font-family:-apple-system,"DM Sans",system-ui,sans-serif; }
  .wrap { height:100%; display:grid; grid-template-rows:auto 1fr auto; padding:4vh 5vw; gap:3vh; }
  header { display:flex; align-items:baseline; gap:1.2rem; }
  h1 { margin:0; font-size:clamp(1.4rem,2.6vw,2.4rem); font-weight:600; letter-spacing:-.01em; }
  h1 b { color:var(--copper); font-weight:600; }
  .status { font-size:clamp(.8rem,1.1vw,1rem); color:var(--dim); display:flex; align-items:center; gap:.5rem; }
  .dot { width:.6rem; height:.6rem; border-radius:50%; background:var(--dim); }
  .dot.live { background:var(--copper); animation:pulse 1s infinite; }
  .dot.done { background:var(--green); }
  @keyframes pulse { 50% { opacity:.35; } }
  pre { margin:0; padding:3vh 3vw; background:var(--panel); border-radius:18px;
    border:1px solid #262a2f; overflow:auto;
    font-family:"JetBrains Mono","SF Mono",Menlo,monospace;
    font-size:clamp(1rem,2vw,1.9rem); line-height:1.55; white-space:pre-wrap; word-break:break-word; }
  .id { color:var(--blue); } .comp { color:var(--copper); font-weight:600; }
  .str { color:var(--green); } .num { color:#e2c27a; } .act { color:var(--red); font-weight:600; }
  .eq,.p { color:var(--dim); }
  .cursor { display:inline-block; width:.6ch; background:var(--copper); animation:pulse .8s infinite; }
  .empty { color:var(--dim); font-style:italic; }
  footer { color:var(--dim); font-size:clamp(.75rem,1vw,.95rem); display:flex; justify-content:space-between; }
</style></head>
<body><div class="wrap">
  <header>
    <h1>Tara answers in <b>OpenUI Lang</b></h1>
    <div class="status"><span id="dot" class="dot"></span><span id="state">waiting for "Hey Tara"</span></div>
  </header>
  <pre id="code"><span class="empty">Say "Hey Tara, is the pan hot?"</span></pre>
  <footer><span>Gemini streams it line by line; the round display renders each line as it lands.</span>
    <span id="meta"></span></footer>
</div>
<script>
const COMPONENTS = new Set(["Stack","Title","Callout","PanTemp","CameraPeek","Stat","Steps","Button"]);
function esc(s){return s.replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;");}
function highlight(src){
  const out=[]; const re=/("(?:[^"\\]|\\.)*"?)|(@[A-Za-z]+)|(\b[A-Z][A-Za-z]*\b)(?=\()|(-?\b\d+(?:\.\d+)?\b)|(\b[a-z_][A-Za-z0-9_]*\b)(?=\s*=)|(=)|([()\[\]{},:])/g;
  let last=0, m;
  while((m=re.exec(src))){
    out.push(esc(src.slice(last,m.index)));
    const t=esc(m[0]);
    if(m[1]) out.push('<span class="str">'+t+'</span>');
    else if(m[2]) out.push('<span class="act">'+t+'</span>');
    else if(m[3]) out.push('<span class="'+(COMPONENTS.has(m[3])?'comp':'id')+'">'+t+'</span>');
    else if(m[4]) out.push('<span class="num">'+t+'</span>');
    else if(m[5]) out.push('<span class="id">'+t+'</span>');
    else if(m[6]) out.push('<span class="eq">'+t+'</span>');
    else out.push('<span class="p">'+t+'</span>');
    last=re.lastIndex;
  }
  out.push(esc(src.slice(last)));
  return out.join("");
}
const code=document.getElementById("code"), dot=document.getElementById("dot"),
      state=document.getElementById("state"), meta=document.getElementById("meta");
let shown="", target="", done=true, seq=-1, t0=0, timer=null;
function render(){
  code.innerHTML = shown ? highlight(shown)+(done&&shown===target?'':'<span class="cursor">&nbsp;</span>')
                         : (done ? '<span class="empty">Say "Hey Tara, is the pan hot?"</span>'
                                 : '<span class="cursor">&nbsp;</span>');
  code.scrollTop = code.scrollHeight;
}
function tick(){  // type the gap out a few characters at a time, like the stream
  if(shown.length < target.length && target.startsWith(shown)){
    shown = target.slice(0, shown.length + Math.max(2, Math.ceil((target.length-shown.length)/12)));
  } else { shown = target; }
  render();
  if(shown===target){ clearInterval(timer); timer=null; }
}
function apply(d){
  if(d.seq !== seq){ seq=d.seq; shown=""; t0=performance.now(); }
  target=d.text||""; done=!!d.done;
  dot.className = "dot " + (done ? (target ? "done" : "") : "live");
  state.textContent = !target && !done ? "Gemini is answering..." : done ? (target ? "card complete" : "waiting for \"Hey Tara\"") : "streaming";
  meta.textContent = target ? (target.split("\n").filter(l=>l.trim()).length+" lines, "+target.length+" chars") : "";
  if(!timer) timer=setInterval(tick, 30);
  render();
}
const es=new EventSource("/stream");
es.onmessage=e=>apply(JSON.parse(e.data));
</script></body></html>"""


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_GET(self):
        if self.path == "/":
            body = PAGE.encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        elif self.path == "/stream":
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Cache-Control", "no-cache")
            self.end_headers()
            q = queue.Queue()
            with LOCK:
                CLIENTS.append(q)
                q.put(json.dumps(LATEST))
            try:
                while True:
                    try:
                        payload = q.get(timeout=15)
                        self.wfile.write(f"data: {payload}\n\n".encode())
                    except queue.Empty:
                        self.wfile.write(b": keepalive\n\n")
                    self.wfile.flush()
            except (BrokenPipeError, ConnectionResetError):
                pass
            finally:
                with LOCK:
                    if q in CLIENTS:
                        CLIENTS.remove(q)
        else:
            self.send_error(404)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--hub", help="hub host name or address (required unless --demo)")
    ap.add_argument("--user", default="pi", help="ssh user on the hub (default: pi)")
    ap.add_argument("--url", default="http://127.0.0.1:8088/api/session/events",
                    help="the hub's SSE stream, as seen from the hub itself")
    ap.add_argument("--port", type=int, default=8765, help="local port for the page")
    ap.add_argument("--demo", action="store_true", help="replay a sample card, no hub")
    a = ap.parse_args()
    if not a.demo and not a.hub:
        ap.error("--hub is required (or use --demo)")
    if a.demo:
        fixture = Path(__file__).resolve().parents[1] / "flutter/openui_round/test/fixtures/genui_sample.txt"
        sample = fixture.read_text() if fixture.exists() else 'root = Stack([t])\nt = Title("Demo")\n'
        threading.Thread(target=demo_loop, args=(sample,), daemon=True).start()
    else:
        threading.Thread(target=read_hub, args=(a.hub, a.user, a.url), daemon=True).start()
    srv = ThreadingHTTPServer(("127.0.0.1", a.port), Handler)
    print(f"[viewer] open http://127.0.0.1:{a.port}  (Ctrl-C to stop)", flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        sys.exit(0)


if __name__ == "__main__":
    main()
