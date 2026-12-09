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
from tempfile import NamedTemporaryFile


def rex_command(*args):
    result = subprocess.run(['rex', '--autostart=false', '--timeout', '5s', *args], capture_output=True, text=True)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or 'Rex request failed')
    return result.stdout


def rex(*args):
    try:
        return json.loads(rex_command(*args))
    except json.JSONDecodeError as error:
        raise RuntimeError('Invalid Rex response') from error


def rect(node, block):
    if node.get('block_id') == block:
        return node['rect']
    if split := node.get('split'):
        return rect(split['before'], block) or rect(split['after'], block)


MIN_PREVIEW_COLUMNS = 34
MIN_PREVIEW_ROWS = 12
SPLIT_RATIO = 0.6


def float_bounds(area, cols, rows, lines):
    if cols < MIN_PREVIEW_COLUMNS+2 or rows < MIN_PREVIEW_ROWS+2:
        return None
    x,y,w,h = area
    width = min(cols-2, max(MIN_PREVIEW_COLUMNS, cols//3))
    fw = w*width/cols
    # Older top-level checklists start folded; archived tasks should not force a split.
    roots = [i for i, line in enumerate(lines) if line.startswith('# ')]
    if len(roots)>1:
        lines = lines[:roots[0]] + [lines[i] for i in roots[:-1]] + lines[roots[-1]:]
    visual = sum(max(1, math.ceil(len(line.expandtabs()) / max(1, width-10))) for line in lines)
    # Long checklists scroll inside the preview instead of forcing a split.
    height = min(max(MIN_PREVIEW_ROWS, rows//2), max(MIN_PREVIEW_ROWS, visual+8))
    fh = h*height/rows
    return [x+w-fw-w/cols, y+h/rows, fw, fh]


def split_direction(cols, rows):
    width = cols/MIN_PREVIEW_COLUMNS
    height = rows/MIN_PREVIEW_ROWS
    share = 1-SPLIT_RATIO
    return 'horizontal' if min(width*share, height) > min(width, height*share) else 'vertical'


def preview_state(caller):
    if not re.fullmatch(r'block:[a-z0-9-]+', caller):
        raise ValueError('Invalid Rex pane ID')
    base = os.environ.get('XDG_RUNTIME_DIR') or os.environ.get('XDG_CACHE_HOME') or Path.home()/'.cache'
    directory = Path(base)/'pi-checklist-previews'/caller
    owner = os.environ.get('PI_CHECKLIST_SESSION')
    if owner:
        directory /= hashlib.sha256(os.fsencode(owner)).hexdigest()
    return directory


def remember_preview(result, file, caller):
    directory = preview_state(caller)
    for preview in result['block_ids']:
        if not re.fullmatch(r'block:[a-z0-9-]+', preview):
            continue
        directory.mkdir(mode=0o700, parents=True, exist_ok=True)
        # Readers on the Pi side may check while checklist-open is still running.
        with NamedTemporaryFile(mode='w', encoding='utf-8', dir=directory, delete=False) as record:
            record.write(str(file))
        Path(record.name).replace(directory/preview)
    return result


def preview_records():
    caller = os.environ.get('REX_BLOCK')
    records = list(preview_state(caller).glob('block:*')) if caller else []
    if not records:
        return [], set()
    entries = rex('api','call','-s',caller,'session.list_blocks')['blocks'] or []
    # Rex includes detached blocks in this API. A detached viewer is no longer a visible preview.
    live = {entry['block_id'] for entry in entries if entry.get('placement') == 'placed'}
    # Failure to reach Rex or resolve the opener isn't evidence of a closure.
    return (records, live) if caller in live else ([], set())


def active_previews():
    records, live = preview_records()
    active = []
    for record in records:
        if record.name not in live:
            continue
        try:
            active.append((record.stat().st_mtime_ns, record.read_text(encoding='utf-8')))
        except FileNotFoundError:
            continue
    return list(dict.fromkeys(path for _, path in sorted(active, reverse=True)))


def closed_previews():
    records, live = preview_records()
    closed, active = set(), set()
    for record in records:
        try:
            file = record.read_text(encoding='utf-8')
            if record.name in live:
                active.add(file)
            else:
                record.unlink()
                closed.add(file)
        except FileNotFoundError:
            continue
    # An older block may have closed and been reopened before Pi next checked.
    return sorted(closed - active)


def close_owned_previews():
    caller = os.environ.get('REX_BLOCK')
    if not caller or not os.environ.get('PI_CHECKLIST_SESSION'):
        return []
    records, live = preview_records()
    skipped = []
    for record in records:
        try:
            if record.name in live and record.name != caller:
                process = rex('block','call','-s',caller,'-b',record.name,'process')
                foreground = process.get('foreground') or {}
                child = process.get('child') or {}
                # Never force-close a preview while its editor owns the terminal.
                if not foreground.get('pid') or foreground['pid'] != child.get('pid'):
                    skipped.append(record.name)
                    continue
                rex_command('block','close','-s',caller,record.name)
            record.unlink(missing_ok=True)
        except (OSError, ValueError, RuntimeError):
            skipped.append(record.name)
    return skipped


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
    owner = os.environ.get('PI_CHECKLIST_SESSION')
    identity = os.fsencode(file)
    if owner:
        # A nearby Pi session may be previewing the same file independently.
        identity += os.fsencode(f'\0{block}\0{owner}')
    label = 'Checklist · '+file.parent.name+' · '+hashlib.sha256(identity).hexdigest()[:8]
    for layer in layers:
        for b in layer['blocks']:
            # The Rex terminal may report /usr/bin/login even for a direct command.
            if b.get('flavor') != 'com.superlogical.terminal.shell' or not re.fullmatch(r'Checklist · .+ · [0-9a-f]{8}', b.get('label','')): continue
            if b['label']==label and (not owner or (preview_state(block)/b['block_id']).is_file()):
                if layer['kind']=='floating':
                    rex('api','call','-s',session,'session.set_layer_state',json.dumps({'layer_id':layer['layer_id'],'state':'normal','focus':False}))
                    rex('api','call','-s',session,'session.raise_layer',json.dumps({'layer_id':layer['layer_id']}))
                return remember_preview({'block_ids':[b['block_id']],'reused':True}, file, block)
    bounds=float_bounds(area,size['columns'],size['rows'],file.read_text().splitlines())
    layout={'block':{'flavor':'com.superlogical.terminal.shell','label':label,'options':{'command':[viewer,str(file)],'shell':'none','login':False,'cwd':os.getcwd()}}}
    if bounds:
        opened = rex('api','call','-s',session,'session.new_layer',json.dumps({'window_id':window,'layout':layout,'bounds':bounds,'focus':False}))
    else:
        direction=split_direction(size['columns'],size['rows'])
        opened=rex('api','call','-s',session,'session.new_split',json.dumps({'anchor_id':block,'layout':layout,'direction':direction,'side':'after','ratio':SPLIT_RATIO,'focus':False}))
    return remember_preview(opened, file, block)

if __name__=='__main__':
    try:
        if len(sys.argv)!=2: raise ValueError('Usage: checklist-open FILE.md | --active | --closed | --close-owned')
        actions = {'--active': active_previews, '--closed': closed_previews, '--close-owned': close_owned_previews}
        action = sys.argv[1]
        result = actions[action]() if action in actions else main(action)
        print(json.dumps(result))
    except (OSError, ValueError, KeyError, RuntimeError) as error:
        sys.exit(str(error))
