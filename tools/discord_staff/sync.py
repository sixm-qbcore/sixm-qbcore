"""Local SQLite staff role bridge. Run under the server operator account."""
import argparse, concurrent.futures, json, os, pathlib, re, sqlite3, time
import requests

RANKS = ("helper", "mod", "admin")
def read_config(path):
    cfg = json.loads(path.read_text(encoding="utf-8-sig"))
    def snow(x): return isinstance(x,str) and re.fullmatch(r"[0-9]{17,20}",x)
    if not snow(cfg["guild"]) or not all(snow(k) and v in RANKS for k,v in cfg["roles"].items()):
        raise ValueError("Invalid guild or role map")
    links=cfg["links"]
    if not all(re.fullmatch("[0-9a-f]{64}",k) and snow(v) for k,v in links.items()) or len(set(links.values()))!=len(links):
        raise ValueError("Expected one unique Discord ID per verified game key")
    return cfg

def member_roles(token,guild,uid):
    r=requests.get(f"https://discord.com/api/v10/guilds/{guild}/members/{uid}",
        headers={"Authorization":"Bot "+token},timeout=5,allow_redirects=False)
    if r.status_code==404: return []
    if r.status_code!=200: raise RuntimeError("Discord HTTP "+str(r.status_code))
    m=r.json()
    if m["user"]["id"]!=uid or m["user"].get("bot") or m.get("pending"): return []
    if not isinstance(m["roles"],list): raise ValueError("Invalid roles")
    return m["roles"]

def refresh(db,cfg,fetch,now):
    def resolve(pair):
        key,uid=pair
        try:
            roles=fetch(cfg["guild"],uid)
            rank=max((cfg["roles"][r] for r in roles if r in cfg["roles"]),key=RANKS.index,default=None)
            if rank:return key,rank,min(now+35,cfg.get("until",{}).get(key,now+35))
        except Exception as e:
            print("Staff sync lookup failed:",type(e).__name__,flush=True)
    with concurrent.futures.ThreadPoolExecutor(3) as pool:
        rows=list(filter(None,pool.map(resolve,cfg["links"].items())))
    with db:
        db.execute("DELETE FROM lm_discord_leases")
        db.executemany("INSERT INTO lm_discord_leases(license,rank_name,expires) VALUES(?,?,?)",rows)
    return len(rows)

def main():
    a=argparse.ArgumentParser()
    a.add_argument("data",type=pathlib.Path)
    a.add_argument("--once",action="store_true")
    args=a.parse_args()
    root=args.data.resolve()
    path=root/"discord-staff.json"
    token=os.environ.get("LM_DISCORD_BOT_TOKEN")
    if not token: raise SystemExit("LM_DISCORD_BOT_TOKEN missing")
    db=sqlite3.connect((root/"data/db/leonidamp_core.db").as_uri()+"?mode=rw",uri=True,timeout=3)
    db.execute("CREATE TABLE IF NOT EXISTS lm_discord_leases(license TEXT PRIMARY KEY,rank_name TEXT NOT NULL,expires INTEGER NOT NULL)")
    while True:
        try:
            cfg=read_config(path)
            if cfg.get("automatic"):
                from automatic import connected_links, load_signer
                identities=connected_links(db,load_signer(pathlib.Path(__file__).with_name("worker.dpapi")))
                cfg["links"]={key:pair[0] for key,pair in identities.items()}
                cfg["until"]={key:pair[1] for key,pair in identities.items()}
            count=refresh(db,cfg,lambda g,u:member_roles(token,g,u),int(time.time()))
            if args.once: print("Active grants:",count);return
        except Exception as e:
            try:
                with db:db.execute("DELETE FROM lm_discord_leases")
            except sqlite3.Error:
                pass  # Existing grants still expire in game.
            if args.once:raise
            print("Sync unavailable:",type(e).__name__,flush=True)
        time.sleep(10)
if __name__=="__main__":main()
