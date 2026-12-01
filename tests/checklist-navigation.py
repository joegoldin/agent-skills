#!/usr/bin/env python3
"""Exercise a cross-tab visit and return, including a reused target pane."""
import importlib.util
import os
import sys
import tempfile

spec=importlib.util.spec_from_file_location('navigation',sys.argv[1]);nav=importlib.util.module_from_spec(spec);spec.loader.exec_module(nav)
s='session:'+'1'*36;viewer='block:'+'2'*36;agent='block:'+'3'*36
peer={'id':'owner','pid':400,'rex':{'sessionId':s,'blockId':agent}}
nav.roster=lambda:[peer]
location={viewer:('first','floating',os.getppid(),'markdown-todo-viewer'),agent:('other','tiled',400,'bun')};calls=[]
def rex(*args):
    if args[:2]==('block','inspect'):return {'session_id':s,'block':{'block_id':args[2],'window_id':location[args[2]][0]}}
    if args[:2]==('window','inspect'):return {'layers':[dict(kind=k,layer_id=w,blocks=[{'block_id':b}]) for b,(w,k,*_) in location.items() if w==args[2]]}
    if args[:2]==('block','call'):
        _,_,pid,name=location[args[-2]];return {'foreground':{'pid':pid,'name':name}}
    calls.append(args[-2]);return {}
nav.rex=rex
with tempfile.TemporaryDirectory() as root:
    os.environ['XDG_STATE_HOME']=root
    def run(action,block,*args):
        os.environ['REX_BLOCK']=block;nav.navigate(action,dict(block_id=block,session_id=s),*args)
    run('visit',viewer,'owner');assert calls==['session.focus_block'];run('back',agent);assert calls[1:]==['session.set_layer_state','session.raise_layer','session.focus_block'];calls.clear()
    for name,pid in [('offline',400),('owner',401)]:
        location[agent]=('other','tiled',pid,'bun')
        try:run('visit',viewer,name)
        except ValueError:pass
        else:raise AssertionError('stale target accepted')
        assert not calls
