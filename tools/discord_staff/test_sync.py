import pathlib, sqlite3, tempfile, unittest
from sync import refresh,read_config

class Roles(unittest.TestCase):
    def test_lifecycle(self):
        db=sqlite3.connect(":memory:")
        db.execute("create table lm_discord_leases(license text primary key,rank_name text,expires integer)")
        cfg=dict(guild="1",roles={"2":"helper","3":"admin","4":"mod"},links={"x":"5"})
        for roles,expected in [([],None),(["2"],"helper"),(["3","4"],"admin"),(["4"],"mod"),([],None),(["3"],"admin"),(None,None)]:
            refresh(db,cfg,lambda g,u:roles,100)
            self.assertEqual(db.execute("select * from lm_discord_leases").fetchall(),[("x",expected,135)] if expected else [])
        self.assertEqual(refresh(db,cfg,lambda g,u:1/0,150),0)
    def test_validation(self):
        import json
        with tempfile.TemporaryDirectory() as root:
            p=pathlib.Path(root)/"config.json"
            uid="1"*18
            for roles,links in [({uid:"owner"},{}),({uid:"mod"},{"a"*64:uid,"b"*64:uid})]:
                p.write_text(json.dumps(dict(guild=uid,roles=roles,links=links)))
                with self.assertRaises(ValueError):read_config(p)
import time
from automatic import connected_links,digest
class Automatic(unittest.TestCase):
    def test_refresh(self):
        db=sqlite3.connect(":memory:")
        db.execute("create table leonidamp_users(license,last_seen)")
        db.execute("insert into leonidamp_users values(?,0)",("a"*64,))
        db.execute("create table lm_discord_leases(license text primary key,rank_name text,expires integer)")
        now=int(time.time())
        role="2"*18
        class Response:
            status_code=200
            def json(self):return {"links":rows}
        class Sign:
            def sign(self,message):return b"mock"
        rows=[dict(key=digest("a"*64),id="1"*18,until=now+12)]
        def post(*args,**kw):
            self.assertEqual(kw["json"]["keys"],[digest("a"*64)])
            return Response()
        links=connected_links(db,Sign(),post)
        key="a"*64
        cfg={"guild":"1","links":{key:links[key][0]},"until":{key:links[key][1]},"roles":{role:"admin"}}
        refresh(db,cfg,lambda g,u:[role],now)
        self.assertEqual(db.execute("select expires from lm_discord_leases").fetchone(),(now+12,))
        rows[0]["until"]=now-1
        self.assertFalse(connected_links(db,Sign(),post))
        rows[0]["key"]=digest("b"*64)
        with self.assertRaises(ValueError):connected_links(db,Sign(),post)

if __name__=="__main__": unittest.main()
