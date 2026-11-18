// Generation engines: what turns slide photos into a note.
//
// The AI provider isn't chosen yet, so the only engine is a stand-in that
// shows each slide as a photo. A real engine is an object with the same
// shape, registered in ENGINES and picked with SLIDE_ENGINE in
// functions/.env, with no other code changes.
//
//   id         names the engine; cached readings are kept per engine.
//   readSlide  one photo → a reading: { kind, title, blocks }.
//              kind is 'text' | 'chart' | 'diagram'; blocks use the app's
//              JSON contract (lib/models/serialization.dart) without ids
//              or sources; the note builder adds those.
//   writeNote  all readings (in slide order) → { title, keyPoints,
//              sections: [{ title, blocks }], cards: [{ question, answer,
//              slide }], tags }. Each block may carry `slides: [n]` (1-based
//              positions in this note) to link it back to its slides.

/** Shows the photos, with no reading. Proves the pipeline end to end. */
export const standIn = {
  id: 'stand-in-1',

  async readSlide({ image, number }) {
    return {
      kind: 'text',
      title: `Slide ${number}`,
      bytes: image.length,
      blocks: [{ type: 'image', caption: `Slide ${number}` }],
    };
  },

  async writeNote({ topic, readings }) {
    const n = readings.length;
    return {
      title: `${topic.name || topic.code || 'Untitled'}: ${n} slide${n === 1 ? '' : 's'}`,
      keyPoints: [
        'Stand-in note: the slide reader isn’t set up yet, so each slide is shown as a photo.',
      ],
      sections: [
        {
          title: 'Slides',
          blocks: readings.flatMap((r, i) =>
            r.blocks.map((b) => ({ ...b, slides: [i + 1] })),
          ),
        },
      ],
      cards: [],
      tags: [],
    };
  },
};

export const ENGINES = { [standIn.id]: standIn };

export function engineFor(id) {
  const engine = ENGINES[id];
  if (!engine) throw new Error(`Unknown SLIDE_ENGINE "${id}"`);
  return engine;
}
