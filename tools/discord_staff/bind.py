"""Run only after independently verifying both accounts."""
import argparse,json,sqlite3,pathlib,os
from sync import read_config

def bind(root,player,discord):
    path=root/"discord-staff.json"
    cfg=read_config(path)
    db=sqlite3.connect((root/"data/db/leonidamp_core.db").resolve().as_uri()+"?mode=ro",uri=True)
    row=db.execute("SELECT license FROM leonidamp_users WHERE id=?",(player,)).fetchone()
    db.close()
    if not row: raise ValueError("Unknown persistent user ID")
    key=row[0]
    if discord=="unlink": cfg["links"].pop(key,None)
    else:
        if key in cfg["links"] and cfg["links"][key]!=discord: raise ValueError("Unlink first")
        cfg["links"][key]=discord
    temp=path.with_suffix(".new")
    temp.write_text(json.dumps(cfg,indent=2),encoding="utf8")
    read_config(temp)
    os.replace(temp,path)
    print("Updated account link for user",player)
if __name__=="__main__":
    a=argparse.ArgumentParser()
    a.add_argument("data",type=pathlib.Path)
    a.add_argument("user_id",type=int)
    a.add_argument("discord_id_or_unlink")
    args=a.parse_args()
    bind(args.data,args.user_id,args.discord_id_or_unlink)
