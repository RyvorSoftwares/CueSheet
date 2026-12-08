import unittest
import tempfile
from pathlib import Path
from urllib.request import Request,urlopen
from urllib.error import HTTPError
import threading
import uuid
import json
from companion import Store, Server, Conflict, valid_show
def sample():
    return {"name":"Panto","showYear":"2026","showType":"Pantomime","positionType":"Follow Spot","quantity":2,"createdAt":1700000000,"cues":[{"act":1,"scene":1,"trigger":"Comics entry","positions":{"1":{"action":"Off","notes":""},"2":{"action":"On comics","notes":"Centre"}}}]}
class SyncTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();self.path=Path(self.temp.name)/"library.json";self.store=Store(self.path);self.id=str(uuid.uuid4())
    def tearDown(self): self.temp.cleanup()
    def body(self,rev=0): return {"serverId":self.store.data["serverId"],"id":self.id,"expectedRevision":rev,"show":sample()}
    def test_roundtrip_conflict_persistence(self):
        r=self.store.publish(self.body());self.assertEqual(r["record"]["revision"],1)
        self.assertEqual(Store(self.path).snapshot(),self.store.snapshot())
        with self.assertRaises(Conflict): self.store.publish(self.body())
        b=self.body(1);b["show"]["cues"][0]["positions"]["2"]["action"]="Off";r=self.store.publish(b);self.assertEqual(r["record"]["revision"],2)
        self.assertEqual(self.store.publish({**b,"expectedRevision":2})["record"]["revision"],2)
        self.assertTrue(self.path.with_suffix(".bak").exists())
    def test_validation(self):
        b=self.body();b["show"]["quantity"]=25
        with self.assertRaises(ValueError): self.store.publish(b)
        b=self.body();b["show"]["cues"].append({"act":1,"scene":0,"trigger":"","positions":{}})
        self.assertFalse(valid_show(b["show"]))
    def test_http(self):
        with Server(("127.0.0.1",0),self.store) as server:
            worker=threading.Thread(target=server.serve_forever,daemon=True);worker.start()
            base=f"http://127.0.0.1:{server.server_port}"
            try:
                with self.assertRaises(HTTPError) as ctx: urlopen(base+"/api/shows")
                self.assertEqual(ctx.exception.code,401)
                headers={"X-CueSheet-Key":self.store.data["key"],"Content-Type":"application/json"}
                req=Request(base+"/api/shows",data=json.dumps(self.body()).encode(),headers=headers)
                with urlopen(req) as r: self.assertEqual(json.load(r)["record"]["revision"],1)
                with urlopen(Request(base+"/api/shows",headers=headers)) as r: self.assertEqual(json.load(r)["shows"][0]["show"],sample())
                with self.assertRaises(HTTPError) as ctx: urlopen(req)
                self.assertEqual(ctx.exception.code,409)
            finally: server.shutdown();worker.join()
if __name__=="__main__": unittest.main()
