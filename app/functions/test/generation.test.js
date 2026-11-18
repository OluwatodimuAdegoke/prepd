import assert from 'node:assert/strict';
import { test } from 'node:test';

import { standIn } from '../lib/engines.js';
import { hasNotesLeft, mapLimited, pickSlides } from '../lib/jobs.js';
import { buildNote, hasNestedList } from '../lib/note.js';

const slide = (id, number, extra = {}) => ({
  id,
  topicId: 't1',
  number,
  storagePath: `users/u1/slides/${id}.jpg`,
  hash: `h${id}`,
  ...extra,
});

test('picks waiting slides in order, leaving used ones out', () => {
  const r = pickSlides({
    uid: 'u1',
    topicId: 't1',
    slideIds: null,
    slides: [slide('b', 2), slide('a', 1), slide('c', 3, { noteId: 'n1' })],
  });
  assert.equal(r.ok, true);
  assert.deepEqual(r.slides.map((s) => s.id), ['a', 'b']);
});

test('refuses slides still uploading, someone else’s, or already used', () => {
  const base = { uid: 'u1', topicId: 't1' };
  assert.match(
    pickSlides({ ...base, slideIds: null, slides: [slide('a', 1, { storagePath: undefined })] }).message,
    /still uploading/,
  );
  assert.equal(
    pickSlides({ ...base, slideIds: null, slides: [slide('a', 1, { storagePath: 'users/u2/slides/a.jpg' })] }).code,
    'permission-denied',
  );
  assert.equal(
    pickSlides({ ...base, slideIds: ['a', 'c'], slides: [slide('a', 1), slide('c', 2, { noteId: 'n' })] }).ok,
    false,
  );
  assert.equal(pickSlides({ ...base, topicId: 'inbox', slideIds: null, slides: [] }).ok, false);
});

test('note limits only apply when set', () => {
  assert.equal(hasNotesLeft({}), true);
  assert.equal(hasNotesLeft({ notesUsed: 3, notesLimit: 3 }), false);
  assert.equal(hasNotesLeft({ notesUsed: 2, notesLimit: 3 }), true);
});

test('mapLimited keeps order', async () => {
  const out = await mapLimited([30, 10, 20], 2, (ms, i) => new Promise((r) => setTimeout(() => r(i), ms)));
  assert.deepEqual(out, [0, 1, 2]);
});

test('the stand-in engine makes a note the app can read', async () => {
  const image = Buffer.alloc(10);
  const readings = [
    await standIn.readSlide({ image, number: 1 }),
    await standIn.readSlide({ image, number: 2 }),
  ];
  const written = await standIn.writeNote({ topic: { name: 'Operating Systems' }, readings });
  const note = buildNote({ topicId: 't1', slideCount: 2, written, now: new Date(0) });

  assert.equal(note.title, 'Operating Systems: 2 slides');
  const blocks = note.sections[0].blocks;
  assert.deepEqual(blocks.map((b) => b.id), ['b1', 'b2']);
  assert.deepEqual(blocks[1].sources, [{ slide: 2 }]);
  assert.equal(blocks[0].type, 'image');
  assert.equal('slides' in blocks[0], false);
  assert.equal(note.keep, 'slides');
});

test('table rows are stored as {cells}; bad sources are dropped', () => {
  const note = buildNote({
    topicId: 't1',
    slideCount: 2,
    now: new Date(0),
    written: {
      title: 'x'.repeat(500),
      sections: [
        {
          title: 'T',
          blocks: [
            { type: 'table', header: ['A'], rows: [['1'], ['2']], slides: [1, 9] },
            { nope: true },
          ],
        },
      ],
    },
  });
  assert.equal(note.title.length, 200);
  const [table] = note.sections[0].blocks;
  assert.deepEqual(table.rows, [{ cells: ['1'] }, { cells: ['2'] }]);
  assert.deepEqual(table.sources, [{ slide: 1 }]);
  assert.equal(note.sections[0].blocks.length, 1);
  assert.equal(hasNestedList(note), false);
});
