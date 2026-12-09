#!/usr/bin/env python3
"""Check placement decisions without changing a user's Rex layout."""
import importlib.util
import json
import os
from pathlib import Path
import sys
import tempfile

spec = importlib.util.spec_from_file_location('opener', sys.argv[1])
opener = importlib.util.module_from_spec(spec)
spec.loader.exec_module(opener)

assert opener.float_bounds([0,.2,.5,.6],70,40,['one'])[0] < .5
assert abs(opener.float_bounds([0,0,1,1],150,45,['short'])[2]-1/3) < 0.001
long_bounds = opener.float_bounds([0,0,1,1],70,40,['long '*400])
assert long_bounds and long_bounds[3] <= .5, 'long checklists scroll in a small float'
assert not opener.float_bounds([0,0,1,1],35,40,['short'])
assert not opener.float_bounds([0,0,1,1],120,13,['short'])
assert opener.split_direction(35,40) == 'vertical'
assert opener.split_direction(120,13) == 'horizontal'

with tempfile.TemporaryDirectory() as tmp:
    os.environ['XDG_RUNTIME_DIR'] = tmp
    left, right = 'block:caller', 'block:other'
    first, second = 'block:first', 'block:second'
    path = Path(tmp,'notes.md')
    path.write_text('- [ ] one\n')
    p2 = Path(tmp,'more.md')
    p2.write_text('second\n')
    size = {'columns': 80, 'rows': 40}
    callers = [{'block_id': name, 'label': 'Pi'} for name in [left, right]]
    layers = [{'kind': 'tiled', 'blocks': callers, 'layout': {'split': {
        'before': {'block_id': left, 'rect': [0,0,.5,1]},
        'after': {'block_id': right, 'rect': [.5,0,.5,1]},
    }}}]
    calls = []
    live = [left, right]
    detached = set()
    created = iter([first, second, 'block:fallback'])

    def rex(*args):
        if args[0] == 'whoami':
            return dict(block_id=os.environ['REX_BLOCK'], session_id='session:test', window_id='window:test')
        if args[0] == 'window':
            return {'layers': layers}
        if args[0] == 'block':
            return size
        if args[-1] == 'session.list_blocks':
            return {'blocks': [{'block_id': bid, 'placement': 'detached' if bid in detached else 'placed'} for bid in live]}
        method, params = args[-2], json.loads(args[-1])
        calls.append((method, params))
        if method in ('session.new_layer', 'session.new_split'):
            return {'block_ids': [next(created)]}
        return {}

    opener.rex = rex
    os.environ['REX_BLOCK'] = left
    assert opener.main(path)['block_ids'] == [first]
    method, params = calls.pop()
    assert method == 'session.new_layer' and not params['focus']
    x, _, w, _ = params['bounds']
    assert 0 < x < x+w < .5
    block = {**params['layout']['block'], 'block_id': first}
    layers.append({'kind': 'floating', 'layer_id': 'layer:test', 'blocks': [block], 'layout': {'block_id': first}})
    assert opener.main(path)['reused']
    calls.clear()

    os.environ['REX_BLOCK'] = right
    assert opener.main(p2)['block_ids'] == [second]
    [(method, params)] = calls
    assert method == 'session.new_layer' and not params['focus']
    x, _, w, _ = params['bounds']
    assert .5 < x < x+w < 1
    calls.clear()

    size['rows'] = 11
    assert opener.main(p2)['block_ids'] == ['block:fallback']
    [(method, params)] = calls
    assert method == 'session.new_split' and params['anchor_id'] == right and not params['focus']
    assert params['direction'] == 'horizontal' and params['ratio'] > .5

    live = []
    assert opener.closed_previews() == [], 'an absent caller is not a successful liveness check'
    live = [left, right, first, second, 'block:fallback']
    assert opener.closed_previews() == []
    assert opener.active_previews() == [str(p2.resolve())], 'live previews are caller-scoped and deduplicated'
    detached.add(first)
    assert opener.closed_previews() == [], 'another opener must not consume the first checklist closure'
    os.environ['REX_BLOCK'] = left
    assert opener.active_previews() == [], 'listing active previews does not consume closure notifications'
    assert opener.closed_previews() == [str(path.resolve())]
    assert opener.closed_previews() == [], 'report a closed pane only once'
    os.environ['REX_BLOCK'] = right
    live.remove(second)
    assert opener.closed_previews() == [], 'a reopened viewer supersedes an older closed block'
    live.remove('block:fallback')
    assert opener.closed_previews() == [str(p2.resolve())]

    os.environ['PI_CHECKLIST_SESSION'] = 'conversation-a'
    opener.remember_preview({'block_ids': ['block:idle', 'block:editing']}, path, right)
    os.environ['PI_CHECKLIST_SESSION'] = 'conversation-b'
    opener.remember_preview({'block_ids': ['block:stranger']}, p2, right)
    os.environ['PI_CHECKLIST_SESSION'] = 'conversation-a'
    live += ['block:idle', 'block:editing', 'block:stranger']
    assert opener.active_previews() == [str(path.resolve())]
    def close_probe(*args):
        if args[-1] == 'process':
            return {'child': {'pid': 123}, 'foreground': {'pid': 123 if args[-2] == 'block:idle' else 456}}
        return rex(*args)
    opener.rex = close_probe
    opener.rex_command = lambda *args: calls.append(args)
    calls.clear()
    assert opener.close_owned_previews() == ['block:editing']
    assert calls == [('block', 'close', '-s', right, 'block:idle')]
    assert opener.active_previews() == [str(path.resolve())], 'a preview under edit remains tracked'
    os.environ['PI_CHECKLIST_SESSION'] = 'conversation-b'
    assert opener.active_previews() == [str(p2.resolve())], 'another conversation keeps its preview'
