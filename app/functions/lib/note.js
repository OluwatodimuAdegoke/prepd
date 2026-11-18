// Turns an engine's output into a note document the app can read, and
// keeps it inside the limits the app and Firestore expect, whatever the
// engine returns.

const LIMITS = { title: 200, sections: 200, blocksPerSection: 300, cards: 500, tags: 30, keyPoints: 12 };

const str = (v, max = 20000) => (typeof v === 'string' ? v : v == null ? '' : String(v)).slice(0, max);

const clamp01 = (v) => (typeof v === 'number' && Number.isFinite(v) ? Math.min(1, Math.max(0, v)) : 1);

/** Firestore can't store a list directly inside a list. */
export function hasNestedList(value) {
  if (Array.isArray(value)) return value.some((v) => Array.isArray(v) || hasNestedList(v));
  if (value && typeof value === 'object') return Object.values(value).some(hasNestedList);
  return false;
}

/** Table rows may come back as plain lists; store them as {cells}. */
function fixTable(block) {
  if (block.type !== 'table' || !Array.isArray(block.rows)) return block;
  return {
    ...block,
    rows: block.rows.map((r) => (Array.isArray(r) ? { cells: r.map((c) => str(c, 500)) } : r)),
  };
}

function sourcesOf(block, slideCount) {
  const raw = Array.isArray(block.sources)
    ? block.sources
    : Array.isArray(block.slides)
      ? block.slides.map((slide) => ({ slide }))
      : [];
  return raw
    .map((s) => ({ ...s, slide: Math.trunc(Number(s.slide)) }))
    .filter((s) => s.slide >= 1 && s.slide <= slideCount);
}

/**
 * @param {object} p
 * @param {string} p.topicId
 * @param {number} p.slideCount
 * @param {object} p.written  what the engine's writeNote returned
 * @param {Date} p.now
 */
export function buildNote({ topicId, slideCount, written, now }) {
  let nextId = 1;
  const sections = (written.sections ?? []).slice(0, LIMITS.sections).map((s) => ({
    title: str(s.title, 200),
    expanded: true,
    blocks: (s.blocks ?? [])
      .filter((b) => b && typeof b.type === 'string')
      .slice(0, LIMITS.blocksPerSection)
      .map((b) => {
        const { slides: _slides, ...rest } = fixTable(b);
        return {
          ...rest,
          id: `b${nextId++}`,
          sources: sourcesOf(b, slideCount),
          confidence: clamp01(b.confidence),
        };
      }),
  }));

  const note = {
    topicId,
    title: str(written.title, LIMITS.title) || 'Untitled note',
    createdAt: now,
    slideCount,
    keyPoints: (written.keyPoints ?? []).slice(0, LIMITS.keyPoints).map((k) => str(k, 500)),
    sections,
    tags: (written.tags ?? []).slice(0, LIMITS.tags).map((t) => str(t, 40)),
    cards: (written.cards ?? []).slice(0, LIMITS.cards).map((c, i) => ({
      id: `c${i + 1}`,
      question: str(c.question, 1000),
      answer: str(c.answer, 2000),
      slide: Math.max(0, Math.trunc(Number(c.slide) || 0)),
      due: true,
    })),
    status: 'notStudied',
    keep: 'slides',
  };
  if (hasNestedList(note)) throw new Error('The engine returned a list inside a list');
  return note;
}
