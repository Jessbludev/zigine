#!/usr/bin/env node
// bigo-scan.mjs — barrido determinista de complejidad en un árbol de código.
// Node.js + fs/path builtins. Sin dependencias. Misma entrada → misma salida.
//
//   node bigo-scan.mjs --root . --mode all
//   node bigo-scan.mjs --root . --mode missing --min-lines 4
//   node bigo-scan.mjs --root . --mode patterns
//   node bigo-scan.mjs --root . --mode check --bigo docs/BIGO.md
//
// Salida: una línea por hallazgo, greppable, con prefijo BIGO-*.

import fs from 'node:fs';
import path from 'node:path';

const argv = process.argv.slice(2);
const opt = (name, def) => {
  const i = argv.indexOf(name);
  return i >= 0 && argv[i + 1] !== undefined ? argv[i + 1] : def;
};
const has = (name) => argv.includes(name);

const ROOT = path.resolve(opt('--root', '.'));
const MODE = opt('--mode', 'all');
const MIN_LINES = Number(opt('--min-lines', '4'));
const EXTS = opt('--ext', 'zig,rs,cpp,cc,h,hpp')
  .split(',').map((e) => '.' + e.replace(/^\.//, '').trim()).filter(Boolean);
const BIGO_DOC = opt('--bigo', 'docs/BIGO.md');
const JSON_OUT = has('--json');

const SKIP_DIRS = new Set([
  '.git', 'target', 'zig-out', '.zig-cache', 'zig-cache', 'node_modules',
  'build', 'dist', 'vendor', 'third_party', '.cache', '.venv', '__pycache__',
]);

const CPP_KEYWORDS = new Set([
  'if', 'for', 'while', 'switch', 'catch', 'return', 'else', 'do', 'sizeof',
  'decltype', 'static_assert', 'lock', 'using', 'new', 'delete', 'throw',
  'case', 'defined', 'and', 'or', 'not', 'assert', 'foreach', 'alignas',
  'alignof', 'constexpr', 'noexcept', 'operator', 'template', 'typename',
  'requires', 'concept', 'co_await', 'co_return', '_Generic',
]);

const CONTROL_PREFIX = /^(return|if|while|for|switch|case|else|do|throw|co_return|assert|emit)\b/;

// ── recorrido ────────────────────────────────────────────────────────────────
function* walk(dir) {
  let entries;
  try { entries = fs.readdirSync(dir, { withFileTypes: true }); } catch { return; }
  for (const e of entries) {
    if (e.name.startsWith('.') && e.name !== '.') continue;
    const full = path.join(dir, e.name);
    if (e.isDirectory()) {
      if (SKIP_DIRS.has(e.name)) continue;
      yield* walk(full);
    } else if (e.isFile() && EXTS.includes(path.extname(e.name))) {
      yield full;
    }
  }
}

// ── detección de funciones ───────────────────────────────────────────────────
function matchFn(line, lang) {
  if (lang === 'zig') {
    const m = line.match(/^\s*(?:pub\s+)?(?:export\s+)?(?:inline\s+)?(?:extern\s+"?[\w-]+"?\s+)?fn\s+([A-Za-z_]\w*)\s*[(<]/);
    return m ? m[1] : null;
  }
  if (lang === 'rs') {
    const m = line.match(/^\s*(?:pub(?:\([^)]*\))?\s+)?(?:default\s+)?(?:const\s+)?(?:async\s+)?(?:unsafe\s+)?(?:extern\s+"[^"]+"\s+)?fn\s+([A-Za-z_]\w*)\s*[(<]/);
    return m ? m[1] : null;
  }
  // C / C++ — solo definiciones (la línea termina en "{"), nunca llamadas
  const code = line.replace(/\/\/.*$/, '').replace(/\/\*.*?\*\//g, '');
  if (!/\{\s*$/.test(code)) return null;
  const m = code.match(/([A-Za-z_]\w*)\s*\(/);
  if (!m) return null;
  const name = m[1];
  if (CPP_KEYWORDS.has(name)) return null;
  if (name.startsWith('_')) return null;               // intrínseco (SIMD) o reservado
  const before = code.slice(0, m.index).trim();
  if (!before) return null;
  if (CONTROL_PREFIX.test(before)) return null;         // "return f(...)" es una llamada
  if (/[=+\-*/(<!&|,.:]$/.test(before)) return null;
  return name;
}

function langOf(file) {
  const e = path.extname(file);
  if (e === '.zig') return 'zig';
  if (e === '.rs') return 'rs';
  return 'cpp';
}

// ── cuerpo de la función ─────────────────────────────────────────────────────
function matchBrace(text, openIdx) {
  let d = 0;
  for (let i = openIdx; i < text.length; i++) {
    if (text[i] === '{') d++;
    else if (text[i] === '}') { d--; if (d === 0) return i; }
  }
  return -1;
}

function bodySpan(lines, start) {
  const text = lines.slice(start).join('\n');
  const openIdx = text.indexOf('{');
  if (openIdx < 0) return { text: '', endLine: start, lines: 0 };
  const closeIdx = matchBrace(text, openIdx);
  if (closeIdx < 0) return { text: text.slice(openIdx), endLine: lines.length - 1, lines: lines.length - start };
  const body = text.slice(openIdx + 1, closeIdx);
  const endLine = start + body.split('\n').length;
  return { text: body, endLine, lines: endLine - start };
}

// ── reglas de patrón ─────────────────────────────────────────────────────────
// Cada regla es un CANDIDATO, no un veredicto: el hint dice qué comprobar.
const RULES = [
  { id: 'sort_in_loop', re: /\b(sort_by|sort_unstable|sort_by_key|\.sort\(|std::sort|qsort)/,
    hint: 'O(n log n) por iteracion: ordena una vez y agrupa' },
  { id: 'search_in_loop', re: /\b(contains|find|position|index_of|binary_search|find_map)\s*\(/,
    hint: 'O(n) por iteracion si el contenedor es Vec/slice (O(1) si es HashSet/HashMap): indexa si es Vec' },
  { id: 'erase_in_loop', re: /\b(erase|insert|remove|retain|shift_remove)\s*\(/,
    hint: 'O(n) de desplazamiento por iteracion en Vec: swap-remove + indice' },
  { id: 'drain_in_loop', re: /\bdrain\s*\(\s*\.\./,
    hint: 'extraer del principio desplaza O(n): usa swap-remove con indice' },
  { id: 'clone_in_loop', re: /(\.clone\(\)|\.to_owned\(\)|\.to_vec\(\)|memcpy|std::copy)/,
    hint: 'copia O(n) por iteracion: prestamo, Rc/Arc o mover' },
  { id: 'string_build_in_loop', re: /(push_str|\.append\(|concat\(|write!\()/,
    hint: 'O(n^2) en ropes: builder o lista de trozos' },
  { id: 'str_plus_equals', re: /^\s*[A-Za-z_]\w*(str|name|text|msg|buf|path|key|out)\w*\s*\+=/i,
    hint: 'concatenacion en bucle: O(n^2) en ropes, usa builder' },
  { id: 'alloc_in_loop', re: /(Vec::new\(\)|vec!\[|to_vec\(\)|collect::<|String::new\(\)|format!)/,
    hint: 'asignacion por iteracion: preasigna capacidad, arena o pool' },
];

function loopRegions(text) {
  const regions = [];
  // el bucle debe empezar en posicion de sentencia: inicio de linea o tras ; { }
  // (asi "for each" dentro de un comentario no abre una region)
  const re = /(?:^|[;{}])\s*(for|while|loop)\b[^{;]*\{/gm;
  let m;
  while ((m = re.exec(text)) !== null) {
    const openIdx = text.indexOf('{', m.index);
    if (openIdx < 0) break;
    const closeIdx = matchBrace(text, openIdx);
    if (closeIdx < 0) break;
    regions.push({
      start: openIdx,
      end: closeIdx,
      header: text.slice(m.index, openIdx).replace(/\s+/g, ' ').trim(),
    });
    re.lastIndex = closeIdx;
  }
  return regions;
}

function tokensOf(header) {
  return new Set((header.match(/[A-Za-z_]\w*/g) || []).filter((t) => t.length > 1));
}

function analyzeLoops(body, baseLine) {
  const out = [];
  const regions = loopRegions(body);
  for (const region of regions) {
    const inner = body.slice(region.start, region.end);
    const innerLines = inner.split('\n');
    innerLines.forEach((line, i) => {
      const lineNo = baseLine + body.slice(0, region.start).split('\n').length + i;
      for (const rule of RULES) {
        if (rule.re.test(line)) {
          out.push({ rule: rule.id, hint: rule.hint, line: lineNo, code: line.trim().slice(0, 110) });
        }
      }
    });
    // dos bucles anidados que recorren la misma coleccion -> O(n^2) explicito
    for (const other of regions) {
      if (other === region) continue;
      if (other.start > region.start && other.end < region.end) {
        const a = tokensOf(region.header);
        const b = tokensOf(other.header);
        const shared = [...a].filter((t) => b.has(t));
        if (shared.length) {
          const lineNo = baseLine + body.slice(0, other.start).split('\n').length;
          out.push({
            rule: 'nested_same_collection',
            hint: 'O(n^2) explicito: indexa por clave o precalcula',
            line: lineNo,
            code: `anidado sobre ${shared[0]}: ${other.header.slice(0, 90)}`,
          });
        }
      }
    }
  }
  return out;
}

// ── barrido ──────────────────────────────────────────────────────────────────
const missing = [];
const patterns = [];
const modules = [];

for (const file of walk(ROOT)) {
  const raw = fs.readFileSync(file, 'utf8');
  if (raw.length > 2_000_000) continue;
  const lines = raw.split('\n');
  const lang = langOf(file);
  const rel = path.relative(ROOT, file);
  const hasHeader = /BIG\s*O/i.test(raw.slice(0, 4000));
  let fnCount = 0;

  for (let i = 0; i < lines.length; i++) {
    const name = matchFn(lines[i], lang);
    if (!name) continue;
    // los tests no son hot path: no exigen anotación de complejidad
    const attrs = lines.slice(Math.max(0, i - 3), i).join('\n');
    if (/#\[(test|bench|ignore|tokio::test)\b/.test(attrs)) continue;
    fnCount++;
    const span = bodySpan(lines, i);
    const window = lines.slice(Math.max(0, i - 5), i + 1).join('\n');
    const annotated = /\bO\s*\(/.test(window);
    if (!annotated && span.lines >= MIN_LINES) {
      missing.push({ file: rel, line: i + 1, fn: name, bodyLines: span.lines, moduleHeader: hasHeader });
    }
    for (const f of analyzeLoops(span.text, i)) {
      patterns.push({ file: rel, line: f.line + 1, fn: name, rule: f.rule, hint: f.hint, code: f.code });
    }
  }
  if (!hasHeader && fnCount >= 3) {
    modules.push({ file: rel, functions: fnCount });
  }
}

// ── validación de docs/BIGO.md y del log ────────────────────────────────────
const docIssues = [];
const bigoPath = path.resolve(ROOT, BIGO_DOC);
if (fs.existsSync(bigoPath)) {
  const docLines = fs.readFileSync(bigoPath, 'utf8').split('\n');
  docLines.forEach((line, i) => {
    const t = line.trim();
    if (!t.startsWith('|')) return;
    const cells = t.split('|').slice(1, -1).map((c) => c.trim());
    if (cells.length && /^-{2,}$/.test(cells[0])) return;                 // separador
    if (cells.length >= 2 && /antes/i.test(cells[1]) && /ahora/i.test(cells[2])) return; // cabecera
    if (cells.length < 3) {
      docIssues.push({ file: BIGO_DOC, line: i + 1, issue: 'fila con menos de 3 columnas', text: t.slice(0, 100) });
      return;
    }
    const dash = (c) => /^[—–-]|n\/a|sin cambios/i.test(c.trim());
    if (!/O\s*\(/.test(cells[1]) && !/O\s*\(/.test(cells[2]) && !dash(cells[1]) && !dash(cells[2])) {
      docIssues.push({ file: BIGO_DOC, line: i + 1, issue: 'ni Antes ni Ahora declara O(...)', text: t.slice(0, 100) });
    }
  });
} else if (MODE === 'check') {
  docIssues.push({ file: BIGO_DOC, line: 0, issue: 'no existe', text: BIGO_DOC });
}

// ── salida ───────────────────────────────────────────────────────────────────
const findings = [];
if (MODE === 'missing' || MODE === 'all') {
  for (const m of missing) {
    findings.push({ kind: 'missing', file: m.file, line: m.line, fn: m.fn, detail: `${m.bodyLines} lineas de cuerpo${m.moduleHeader ? ', el modulo ya tiene cabecera BIG O' : ', el modulo no tiene cabecera BIG O'}` });
  }
}
if (MODE === 'patterns' || MODE === 'all') {
  for (const p of patterns) {
    findings.push({ kind: 'pattern', file: p.file, line: p.line, fn: p.fn, detail: `${p.rule}: ${p.hint} :: ${p.code}` });
  }
}
if (MODE === 'modules' || MODE === 'all') {
  for (const m of modules) {
    findings.push({ kind: 'module', file: m.file, line: 0, fn: '', detail: `${m.functions} funciones y ninguna cabecera "BIG O"` });
  }
}
if (MODE === 'check' || MODE === 'all') {
  for (const d of docIssues) {
    findings.push({ kind: 'doc', file: d.file, line: d.line, fn: '', detail: `${d.issue} :: ${d.text}` });
  }
}

const LIMIT = Number(opt('--limit', '200'));
if (JSON_OUT) {
  console.log(JSON.stringify({ root: ROOT, mode: MODE, total: findings.length, findings: findings.slice(0, LIMIT) }, null, 2));
} else {
  const PREFIX = { missing: 'BIGO-MISSING', pattern: 'BIGO-PATTERN', module: 'BIGO-MODULE', doc: 'BIGO-DOC' };
  const shown = findings.slice(0, LIMIT);
  for (const f of shown) {
    const where = f.line ? `${f.file}:${f.line}` : f.file;
    console.log(`${PREFIX[f.kind]} ${where}${f.fn ? ' ' + f.fn : ''} :: ${f.detail}`);
  }
  if (findings.length > shown.length) console.log(`bigo-scan: ... ${findings.length - shown.length} hallazgos mas omitidos por --limit`);
  console.log(`bigo-scan: ${findings.length} hallazgos (missing=${missing.length} patterns=${patterns.length} modules=${modules.length} doc=${docIssues.length}) root=${ROOT}`);
}
