#!/usr/bin/env python3
"""CueSheet local desktop companion. Python 3.10+, no third-party dependencies."""
import argparse
import copy
import hmac
import json
import os
from pathlib import Path
import secrets
import socket
import threading
import time
import uuid
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit

MAX_BYTES = 8 * 1024 * 1024
MAX_SHOWS = 500
PORT = 8765
def ident(value):
    try:
        return isinstance(value, str) and str(uuid.UUID(value)) == value
    except (ValueError, TypeError, AttributeError):
        return False
def text(value, limit):
    return isinstance(value, str) and len(value) <= limit
def integer(value, lo, hi):
    return type(value) is int and lo <= value <= hi
def valid_show(s):
    if not isinstance(s, dict): return False
    for key, limit in (("name",512),("positionType",128),("showType",512),("showYear",16)):
        if not text(s.get(key),limit): return False
    if not s["name"].strip() or not s["positionType"].strip() or not integer(s.get("quantity"),1,24): return False
    if "createdAt" in s and not integer(s["createdAt"],0,253402300799): return False
    cues=s.get("cues")
    if not isinstance(cues,list) or len(cues)>5000: return False
    last=(0,0)
    for c in cues:
        if not isinstance(c,dict) or not integer(c.get("act"),1,999) or not integer(c.get("scene"),1,999) or not text(c.get("trigger"),8192): return False
        section=(c["act"],c["scene"])
        if section<last: return False
        last=section
        p=c.get("positions")
        if not isinstance(p,dict) or len(p)>24: return False
        for k,v in p.items():
            if k not in {str(i) for i in range(1,25)} or not isinstance(v,dict) or not text(v.get("action"),8192) or not text(v.get("notes"),8192): return False
    return True
def normalize(s):
    result={k:s[k] for k in ("name","showType","showYear","positionType","quantity")}
    if "createdAt" in s: result["createdAt"]=s["createdAt"]
    result["cues"]=[{"act":c["act"],"scene":c["scene"],"trigger":c["trigger"],"positions":{k:{"action":v["action"],"notes":v["notes"]} for k,v in c["positions"].items()}} for c in s["cues"]]
    return result
def encode(obj):
    return json.dumps(obj,ensure_ascii=False,separators=(",",":")).encode("utf-8")
class Conflict(Exception): pass
class Store:
    def __init__(self,path):
        self.path=Path(path)
        self.lock=threading.RLock()
        self.path.parent.mkdir(parents=True,exist_ok=True)
        if self.path.exists():
            self.data=json.loads(self.path.read_text(encoding="utf-8"))
            if not ident(self.data.get("serverId")) or not isinstance(self.data.get("key"),str) or not isinstance(self.data.get("shows"),list) or any(not ident(r.get("id")) or not integer(r.get("revision"),1,2147483647) or not valid_show(r.get("show")) for r in self.data["shows"]):
                raise ValueError("Invalid library file. Restore its .bak copy; no data has been overwritten.")
        else:
            self.data={"serverId":str(uuid.uuid4()),"key":secrets.token_hex(16),"shows":[]}
            self._save(self.data)
    def _save(self, data):
        payload=encode(data)
        if len(payload)>MAX_BYTES-1024: raise ValueError("Library exceeds 8 MB; no changes saved.")
        tmp=self.path.with_suffix(".tmp")
        if self.path.exists():
            backup=self.path.with_suffix(".bak")
            backup.write_bytes(self.path.read_bytes())
        with open(tmp,"wb") as f:
            f.write(payload); f.flush(); os.fsync(f.fileno())
        os.replace(tmp,self.path)
        try: os.chmod(self.path,0o600)
        except OSError: pass
    def snapshot(self):
        with self.lock: return {"serverId":self.data["serverId"],"shows":copy.deepcopy(self.data["shows"])}
    def publish(self,body):
        if not isinstance(body,dict) or body.get("serverId")!=self.data["serverId"] or not ident(body.get("id")) or not integer(body.get("expectedRevision"),0,2147483646) or not valid_show(body.get("show")): raise ValueError("Invalid show or server identity.")
        with self.lock:
            data=copy.deepcopy(self.data)
            old=next((r for r in data["shows"] if r["id"]==body["id"]),None)
            revision=old["revision"] if old else 0
            if revision!=body["expectedRevision"]: raise Conflict("A newer revision exists. Reload before publishing.")
            show=normalize(body["show"])
            if old and old["show"]==show: return {"serverId":data["serverId"],"record":copy.deepcopy(old)}
            record={"id":body["id"],"revision":revision+1,"show":show}
            if old: data["shows"][data["shows"].index(old)]=record
            else:
                if len(data["shows"])>=MAX_SHOWS: raise ValueError("Library has reached 500 shows.")
                data["shows"].append(record)
            self._save(data);self.data=data
            return {"serverId":data["serverId"],"record":copy.deepcopy(record)}
def local_ips():
    ips=set()
    try:
        with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as s:
            s.connect(("192.0.2.1",80));ips.add(s.getsockname()[0])
    except OSError: pass
    try:
        ips.update(socket.gethostbyname_ex(socket.gethostname())[2])
    except OSError: pass
    import ipaddress
    nets=[ipaddress.ip_network(n) for n in ("10.0.0.0/8","172.16.0.0/12","192.168.0.0/16","169.254.0.0/16")]
    return sorted(ip for ip in ips if any(ipaddress.ip_address(ip) in n for n in nets))
class Handler(BaseHTTPRequestHandler):
    server_version="CueSheet/1.4"
    def log_message(self,*args): pass # never log pairing credentials or cue content
    def send_data(self,code,data,ctype="application/json; charset=utf-8"):
        self.send_response(code);self.send_header("Content-Type",ctype);self.send_header("Content-Length",str(len(data)));self.send_header("Cache-Control","no-store");self.send_header("X-Content-Type-Options","nosniff");self.send_header("Referrer-Policy","no-referrer");self.send_header("X-Frame-Options","DENY");self.end_headers();self.wfile.write(data)
    def reply(self,code,obj): self.send_data(code,encode(obj))
    def local(self):
        return self.client_address[0]=="127.0.0.1" and self.headers.get("Host") in (f"127.0.0.1:{self.server.server_port}",f"localhost:{self.server.server_port}")
    def auth(self):
        key=self.headers.get("X-CueSheet-Key","")
        return hmac.compare_digest(key.encode("utf-8"),self.server.store.data["key"].encode("utf-8"))
    def do_GET(self):
        path=urlsplit(self.path).path
        if path=="/" and self.local():
            self.send_data(200,(Path(__file__).parent/"index.html").read_bytes(),"text/html; charset=utf-8");return
        if path=="/api/pair" and self.local():
            self.reply(200,{"key":self.server.store.data["key"],"addresses":[f"{ip}:{self.server.server_port}" for ip in local_ips()]});return
        if path=="/api/shows":
            if not self.auth(): self.reply(401,{"error":"Pairing key rejected"});return
            self.reply(200,self.server.store.snapshot());return
        self.reply(404,{"error":"Not found"})
    def do_POST(self):
        if urlsplit(self.path).path!="/api/shows": self.reply(404,{"error":"Not found"});return
        if not self.auth(): self.reply(401,{"error":"Pairing key rejected"});return
        origin=self.headers.get("Origin")
        if origin and (not self.local() or origin not in (f"http://127.0.0.1:{self.server.server_port}",f"http://localhost:{self.server.server_port}")): self.reply(403,{"error":"Origin rejected"});return
        try:
            n=int(self.headers.get("Content-Length","0"))
            if not 0<n<=MAX_BYTES: raise ValueError("Request size invalid")
            if not self.headers.get("Content-Type","").startswith("application/json"): raise ValueError("JSON required")
            body=json.loads(self.rfile.read(n));result=self.server.store.publish(body);self.reply(200,result)
        except Conflict as e: self.reply(409,{"error":str(e)})
        except (ValueError,TypeError,UnicodeError) as e: self.reply(400,{"error":str(e)})
        except OSError: self.reply(500,{"error":"Could not save library"})
class Server(ThreadingHTTPServer):
    daemon_threads=True
    def __init__(self,address,store):
        self.store=store;super().__init__(address,Handler)
    def get_request(self):
        sock,address=super().get_request();sock.settimeout(15);return sock,address
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--port",type=int,default=PORT)
    parser.add_argument("--data",type=Path,default=Path.home()/".cuesheet"/"library.json")
    parser.add_argument("--no-browser",action="store_true")
    args=parser.parse_args()
    if not 1<=args.port<=65535: parser.error("Invalid port")
    store=Store(args.data)
    with Server(("0.0.0.0",args.port),store) as server:
        url=f"http://127.0.0.1:{server.server_port}/"
        print("CueSheet Companion:",url,flush=True)
        print("iPad address:",", ".join(f"{ip}:{server.server_port}" for ip in local_ips()) or "Find your laptop's private IPv4 address",flush=True)
        print("Pairing key:",store.data["key"],flush=True)
        print("Library:",args.data,"— Ctrl+C to stop. Trusted Wi-Fi only.",flush=True)
        if not args.no_browser: threading.Timer(.3,lambda:webbrowser.open(url)).start()
        try: server.serve_forever()
        except KeyboardInterrupt: pass
if __name__=="__main__": main()
