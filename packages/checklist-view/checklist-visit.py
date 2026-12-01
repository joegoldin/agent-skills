#!/usr/bin/env python3
"""Resolve optional Pi owner badges on demand. Never focus a Markdown-supplied pane."""
import hashlib
import json
import os
from pathlib import Path
import re
import socket
import struct
import subprocess
import sys
import tempfile
import time


def roster():
    # Use a short-lived, scoped client rather than maintaining a second presence registry.
    agent = Path(os.environ.get('PI_CODING_AGENT_DIR') or Path.home()/'.pi/agent')
    with socket.socket(socket.AF_UNIX) as sock:
        sock.settimeout(1.5)
        sock.connect(str(agent/'intercom/broker.sock'))
        with sock.makefile('rb') as reader:
            def send(frame):
                data = json.dumps(frame).encode(); sock.sendall(struct.pack('>I', len(data))+data)
            def recv():
                size = reader.read(4)
                if len(size)!=4: raise ValueError('Intercom disconnected')
                length, = struct.unpack('>I',size)
                if length>1048576: raise ValueError('Invalid Intercom response')
                return json.loads(reader.read(length))
            now = int(time.time()*1000)
            scope = os.environ.get('PI_INTERCOM_SCOPE_ID','').strip()
            send(dict(type='register',session=dict(name='checklist-navigation',cwd=os.getcwd(),model='',pid=os.getpid(),startedAt=now,lastActivity=now),**({'scopeId':scope} if scope else {})))
            if recv().get('type')!='registered': raise ValueError('Intercom registration unavailable')
            send(dict(type='list',requestId='visit'))
            for _ in range(100):
                frame=recv()
                if frame.get('type')=='sessions' and frame.get('requestId')=='visit':return frame['sessions']
            raise ValueError('Intercom roster unavailable')


def rex(*args):
    p=subprocess.run(['rex','--autostart=false','--timeout=2s',*args],capture_output=True,text=True,timeout=3)
    if p.returncode: raise ValueError('Rex location unavailable')
    return json.loads(p.stdout)


def locate(session,block,pid):
    if not re.fullmatch(r'session:[0-9a-f-]{36}',session) or not re.fullmatch(r'block:[0-9a-f-]{36}',block):raise ValueError('Unknown Rex location')
    info=rex('block','inspect',block,'--json')
    if info['session_id']!=session or info['block']['block_id']!=block:raise ValueError('Pane moved or closed')
    view=rex('window','inspect',info['block']['window_id'],'--json')
    layer=next((l for l in view['layers'] if any(b['block_id']==block for b in l['blocks'])),None)
    fg=rex('block','call','-s',session,'-b',block,'process').get('foreground') or {}
    if not layer or not pid or fg.get('pid')!=pid:raise ValueError('Pane occupant changed or is busy')
    return layer,fg


def focus(session,block,layer):
    def call(method,args):rex('api','call','-s',session,method,json.dumps(args))
    if layer['kind']=='floating':
        call('session.set_layer_state',dict(layer_id=layer['layer_id'],state='normal',focus=False))
        call('session.raise_layer',dict(layer_id=layer['layer_id']))
    call('session.focus_block',dict(block_id=block))


def bookmark(block):
    folder=Path(os.environ.get('XDG_STATE_HOME') or Path.home()/'.local/state')/'checklist-view/returns'
    folder.mkdir(parents=True,mode=0o700,exist_ok=True)
    return folder/hashlib.sha256(block.encode()).hexdigest()


def navigate(action,who,owner=None):
    session,block=who['session_id'],who['block_id']
    if block!=os.environ.get('REX_BLOCK'):raise ValueError('Could not verify calling pane')
    if action=='back':
        path=bookmark(block)
        if not path.is_file():raise ValueError('No checklist to return to from this pane')
        record=json.loads(path.read_text());locate(session,block,record['agentPid'])
        target=record['block'];layer,fg=locate(session,target,record['viewerPid'])
        if fg.get('name')!='markdown-todo-viewer':raise ValueError('Checklist preview is no longer open')
        focus(session,target,layer);path.unlink(missing_ok=True);return
    peer=next((p for p in roster() if p['id']==owner),None)
    if not peer:raise ValueError('Owner offline')
    loc=peer.get('rex') or {};target=loc.get('blockId','')
    if loc.get('sessionId')!=session:raise ValueError('Owner is outside this Rex session')
    layer,_=locate(session,target,peer['pid']);_,fg=locate(session,block,os.getppid())
    if fg.get('name')!='markdown-todo-viewer':raise ValueError('Caller is not the checklist preview')
    path=bookmark(target)
    with tempfile.NamedTemporaryFile(mode='w',dir=path.parent,delete=False) as f:
        json.dump(dict(block=block,viewerPid=fg['pid'],agentPid=peer['pid']),f)
    try:
        focus(session,target,layer);os.replace(f.name,path)
    finally:Path(f.name).unlink(missing_ok=True)


if __name__=='__main__':
    try:
        args=sys.argv[1:]
        if args!=['back'] and not(len(args)==2 and args[0]=='visit'):raise ValueError('Usage: checklist-visit visit ID | back')
        navigate(args[0],rex('whoami','--json'),*args[1:])
    except (ValueError,KeyError,TypeError,OSError,subprocess.TimeoutExpired) as err:sys.exit(str(err))
