#!/usr/bin/env python3
"""Open a checklist over the calling Rex pane, never over the focused window by guesswork."""
import hashlib
import json
import math
import os
import re
from pathlib import Path
import subprocess
import sys


def rex(*args):
    result = subprocess.run(['rex', '--autostart=false', '--timeout', '5s', *args], capture_output=True, text=True)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or 'Rex request failed')
    return json.loads(result.stdout)


def rect(node, block):
    if node.get('block_id') == block:
        return node['rect']
    if split := node.get('split'):
        return rect(split['before'], block) or rect(split['after'], block)


def float_bounds(area, cols, rows, lines):
    if not area or cols < 45 or rows < 14:
        return None
    x,y,w,h = area
    fw = min(1/3, w*(cols-4)/cols)
    width = max(1, math.floor(cols*fw/w))
    # Older top-level checklists start folded; archived tasks should not force a split.
    roots = [i for i, line in enumerate(lines) if line.startswith('# ')]
    if len(roots)>1:
        lines = lines[:roots[0]] + [lines[i] for i in roots[:-1]] + lines[roots[-1]:]
    visual = sum(max(1, math.ceil(len(line.expandtabs()) / max(1, width-10))) for line in lines)
    if visual > min(24, rows-8):
        return None
    fh = h*min(rows-3, max(12,visual+8))/rows
    return [x+w-fw-w/cols, y+h/rows, fw, fh]


def main(file):
    file = Path(file).resolve(strict=True)
    viewer = os.environ.get('PI_CHECKLIST_VIEWER') or str(Path(__file__).with_name('checklist-view'))
    who = rex('whoami', '--json')
    block, session, window = who['block_id'], who['session_id'], who['window_id']
    if block != os.environ.get('REX_BLOCK') or not session.startswith('session:') or not window.startswith('window:'):
        raise RuntimeError('Could not verify the calling Rex pane')
    layers = rex('window','inspect',window,'--json')['layers']
    area = next((r for l in layers if (r:=rect(l['layout'],block))), None)
    if not area:
        raise RuntimeError('Calling pane no longer in this window')
    size = rex('block','call','-s',session,'-b',block,'size')
    label = 'Checklist · '+file.parent.name+' · '+hashlib.sha256(os.fsencode(file)).hexdigest()[:8]
    others=[]
    for layer in layers:
        for b in layer['blocks']:
            # The Rex terminal may report /usr/bin/login even for a direct command.
            if b.get('flavor') != 'com.superlogical.terminal.shell' or not re.fullmatch(r'Checklist · .+ · [0-9a-f]{8}', b.get('label','')): continue
            if b['label']==label:
                if layer['kind']=='floating':
                    rex('api','call','-s',session,'session.set_layer_state',json.dumps({'layer_id':layer['layer_id'],'state':'normal','focus':False}))
                    rex('api','call','-s',session,'session.raise_layer',json.dumps({'layer_id':layer['layer_id']}))
                return {'block_ids':[b['block_id']],'reused':True}
            others.append((b['block_id'],layer['kind']))
    bounds=float_bounds(area,size['columns'],size['rows'],file.read_text().splitlines())
    layout={'block':{'flavor':'com.superlogical.terminal.shell','label':label,'options':{'command':[viewer,str(file)],'shell':'none','login':False,'cwd':os.getcwd()}}}
    if bounds and not others:
        return rex('api','call','-s',session,'session.new_layer',json.dumps({'window_id':window,'layout':layout,'bounds':bounds,'focus':False}))
    anchor=next((bid for bid,kind in others if kind=='tiled'),block)
    direction='vertical' if anchor!=block or size['columns']<105 else 'horizontal'
    opened=rex('api','call','-s',session,'session.new_split',json.dumps({'anchor_id':anchor,'layout':layout,'direction':direction,'side':'after','ratio':0.5,'focus':False}))
    for bid,kind in others:
        if kind=='floating':
            rex('api','call','-s',session,'session.move_block',json.dumps({'block_id':bid,'anchor_block_id':opened['block_ids'][0],'direction':'vertical'}))
    return opened

if __name__=='__main__':
    try:
        if len(sys.argv)!=2: raise ValueError('Usage: checklist-open FILE.md')
        print(json.dumps(main(sys.argv[1])))
    except (OSError, ValueError, KeyError, RuntimeError) as error:
        sys.exit(str(error))
