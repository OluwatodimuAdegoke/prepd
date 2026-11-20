// Slides → note with Gemini, in as few requests as possible: all the
// slides go in one request (split only when the photos are too big), so
// ideas that run across slides stay together and the free daily quota
// lasts. The model writes a flat block shape; toBlocks() turns it into the
// app's block JSON (lib/models/serialization.dart). No charts: chart data
// becomes a table.
import { askForJson, MAX_INLINE_BYTES } from './gemini.js';

const BLOCK_TYPES = ['paragraph', 'list', 'callout', 'table', 'math', 'code', 'diagram'];
const CALLOUTS = ['keyPoints', 'definition', 'warning', 'quote', 'example'];
const PRESETS = ['flow', 'cycle', 'hierarchy', 'stack', 'state', 'mindMap'];

const strings = { type: 'array', items: { type: 'string' } };

export const NOTE_SCHEMA = {
  type: 'object',
  properties: {
    title: { type: 'string' },
    keyPoints: { ...strings, description: '3-6 short takeaways' },
    tags: { ...strings, description: 'Up to 5 one-word topics' },
    sections: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          title: { type: 'string' },
          blocks: {
            type: 'array',
            items: {
              type: 'object',
              properties: {
                type: { type: 'string', enum: BLOCK_TYPES },
                slides: { type: 'array', items: { type: 'integer' }, description: 'Slide numbers (from 1) this came from' },
                text: { type: 'string', description: 'paragraph' },
                items: { ...strings, description: 'list' },
                ordered: { type: 'boolean', description: 'list' },
                kind: { type: 'string', enum: CALLOUTS, description: 'callout' },
                lines: { ...strings, description: 'callout' },
                header: { ...strings, description: 'table' },
                rows: { type: 'array', items: strings, description: 'table rows; each row is a list of cells' },
                latex: { type: 'string', description: 'math' },
                code: { type: 'string', description: 'code' },
                language: { type: 'string', description: 'code' },
                title: { type: 'string', description: 'diagram' },
                preset: { type: 'string', enum: PRESETS, description: 'diagram' },
                nodes: {
                  type: 'array',
                  items: { type: 'object', properties: { id: { type: 'string' }, label: { type: 'string' } }, required: ['id', 'label'] },
                },
                edges: {
                  type: 'array',
                  items: {
                    type: 'object',
                    properties: { from: { type: 'string' }, to: { type: 'string' }, label: { type: 'string' } },
                    required: ['from', 'to'],
                  },
                },
                confidence: { type: 'number', description: '0-1: how sure you are you read it right' },
              },
              required: ['type', 'slides'],
            },
          },
        },
        required: ['title', 'blocks'],
      },
    },
    cards: {
      type: 'array',
      description: 'Flashcards: 1 for every 2-3 slides',
      items: {
        type: 'object',
        properties: { question: { type: 'string' }, answer: { type: 'string' }, slide: { type: 'integer' } },
        required: ['question', 'answer'],
      },
    },
  },
  required: ['title', 'keyPoints', 'sections', 'cards'],
};

export const NOTE_SYSTEM = `You turn photos of lecture slides into a study note.
- Slides continue each other: group them by idea into sections, not one section per slide.
- Keep the lecturer's facts, numbers, definitions, formulas and code exactly. Do not add facts that aren't on the slides.
- Use the right block: table for tabular data and for any chart (write the chart's numbers as a table),
  math (LaTeX) for formulas, code for code, diagram for flows/cycles/hierarchies, callout for definitions and warnings.
- Every block lists the slide numbers it came from. Skip title slides, agenda slides and blank or unreadable photos.
- Write plainly and concisely for a student revising.`;

/** Model output block → app block JSON (without id/sources; buildNote adds those). */
export function toBlock(b) {
  const s = (v) => (typeof v === 'string' ? v : '');
  const list = (v) => (Array.isArray(v) ? v.filter((x) => typeof x === 'string') : []);
  const base = { slides: Array.isArray(b?.slides) ? b.slides : [], confidence: b?.confidence };
  switch (b?.type) {
    case 'paragraph':
      return s(b.text) ? { ...base, type: 'paragraph', text: b.text } : null;
    case 'list':
      return list(b.items).length ? { ...base, type: 'list', items: list(b.items), ordered: b.ordered === true } : null;
    case 'callout':
      return list(b.lines).length
        ? { ...base, type: 'callout', kind: CALLOUTS.includes(b.kind) ? b.kind : 'keyPoints', lines: list(b.lines) }
        : null;
    case 'table': {
      const rows = (Array.isArray(b.rows) ? b.rows : []).map(list).filter((r) => r.length);
      return rows.length ? { ...base, type: 'table', header: list(b.header), rows } : null;
    }
    case 'math':
      return s(b.latex) ? { ...base, type: 'math', latex: b.latex } : null;
    case 'code':
      return s(b.code) ? { ...base, type: 'code', code: b.code, language: s(b.language) || 'text' } : null;
    case 'diagram': {
      const nodes = (Array.isArray(b.nodes) ? b.nodes : [])
        .filter((n) => s(n?.id))
        .map((n) => ({ id: n.id, label: s(n.label) }));
      const ids = new Set(nodes.map((n) => n.id));
      const edges = (Array.isArray(b.edges) ? b.edges : [])
        .filter((e) => ids.has(e?.from) && ids.has(e?.to))
        .map((e) => ({ from: e.from, to: e.to, ...(s(e.label) ? { label: e.label } : {}) }));
      return nodes.length
        ? { ...base, type: 'diagram', title: s(b.title), preset: PRESETS.includes(b.preset) ? b.preset : 'flow', nodes, edges }
        : null;
    }
    default:
      return null;
  }
}

/** Splits slides into groups that fit in one request, keeping order. */
export function batches(images, limit = MAX_INLINE_BYTES) {
  const out = [];
  let cur = [], size = 0;
  images.forEach((img, i) => {
    if (cur.length && size + img.data.length > limit) {
      out.push(cur);
      cur = [];
      size = 0;
    }
    cur.push({ ...img, number: i + 1 });
    size += img.data.length;
  });
  if (cur.length) out.push(cur);
  return out;
}

/**
 * @param {{apiKey: string, model: string, generate?: Function}} opts
 */
export function geminiEngine({ apiKey, model, generate }) {
  return {
    id: `gemini-1:${model}`,
    readsWholeDeck: true,

    async writeNoteFromImages({ topic, images }) {
      const parts = [];
      for (const group of batches(images)) {
        const first = group[0].number, last = group.at(-1).number;
        const prompt = [
          `Course: ${[topic.code, topic.name].filter(Boolean).join(' · ') || 'unknown'}.`,
          `These are slides ${first} to ${last} of ${images.length}, in order. Number them from ${first}.`,
        ].join('\n');
        parts.push(
          await askForJson({
            apiKey, model, generate,
            system: NOTE_SYSTEM,
            prompt,
            files: group.map((g) => ({ data: g.data, mimeType: g.mimeType })),
            schema: NOTE_SCHEMA,
          }),
        );
      }
      // One request is the usual case; big decks are joined in order.
      const first = parts[0] ?? {};
      return {
        title: first.title,
        keyPoints: parts.flatMap((p) => p.keyPoints ?? []).slice(0, 8),
        tags: [...new Set(parts.flatMap((p) => p.tags ?? []))].slice(0, 5),
        sections: parts.flatMap((p) =>
          (p.sections ?? []).map((sec) => ({
            title: sec?.title ?? '',
            blocks: (sec?.blocks ?? []).map(toBlock).filter(Boolean),
          })),
        ),
        cards: parts.flatMap((p) => p.cards ?? []),
      };
    },
  };
}
