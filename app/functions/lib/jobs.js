// Rules for starting a generation, kept apart from Firebase so they can be
// tested on their own.

export const MAX_SLIDES = 100;

/**
 * Which of the requested slides can go into a new note, or why none can.
 * @param {object} p
 * @param {string} p.uid
 * @param {string} p.topicId
 * @param {string[] | null} p.slideIds  just these, or all waiting when null
 * @param {{id: string, topicId: string, number: number, noteId?: string,
 *          storagePath?: string, hash?: string}[]} p.slides  the topic's slides
 * @returns {{ok: true, slides: object[]} | {ok: false, code: string, message: string}}
 */
export function pickSlides({ uid, topicId, slideIds, slides }) {
  if (topicId === 'inbox') {
    return { ok: false, code: 'failed-precondition', message: 'Move these slides to a topic first.' };
  }
  const wanted = slideIds ? new Set(slideIds) : null;
  const picked = slides
    .filter((s) => s.topicId === topicId && !s.noteId)
    .filter((s) => !wanted || wanted.has(s.id))
    .sort((a, b) => a.number - b.number);

  if (picked.length === 0) {
    return { ok: false, code: 'failed-precondition', message: 'No slides are waiting in this topic.' };
  }
  if (wanted && picked.length !== wanted.size) {
    return { ok: false, code: 'failed-precondition', message: 'Some slides are already in a note or were deleted.' };
  }
  if (picked.length > MAX_SLIDES) {
    return { ok: false, code: 'invalid-argument', message: `Up to ${MAX_SLIDES} slides per note.` };
  }
  const notUploaded = picked.filter((s) => !s.storagePath);
  if (notUploaded.length) {
    return {
      ok: false,
      code: 'failed-precondition',
      message: `${notUploaded.length} slide${notUploaded.length === 1 ? ' is' : 's are'} still uploading.`,
    };
  }
  if (picked.some((s) => !s.storagePath.startsWith(`users/${uid}/`))) {
    return { ok: false, code: 'permission-denied', message: 'A slide belongs to someone else.' };
  }
  return { ok: true, slides: picked };
}

/** Whether the account may make another note. No limit set = no limit. */
export function hasNotesLeft(user) {
  const limit = user?.notesLimit;
  if (typeof limit !== 'number') return true;
  return (user.notesUsed ?? 0) < limit;
}

/** Runs [fn] over [items], at most [limit] at a time, in order of results. */
export async function mapLimited(items, limit, fn) {
  const results = new Array(items.length);
  let next = 0;
  const workers = Array.from({ length: Math.min(limit, items.length) }, async () => {
    while (next < items.length) {
      const i = next++;
      results[i] = await fn(items[i], i);
    }
  });
  await Promise.all(workers);
  return results;
}
