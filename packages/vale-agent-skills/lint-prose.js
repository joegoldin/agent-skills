#!/usr/bin/env node
'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { parseArgs } = require('node:util');
const detector = require('./patterns.js');
const { Parser } = require('./commonmark.js');
const { markdownProse } = require('./markdown-prose.js');
const { check: checkMechanics } = require('./check-style.js');

const modes = ['prose', 'tutorial', 'how-to', 'reference', 'explanation'];
const english = ['off', 'descriptive', 'procedural', 'strict'];
const usage = `lint-prose [options] FILE...     use - for Markdown on stdin
  --mode prose|tutorial|how-to|reference|explanation  (default: prose)
  --english off|descriptive|procedural|strict         (default: match mode)
  --context general|technical|marketing|personal      (default: match mode)
  --style CONFIG.json       also check the supplied house mechanics
  --json                    return one structured report per file
  --check                   exit 1 for error-level findings; usage/tool errors exit 2
  --portable                detector and house mechanics only (web bundle)`;

// A document-level observation has no span. Prefer a local rule that actually
// fired for that phenomenon; keep the detector when the local fixture misses it.
const documentRules = {
  'cross-para-burstiness': ['CrossParagraphRhythm'],
  'fnword-trigram-entropy': ['GrammarRepetition'], 'low-ttr': ['VocabularyDiversity'],
  'punct-distribution': ['PunctuationDistribution'], 'smart-punct-signature': ['SmartPunctSignature'],
  'em-dash': ['EmDashBudget'], 'bullet-np-list': ['BulletNounPhrases'],
  'tier3-phrase-cluster': ['BoilerplateCluster'], 'hashtag-stuff': ['Hashtags'],
  'normalization-flag': ['Homoglyphs'],
};
const houseOwners = {
  'SimpleEnglish.Semicolons': ['semicolon-not-allowed'],
  'SimpleEnglish.LatinAbbrev': ['latin-abbrev-not-allowed', 'latin-abbrev-outside-parens'],
  'AvoidAI.EmDash': ['em-dash-not-allowed'], 'AvoidAI.CurlyQuotes': ['quotes-should-be-straight'],
  'AvoidAI.HeadingCase': ['heading-may-need-sentence-case'],
};
const phraseRules = /^(AvoidAIWriting\.|AvoidAI\.(Tier[123]|TechnicalExceptions|Filler|HedgeStack|Transitions|Boilerplate|Templates|Calibration|Promotional)$|SimpleEnglish\.(Slop|Modals|PhrasalVerbs)$)/;
const norm = s => s.trim().toLowerCase().replace(/[’‘]/g, "'").replace(/\s+/g, ' ');

function maskExamples(text) {
  // Raw Vale rules see source markup. Hide example blocks, but keep real URLs.
  const body = text.replace(/^---\n[\s\S]*?\n---(?=\n|$)/, yaml => yaml.replace(/[^\n]/g, ' '));
  const lines = body.split('\n');
  const walker = new Parser().parse(body).walker();
  for (let event; (event = walker.next());) {
    const { node, entering } = event;
    if (!entering || !['block_quote','code_block'].includes(node.type)) continue;
    // CommonMark resolves lazy quote continuations and indentation inside lists.
    // Blank whole lines rather than shifting findings that follow the example.
    const [[first], [last]] = node.sourcepos;
    lines.fill('', first - 1, last);
    if (node.type === 'block_quote') walker.resumeAt(node, false);
  }
  const blocks = lines.join('\n');
  if (!blocks.includes('`')) return blocks;
  // Blanking inline code at a line's start makes the following prose indented
  // code in Vale. Keep delimiters and column widths, not the example's words.
  const parts = [];
  let last = 0;
  markdownProse(blocks, { onCodeSpan(start, end) {
    parts.push(blocks.slice(last, start), blocks.slice(start, end).replace(/[^\n]/gu, 'x'));
    last = end;
  } });
  return parts.join('') + blocks.slice(last);
}

function review(file, label, text, options, mechanics) {
  const { mode, context, portable } = options;
  const findings = [];
  const checks = [];
  const skipped = [];
  if (mechanics) {
    checks.push('house');
    const { hard, advisory, warnings } = checkMechanics(text, mechanics);
    if (warnings.length) throw Error(`invalid house mechanics: ${warnings.map(w => w.detail).join(', ')}`);
    for (const [level, items] of [['error', hard], ['suggestion', advisory]]) {
      for (const { rule, line, column, detail } of items) findings.push({ rule: `House.${rule}`, level, line, column, message: [rule.replaceAll('-', ' '), detail].filter(Boolean).join(': ') });
    }
  }
  const matches = new Set();
  const located = new Set();
  const phrasesByLine = new Map();
  const alerts = [];
  if (!portable) {
    const profiles = ['avoid-ai'];
    if (mode !== 'prose') profiles.push(`diataxis-${mode}`);
    if (options.english !== 'off') profiles.push(options.english === 'descriptive' ? 'simple-english' : `simple-english-${options.english}`);
    for (const profile of profiles) {
      checks.push(profile);
      const args = [`--config=${path.join(__dirname, 'configs', profile + '.ini')}`, '--no-exit', '--output=JSON'];
      if (context === 'technical' && profile === 'avoid-ai') args.push('--filter=.Name != "AvoidAI.HeadingCase" && .Name != "AvoidAI.TechnicalExceptions" && .Name != "AvoidAI.MissingFirstPerson"');
      const results = JSON.parse(execFileSync('vale', [...args, file], { encoding: 'utf8', maxBuffer: 32 * 1024 * 1024 }));
      for (const group of Object.values(results)) alerts.push(...group);
    }
    // A warning for “nestled in” must not hide the error for “nestled”.
    // Prefer severity, then the more specific phrase when severity ties.
    const rank = { error: 2, warning: 1, suggestion: 0 };
    alerts.sort((a, b) => rank[b.Severity] - rank[a.Severity] || b.Match.length - a.Match.length);
    for (const a of alerts) {
      const match = norm(a.Match);
      if (a.Check.startsWith('AvoidAI')) matches.add(match);
      const phrase = phraseRules.test(a.Check);
      const [start, end] = a.Span;
      const key = [phrase ? 'phrase' : a.Check, a.Line, start, match].join(':');
      if (located.has(key)) continue;
      located.add(key);
      // The upstream structural rules can span unrelated word-choice edits.
      if (phrase && !a.Check.startsWith('AvoidAIWriting.')) {
        const spans = phrasesByLine.get(a.Line) || [];
        if (spans.some(([s, e]) => (s <= start && end <= e) || (start <= s && e <= end))) continue;
        spans.push(a.Span);
        phrasesByLine.set(a.Line, spans);
      }
      if (findings.some(f => f.line === a.Line && (f.column === undefined || f.column === start)
          && (a.Check !== 'AvoidAI.EmDash' || match === '—')
          && (houseOwners[a.Check] || []).some(h => f.rule === `House.${h}`))) continue;
      findings.push({ rule: a.Check, level: a.Severity, line: a.Line, column: start, message: a.Message });
    }
  }
  const result = detector.analyzeText(text, { contextMode: context, sourceMode: /\.txt$/i.test(file) ? 'plain' : 'rendered-markdown' });
  if (result.tooShort || result.tooLong || result.unsupportedScript) {
    skipped.push({ check: 'detector', reason: result.label });
  } else {
    checks.unshift('detector');
  }
  const seen = new Set();
  for (const i of result.issues) {
    const sample = norm(i.text);
    // Vale locates the parameter; the detector sample also includes '?' or '&'.
    if (i.type === 'ai-utm-source' && matches.has(sample.slice(1))) continue;
    const key = `${i.type}:${sample}`;
    const owners = i.type === 'uniformity' ? [/paragraph/i.test(i.text) ? 'ParagraphUniformity' : 'SentenceUniformity'] : documentRules[i.type] || [];
    if (seen.has(key) || matches.has(sample) || owners.some(name => findings.some(f => f.rule === `AvoidAI.${name}`))) continue;
    seen.add(key);
    findings.push({ rule: `Detector.${i.type}`, level: 'suggestion', message: `${i.text}: ${i.suggestion || detector.TYPE_LABELS[i.type]}` });
  }
  return { file: label, checks, skipped, findings };
}

function main() {
  const { values, positionals } = parseArgs({ allowPositionals: true, options: {
    mode: { type: 'string', default: 'prose' }, english: { type: 'string' }, context: { type: 'string' },
    style: { type: 'string' }, json: { type: 'boolean' }, check: { type: 'boolean' }, portable: { type: 'boolean' }, help: { type: 'boolean', short: 'h' },
  } });
  if (values.help) { console.log(usage); return; }
  if (!positionals.length) throw Error(usage);
  values.english ??= ['how-to', 'tutorial'].includes(values.mode) ? 'procedural' : values.mode === 'reference' ? 'descriptive' : 'off';
  values.context ??= values.mode === 'prose' && values.english === 'off' ? 'general' : 'technical';
  if (!modes.includes(values.mode) || !english.includes(values.english) || !['general','technical','marketing','personal'].includes(values.context)) throw Error(usage);
  if (values.portable && (values.mode !== 'prose' || values.english !== 'off')) throw Error('Diátaxis and Simple English require the full Vale package');
  let mechanics;
  if (values.style !== undefined) {
    mechanics = JSON.parse(fs.readFileSync(values.style, 'utf8')).mechanics;
    if (!mechanics || typeof mechanics !== 'object' || Array.isArray(mechanics)) throw Error('--style expects JSON with a mechanics object');
  }
  let temp;
  let readStdin = false;
  try {
    const reports = positionals.map(label => {
      let file = path.resolve(label);
      if (label === '-') {
        if (readStdin) throw Error('stdin may only be used once');
        readStdin = true;
        temp ??= fs.mkdtempSync(path.join(os.tmpdir(), 'lint-prose-'));
        file = path.join(temp, 'stdin.md');
        fs.writeFileSync(file, fs.readFileSync(0));
      }
      if (!/\.(md|markdown|txt)$/i.test(file)) throw Error(`expected a Markdown or text file: ${label}`);
      let text = fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, '').replace(/\r\n/g, '\n');
      if (!/\.txt$/i.test(file)) {
        const masked = maskExamples(text);
        if (masked !== text) {
          temp ??= fs.mkdtempSync(path.join(os.tmpdir(), 'lint-prose-'));
          file = path.join(temp, 'protected.md');
          fs.writeFileSync(file, masked);
          text = masked;
        }
      }
      return review(file, label, text, values, mechanics);
    });
    if (values.json) console.log(JSON.stringify(reports, null, 2));
    else for (const { file, checks, skipped, findings } of reports) {
      console.log(`${file}: ${findings.length} findings (${checks.join(', ') || 'no checks ran'})`);
      for (const { check, reason } of skipped) console.log(`  skipped ${check}: ${reason}`);
      for (const f of findings) console.log(`  ${f.line || 'document'} ${f.level} ${f.rule}: ${f.message}`);
    }
    if (values.check && reports.some(r => r.findings.some(f => f.level === 'error'))) process.exitCode = 1;
  } finally {
    if (temp) fs.rmSync(temp, { recursive: true, force: true });
  }
}
try { main(); } catch (e) { console.error(`lint-prose: ${e.message}`); process.exitCode = 2; }
