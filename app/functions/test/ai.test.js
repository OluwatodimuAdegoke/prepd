import assert from 'node:assert/strict';
import { test } from 'node:test';

import { AiBusyError, askForJson } from '../lib/gemini.js';
import { buildNote, hasNestedList } from '../lib/note.js';
import { batches, geminiEngine, toBlock } from '../lib/slides_gemini.js';
import { cleanSyllabus, syllabusPrompt } from '../lib/syllabus.js';

const img = (n) => ({ data: Buffer.alloc(n), mimeType: 'image/jpeg' });

test('askForJson sends files inline with the schema and parses the reply', async () => {
  let sent;
  const out = await askForJson({
    apiKey: 'k', model: 'm', system: 'sys', prompt: 'go', schema: { type: 'object' },
    files: [{ data: Buffer.from('pdf'), mimeType: 'application/pdf' }],
    generate: async (req) => { sent = req; return { text: '{"ok":true}' }; },
  });
  assert.deepEqual(out, { ok: true });
  assert.equal(sent.model, 'm');
  assert.equal(sent.contents[0].parts[0].inlineData.mimeType, 'application/pdf');
  assert.equal(sent.contents[0].parts[0].inlineData.data, Buffer.from('pdf').toString('base64'));
  assert.equal(sent.contents[0].parts.at(-1).text, 'go');
  assert.equal(sent.config.responseMimeType, 'application/json');
  assert.deepEqual(sent.config.responseJsonSchema, { type: 'object' });
});

test('askForJson turns quota errors into AiBusyError', async () => {
  const fail = async () => { const e = new Error('RESOURCE_EXHAUSTED'); e.status = 429; throw e; };
  await assert.rejects(
    askForJson({ apiKey: 'k', model: 'm', system: '', prompt: '', schema: {}, files: [], generate: fail }),
    AiBusyError,
  );
});

test('askForJson refuses unreadable replies', async () => {
  await assert.rejects(
    askForJson({ apiKey: 'k', model: 'm', system: '', prompt: '', schema: {}, files: [], generate: async () => ({ text: 'nope' }) }),
    /unreadable/,
  );
});

test('cleanSyllabus keeps good values and drops bad ones', () => {
  const out = cleanSyllabus({
    code: ' PHY 201 ',
    name: 'Electricity and Magnetism',
    meetings: [
      { weekday: 1, start: '11:00', end: '11:50', room: 'PHYS 140' },
      { weekday: 9, start: '11:00', end: '11:50' }, // no such day
      { weekday: 3, start: '12:00', end: '11:00' }, // ends before it starts
    ],
    weights: [{ label: 'Final', percent: 30 }, { label: 'Bonus', percent: 0 }, { label: '', percent: 10 }],
    items: [
      { type: 'exam', title: 'Midterm 1', date: '2026-10-14', time: '19:00', endTime: '21:00', weight: 15, page: 2 },
      { type: 'homework', title: 'HW 1', date: '2026-02-30' }, // bad type, impossible date
      { type: 'quiz', title: '', date: '2026-10-01' }, // no title
    ],
  });
  assert.equal(out.code, 'PHY 201');
  assert.deepEqual(out.meetings, [{ weekday: 1, start: 660, end: 710, room: 'PHYS 140' }]);
  assert.deepEqual(out.weights, [{ label: 'Final', percent: 30 }]);
  assert.equal(out.items.length, 2);
  assert.deepEqual(out.items[0], {
    type: 'exam', title: 'Midterm 1', date: '2026-10-14', time: 1140, endTime: 1260,
    room: '', weight: 15, page: 2, unsure: false,
  });
  assert.equal(out.items[1].type, 'task');
  assert.equal(out.items[1].date, '');
  assert.equal(out.items[1].unsure, true, 'no date means check it');
});

test('cleanSyllabus survives garbage', () => {
  const out = cleanSyllabus(null);
  assert.deepEqual(out.items, []);
  assert.deepEqual(cleanSyllabus({ items: 'x', meetings: [null] }).meetings, []);
});

test('syllabusPrompt gives the term so weeks can be dated', () => {
  const p = syllabusPrompt({ termName: 'Fall 2026', termStart: '2026-08-24', termEnd: '2026-12-11', today: '2026-11-19', isPdf: true });
  assert.match(p, /PDF/);
  assert.match(p, /Week 1 starts 2026-08-24/);
});

test('toBlock maps model blocks to app blocks', () => {
  assert.deepEqual(toBlock({ type: 'paragraph', text: 'Hi', slides: [1] }), {
    type: 'paragraph', text: 'Hi', slides: [1], confidence: undefined,
  });
  assert.equal(toBlock({ type: 'paragraph', text: '' }), null);
  assert.equal(toBlock({ type: 'chart' }), null);
  const d = toBlock({
    type: 'diagram', preset: 'weird', slides: [2],
    nodes: [{ id: 'a', label: 'A' }, { id: 'b', label: 'B' }],
    edges: [{ from: 'a', to: 'b' }, { from: 'a', to: 'zzz' }],
  });
  assert.equal(d.preset, 'flow');
  assert.deepEqual(d.edges, [{ from: 'a', to: 'b' }]);
  assert.equal(toBlock({ type: 'callout', kind: 'odd', lines: ['x'] }).kind, 'keyPoints');
});

test('batches keeps order and splits only when too big', () => {
  const one = batches([img(10), img(10), img(10)], 100);
  assert.equal(one.length, 1);
  assert.deepEqual(one[0].map((x) => x.number), [1, 2, 3]);
  const two = batches([img(60), img(60), img(30)], 100);
  assert.deepEqual(two.map((g) => g.map((x) => x.number)), [[1], [2, 3]]);
});

test('gemini engine writes a note the app can store, in one request', async () => {
  let calls = 0;
  const engine = geminiEngine({
    apiKey: 'k', model: 'm',
    generate: async () => {
      calls++;
      return {
        text: JSON.stringify({
          title: 'CPU scheduling',
          keyPoints: ['Round robin uses a quantum'],
          tags: ['os'],
          sections: [{
            title: 'Algorithms',
            blocks: [
              { type: 'table', slides: [2], header: ['Algo', 'Wait'], rows: [['FCFS', '17'], ['RR', '11']] },
              { type: 'math', slides: [3], latex: 'T = \\sum t_i' },
              { type: 'chart', slides: [4] },
            ],
          }],
          cards: [{ question: 'Shortest wait?', answer: 'SJF', slide: 2 }],
        }),
      };
    },
  });
  assert.equal(engine.readsWholeDeck, true);
  const written = await engine.writeNoteFromImages({ topic: { code: 'CSC 414' }, images: [img(5), img(5), img(5), img(5)] });
  assert.equal(calls, 1);
  const note = buildNote({ topicId: 't1', slideCount: 4, written, now: new Date(0) });
  assert.equal(note.title, 'CPU scheduling');
  assert.equal(note.sections[0].blocks.length, 2, 'chart dropped');
  assert.deepEqual(note.sections[0].blocks[0].rows[0], { cells: ['FCFS', '17'] });
  assert.deepEqual(note.sections[0].blocks[0].sources, [{ slide: 2 }]);
  assert.equal(hasNestedList(note), false);
});

test('pickModel chooses the newest stable Flash-Lite', async () => {
  const { pickModel } = await import('../lib/gemini.js');
  const m = (name, actions = ['generateContent']) => ({ name: `models/${name}`, supportedActions: actions });
  assert.equal(
    pickModel([
      m('gemini-2.5-flash-lite'), m('gemini-3.5-flash-lite'), m('gemini-3.6-flash-lite-preview'),
      m('gemini-3.5-flash'), m('gemini-3.5-pro'), m('text-embedding-004', ['embedContent']),
    ]),
    'gemini-3.5-flash-lite',
  );
  assert.equal(pickModel([m('gemini-3.5-flash'), m('gemini-3.5-flash-tts')]), 'gemini-3.5-flash');
  assert.equal(pickModel([m('gemini-3.5-pro')]), null);
});
