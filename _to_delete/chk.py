import lupa,glob,json,sys
from lupa import LuaRuntime
L=LuaRuntime()
for f in ['client/main.lua','server/tables.lua','server/wheel.lua','shared/config.lua']:
    r=L.eval("function(s) local f,e=load(s) if f then return 'ok' else return e end end")(open(f).read()); print(f,r)
ks=None
for f in sorted(glob.glob('locales/*.json')):
    d=json.load(open(f)); 
    if ks is None: ks=set(d)
    print(f,len(d),set(d)==ks)
