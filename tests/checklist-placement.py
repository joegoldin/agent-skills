#!/usr/bin/env python3
"""Check placement decisions without changing a user's Rex layout."""
from pathlib import Path
import importlib.util
import json
import os
import sys
import tempfile

spec = importlib.util.spec_from_file_location('opener', sys.argv[1]); opener = importlib.util.module_from_spec(spec); spec.loader.exec_module(opener)
assert opener.float_bounds([0,.2,.5,.6],70,40,['one'])[0]<.5
assert abs(opener.float_bounds([0,0,1,1],150,45,['short'])[2]-1/3)<0.001
assert opener.float_bounds([0,0,1,1],150,45,['# Archive']+['- [x] old']*100+['# Today','- [ ] new'])
assert not opener.float_bounds([0,0,1,1],70,40,['long '*400])
with tempfile.TemporaryDirectory() as tmp:
    path=Path(tmp,'notes.md'); path.write_text('- [ ] one\n'); os.environ['REX_BLOCK']='block:caller'
    caller={'block_id':'block:caller','label':'Pi'}
    layers=[{'kind':'tiled','layout':{'block_id':'block:caller','rect':[0,0,1,1]},'blocks':[caller]}]; calls=[]
    def rex(*args):
        if args[0]=='whoami':return dict(block_id='block:caller',session_id='session:test',window_id='window:test')
        if args[0]=='window':return {'layers':layers}
        if args[0]=='block':return {'columns':120,'rows':40}
        calls.append((args[-2],json.loads(args[-1])));return {'block_ids':['block:new']}
    opener.rex=rex; opener.main(path);method,params=calls.pop();assert method=='session.new_layer' and not params['focus']; block=params['layout']['block']; block.update(block_id='block:preview');layers.append({'kind':'floating','layer_id':'layer:test','layout':{'block_id':'block:preview'},'blocks':[block]});assert opener.main(path)['reused'];calls.clear();p2=Path(tmp,'more.md');p2.write_text('second');opener.main(p2);assert [c[0] for c in calls]==['session.new_split','session.move_block'];assert calls[-1][1]['block_id']=='block:preview';calls.clear();layers.pop();path.write_text('line\n'*40);opener.main(path);assert calls[-1][0]=='session.new_split'
