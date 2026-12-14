'use strict';
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { mkdtempSync, writeFileSync, rmSync } = require('node:fs');
const { join } = require('node:path');
const { tmpdir } = require('node:os');
const dir = mkdtempSync(join(tmpdir(), 'suite with spaces '));
function run(args, input = '', code = 0) {
  const r = spawnSync('lint-prose', args, { input, encoding: 'utf8' });
  assert.equal(r.status, code, `${r.stderr}\n${r.stdout}`);
  return r.stdout;
}
try {
  const file = join(dir, 'guide draft.md');
  const style = join(dir, 'house.json');
  writeFileSync(style, '{"mechanics":{"semicolons":"never"}}');
  writeFileSync(file, '# How to read a queue\n\nIn this tutorial, you will learn to inspect the queue; keep the old one.\n');
  const [guide] = JSON.parse(run(['--mode','how-to','--json','--style',style,file]));
  assert.deepEqual(guide.checks, ['detector','house','avoid-ai','diataxis-how-to','simple-english-procedural']);
  assert(guide.findings.some(f => f.rule === 'Diataxis.HowToTeaching'));
  assert(guide.findings.some(f => f.rule === 'House.semicolon-not-allowed' && f.line === 3));
  assert(!guide.findings.some(f => f.rule === 'SimpleEnglish.Semicolons'));
  run(['--check','--style',style,file], '', 1);
  const before = 'It is worth noting that we can ship faster without sacrificing quality.\n';
  const [review] = JSON.parse(run(['--json','-'], before));
  assert.deepEqual(review.checks, ['detector','avoid-ai']);
  assert.equal(review.findings.filter(f => /without sacrificing quality/i.test(f.message)).length, 1);
  const clean = 'I’d keep the queues separate. A large import could hold up a small edit. Let’s check the wait times in a week.\n';
  assert.deepEqual(JSON.parse(run(['--json','-'], clean))[0].findings, []);
  const protectedText = '```md\nDelve into the tapestry. https://example.org/?utm_source=chatgpt.com\n```\n\n> Great question!\n';
  assert.deepEqual(JSON.parse(run(['--json','-'], protectedText))[0].findings, []);
  const report = (input, args = [], code = 0) => JSON.parse(run([...args,'--json','-'], input, code))[0];
  const tracked = 'https://example.org/?utm_source=chatgpt.com';
  for (const example of [`    ${tracked}`, `\t${tracked}`, `> This is a quote\nGreat question! ${tracked}`]) {
    assert.deepEqual(report(example, ['--check']).findings, []);
    const findings = report(`${example}\n\nGreat question!`, ['--check'], 1).findings;
    assert.deepEqual(findings.map(f => [f.rule, f.line]), [['AvoidAI.Sycophancy', example.split('\n').length + 2]]);
  }
  // A list continuation is not an indented code example. A heading ends a lazy quote.
  for (const input of [`- A list item\n    ${tracked}`, '> Quote\n# Great question!']) {
    assert(report(input, ['--check'], 1).findings.some(f => f.line === 2 && f.level === 'error'));
  }
  const abbrevStyle = join(dir, 'abbreviations.json');
  for (const [setting, text, col, kept] of [
    ['never', 'Use e.g. a file via the shell.', 5, 17],
    ['parentheses', '🚀 `x` (e.g. this) or e.g. that.', 22, 8],
  ]) {
    writeFileSync(abbrevStyle, JSON.stringify({ mechanics: { latinAbbrev: setting } }));
    const findings = report(text, ['--english','strict','--style',abbrevStyle]).findings;
    assert.deepEqual(findings.filter(f => f.rule.startsWith('House.latin-abbrev')).map(f => f.column), [col]);
    assert.deepEqual(findings.filter(f => f.rule === 'SimpleEnglish.LatinAbbrev').map(f => f.column), [kept]);
  }
  writeFileSync(abbrevStyle, JSON.stringify({ mechanics: { emDash: 'never' } }));
  const dashes = report('A — B -- C.', ['--style',abbrevStyle]).findings;
  assert.deepEqual(dashes.filter(f => f.rule === 'AvoidAI.EmDash').map(f => f.column), [6]);
  assert.equal(dashes.filter(f => f.rule === 'House.em-dash-not-allowed').length, 1);
  const afterCode = report('`Delve` Great question!\n', ['--check'], 1);
  assert.deepEqual(afterCode.findings.map(f => [f.rule, f.column]), [['AvoidAI.Sycophancy', 9]]);
  for (const span of ['`   `', '`✨🪐`', '``x ` Great question! `y``']) {
    const alerts = report(`${span} Great question!\n`, ['--check'], 1).findings;
    assert.deepEqual(alerts.map(f => [f.rule, f.column]), [['AvoidAI.Sycophancy', [...span].length + 2]]);
  }
  assert.deepEqual(report('> `Delve` Great question!\n\n`Great question!`\n').findings, []);

  // Keep the most severe edit, but not at the expense of another occurrence.
  const nested = report('The lodge is nestled in the valley, nestled among the trees near the lake.\n', ['--check'], 1);
  assert.deepEqual(nested.findings.filter(f => /Tier1|Promotional|Detector.tier1/.test(f.rule)).map(f => [f.rule, f.column]),
    [['AvoidAI.Tier1',14], ['AvoidAI.Tier1',37]]);
  const links = 'See [one](https://example.org/?utm_source=chatgpt.com), [two](https://example.org/?utm_source=gemini.google.com), and [three](https://example.org/?utm_source=grok) for more details about the test run.\n';
  const urls = report(links).findings;
  assert.equal(urls.filter(f => f.rule === 'AvoidAI.TrackingParams').length, 2);
  assert.deepEqual(urls.filter(f => f.rule === 'Detector.ai-utm-source').map(f => f.message.split(':')[0]), ['?utm_source=grok']);
  assert.equal(report(links, ['--portable']).findings.filter(f => f.rule === 'Detector.ai-utm-source').length, 3);

  const source = query => `Read the full report on this page for the dataset and its sources: https://example.org/${query}`;
  for (const args of [[], ['--portable']]) {
    const tracking = query => report(source(query), args).findings.filter(f => /TrackingParams|ai-utm-source/.test(f.rule));
    for (const query of ['?utm_source=openaid','?my_utm_source=openai','?utm_source=openai.example','?utm_source=openai%20data']) {
      assert.deepEqual(tracking(query), [], query);
    }
    for (const query of ['?utm_source=openai&lang=en','?lang=en&utm_source=chatgpt.com#notes']) {
      assert.equal(tracking(query).length, 1, query);
    }
  }

  const words = 'The server stores a local copy of the configuration file so the next process can read it before it opens the database on the new host'.split(' ');
  for (const [args, limit, rule] of [
    [['--mode','reference'], 25, 'SentenceLength'],
    [['--english','procedural'], 20, 'ProceduralLength'],
    [['--english','strict'], 20, 'ProceduralLength'],
  ]) {
    for (const length of [20,21,25,26]) {
      const sentence = words.slice(0,length).join(' ') + '.';
      assert.deepEqual(report(sentence, args).findings.filter(f => /SimpleEnglish\.(Sentence|Procedural)Length/.test(f.rule)).map(f => f.rule),
        length > limit ? [`SimpleEnglish.${rule}`] : [], `${args} on ${length} words`);
    }
  }
  for (const [input, reason] of [['', 'Empty'], ['[link](https://example.org/?utm_source=chatgpt.com)', 'Too short'],
    ['word '.repeat(10001), 'Text too long'], ['これは日本語の文章です。', 'Unsupported script']]) {
    const result = report(input, ['--portable']);
    assert.deepEqual(result.checks, []);
    assert.deepEqual(result.skipped, [{ check: 'detector', reason }]);
  }
  assert.deepEqual(afterCode.checks, ['avoid-ai']);
  assert.match(run(['--portable','-'], 'Short.'), /skipped detector: Too short/);
  assert.deepEqual(review.skipped, []);
  const [web] = JSON.parse(run(['--portable','--style',style,'--json',file]));
  assert.deepEqual(web.checks, ['detector','house']);
  run(['--portable','--mode','reference',file], '', 2);
  run(['--mode','typo',file], '', 2);
  run(['--style',file,file], '', 2);
  run([join(dir, 'missing.md')], '', 2);
  const [a,b] = JSON.parse(run(['--json',file,'-'], clean));
  assert.deepEqual([a.file,b.file], [file,'-']);
  console.log('Combined reports, rule ownership, portable fallback, stdin and exit codes passed.');
} finally { rmSync(dir, {recursive:true,force:true}); }
