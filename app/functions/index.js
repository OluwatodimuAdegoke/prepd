// Cloud Functions for Prepd. Everything that needs a secret or the Admin
// SDK runs here, never in the app. The Gemini key is a Cloud secret
// (GEMINI_API_KEY); the app never sees it.
//
// Syllabus: the app uploads the PDF or photos to users/{uid}/syllabi/ and
//   calls readSyllabus, which reads them in one AI request, deletes them,
//   and returns what it found for the app to show for review.
//
// Generation:
//   1. The app calls startGeneration({ topicId, slideIds? }) once the
//      slides are uploaded. It checks them and creates a job under
//      users/{uid}/jobs (the app can read jobs but not write them).
//   2. runGeneration picks the job up, reads each slide with the chosen
//      engine (lib/engines.js), writes the note, links the slides to it,
//      and keeps the job's progress up to date for the app to show.
import { initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { setGlobalOptions } from 'firebase-functions';
import { onDocumentCreated } from 'firebase-functions/firestore';
import { HttpsError, onCall } from 'firebase-functions/https';
import { logger } from 'firebase-functions/logger';
import { defineSecret, defineString } from 'firebase-functions/params';

import { engineFor } from './lib/engines.js';
import { AiBusyError, askForJson, MAX_INLINE_BYTES } from './lib/gemini.js';
import { geminiEngine } from './lib/slides_gemini.js';
import { cleanSyllabus, SYLLABUS_SCHEMA, SYLLABUS_SYSTEM, syllabusPrompt } from './lib/syllabus.js';
import { hasNotesLeft, mapLimited, pickSlides } from './lib/jobs.js';
import { buildNote } from './lib/note.js';

initializeApp();
const db = getFirestore();

// Small and cheap: at most 2 copies of each function at once.
setGlobalOptions({ region: 'us-central1', maxInstances: 2 });

/** Which engine reads slides. Change it in functions/.env, no code change. */
const SLIDE_ENGINE = defineString('SLIDE_ENGINE', { default: 'stand-in-1' });

/** Gemini: the key is a secret; the model is a setting in functions/.env. */
const GEMINI_KEY = defineSecret('GEMINI_API_KEY');
const GEMINI_MODEL = defineString('GEMINI_MODEL', { default: 'gemini-flash-lite-latest' });

/** Syllabus reads per person per day (the free AI quota is shared). */
const SYLLABUS_PER_DAY = 10;

function pickEngine(id) {
  if (id === 'gemini') return geminiEngine({ apiKey: GEMINI_KEY.value(), model: GEMINI_MODEL.value() });
  return engineFor(id);
}

const userRef = (uid) => db.collection('users').doc(uid);

export const startGeneration = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');

  const { topicId, slideIds } = request.data ?? {};
  if (typeof topicId !== 'string' || !topicId) {
    throw new HttpsError('invalid-argument', 'Which topic?');
  }
  if (slideIds != null && (!Array.isArray(slideIds) || slideIds.some((s) => typeof s !== 'string'))) {
    throw new HttpsError('invalid-argument', 'slideIds must be a list of ids.');
  }

  const [topic, user, slidesSnap] = await Promise.all([
    userRef(uid).collection('topics').doc(topicId).get(),
    userRef(uid).get(),
    userRef(uid).collection('slides').where('topicId', '==', topicId).get(),
  ]);
  if (!topic.exists) throw new HttpsError('not-found', 'That topic is gone.');
  if (!hasNotesLeft(user.data())) {
    throw new HttpsError('resource-exhausted', 'You’ve used all your notes for now.');
  }

  const picked = pickSlides({
    uid,
    topicId,
    slideIds: slideIds ?? null,
    slides: slidesSnap.docs.map((d) => ({ id: d.id, ...d.data() })),
  });
  if (!picked.ok) throw new HttpsError(picked.code, picked.message);

  const job = await userRef(uid).collection('jobs').add({
    topicId,
    slideIds: picked.slides.map((s) => s.id),
    status: 'queued',
    stage: 'reading',
    done: 0,
    total: picked.slides.length,
    engine: SLIDE_ENGINE.value(),
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  });
  return { jobId: job.id };
});

export const runGeneration = onDocumentCreated(
  {
    document: 'users/{uid}/jobs/{jobId}',
    timeoutSeconds: 540,
    memory: '1GiB',
    retry: false,
    secrets: [GEMINI_KEY],
  },
  async (event) => {
    const { uid } = event.params;
    const jobRef = event.data.ref;

    // Triggers can fire twice; only the first run claims the job.
    const claimed = await db.runTransaction(async (tx) => {
      const snap = await tx.get(jobRef);
      if (snap.data()?.status !== 'queued') return null;
      tx.update(jobRef, { status: 'running', updatedAt: FieldValue.serverTimestamp() });
      return snap.data();
    });
    if (!claimed) return;

    const progress = (fields) =>
      jobRef.update({ ...fields, updatedAt: FieldValue.serverTimestamp() });

    try {
      const engine = pickEngine(claimed.engine);
      const user = userRef(uid);
      const [topicSnap, ...slideSnaps] = await Promise.all([
        user.collection('topics').doc(claimed.topicId).get(),
        ...claimed.slideIds.map((id) => user.collection('slides').doc(id).get()),
      ]);
      const slides = slideSnaps.filter((s) => s.exists).map((s) => ({ id: s.id, ...s.data() }));
      if (slides.length !== claimed.slideIds.length) throw new Error('Some slides were deleted.');
      slides.sort((a, b) => a.number - b.number);

      const bucket = getStorage().bucket();
      let written;
      if (engine.readsWholeDeck) {
        // All slides in one request, so ideas that span slides stay together.
        const images = await mapLimited(slides, 4, async (slide) => {
          const [data] = await bucket.file(slide.storagePath).download();
          return { data, mimeType: 'image/jpeg' };
        });
        await progress({ done: slides.length, stage: 'writing' });
        written = await engine.writeNoteFromImages({ topic: topicSnap.data() ?? {}, images });
      } else {
        // Read each slide, reusing an earlier reading of the same photo.
        let done = 0;
        const readings = await mapLimited(slides, 3, async (slide, i) => {
          const cacheRef = slide.hash ? db.collection('extractions').doc(`${slide.hash}_${engine.id}`) : null;
          const cached = cacheRef ? await cacheRef.get() : null;
          let reading = cached?.exists ? cached.data().reading : null;
          if (!reading) {
            const [image] = await bucket.file(slide.storagePath).download();
            reading = await engine.readSlide({ image, number: i + 1, mimeType: 'image/jpeg' });
            if (cacheRef) await cacheRef.set({ reading, createdAt: FieldValue.serverTimestamp() });
          }
          done++;
          await progress({ done });
          return reading;
        });
        await progress({ stage: 'writing' });
        written = await engine.writeNote({ topic: topicSnap.data() ?? {}, readings });
      }
      const note = buildNote({
        topicId: claimed.topicId,
        slideCount: slides.length,
        written,
        now: new Date(),
      });

      // Save the note and link the slides in one go, unless the slides were
      // put into another note meanwhile.
      await progress({ stage: 'saving' });
      const noteRef = user.collection('notes').doc();
      await db.runTransaction(async (tx) => {
        const fresh = await Promise.all(slides.map((s) => tx.get(user.collection('slides').doc(s.id))));
        if (fresh.some((s) => !s.exists || s.data().noteId)) {
          throw new Error('These slides changed while the note was being made.');
        }
        tx.set(noteRef, note);
        for (const s of fresh) tx.update(s.ref, { noteId: noteRef.id });
        tx.set(user, { notesUsed: FieldValue.increment(1) }, { merge: true });
        tx.update(jobRef, {
          status: 'done',
          noteId: noteRef.id,
          updatedAt: FieldValue.serverTimestamp(),
        });
      });
      logger.info('Note made', { uid, jobId: jobRef.id, slides: slides.length, engine: engine.id });
    } catch (err) {
      logger.error('Generation failed', { uid, jobId: jobRef.id, err: err?.message, cause: err?.cause });
      await progress({
        status: 'failed',
        busy: err instanceof AiBusyError,
        error: String(err?.message ?? err).slice(0, 300),
      });
    }
  },
);

/** One syllabus read per call; the person's daily count goes up first. */
async function takeSyllabusRead(uid, day) {
  return db.runTransaction(async (tx) => {
    const ref = userRef(uid);
    const reads = (await tx.get(ref)).data()?.syllabusReads;
    const n = reads?.day === day ? reads.n : 0;
    if (n >= SYLLABUS_PER_DAY) return false;
    tx.set(ref, { syllabusReads: { day, n: n + 1 } }, { merge: true });
    return true;
  });
}

const ISO_DAY = /^\d{4}-\d{2}-\d{2}$/;

export const readSyllabus = onCall(
  { timeoutSeconds: 180, memory: '512MiB', secrets: [GEMINI_KEY] },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
    const { paths, termName, termStart, termEnd, today } = request.data ?? {};
    const folder = `users/${uid}/syllabi/`;
    if (
      !Array.isArray(paths) || paths.length === 0 || paths.length > 12 ||
      paths.some((p) => typeof p !== 'string' || !p.startsWith(folder) || p.includes('..'))
    ) {
      throw new HttpsError('invalid-argument', 'Which syllabus files?');
    }
    const day = typeof today === 'string' && ISO_DAY.test(today) ? today : new Date().toISOString().slice(0, 10);

    const bucket = getStorage().bucket();
    try {
      if (!(await takeSyllabusRead(uid, day))) {
        throw new HttpsError('resource-exhausted', `That’s ${SYLLABUS_PER_DAY} syllabi today. Try again tomorrow.`);
      }
      const files = await Promise.all(
        paths.map(async (p) => {
          const file = bucket.file(p);
          const [[data], [meta]] = await Promise.all([file.download(), file.getMetadata()]);
          return { data, mimeType: meta.contentType || 'application/octet-stream' };
        }),
      );
      if (files.reduce((n, f) => n + f.data.length, 0) > MAX_INLINE_BYTES) {
        throw new HttpsError('invalid-argument', 'That syllabus is too big. Try fewer pages.');
      }
      const raw = await askForJson({
        apiKey: GEMINI_KEY.value(),
        model: GEMINI_MODEL.value(),
        system: SYLLABUS_SYSTEM,
        prompt: syllabusPrompt({
          termName: typeof termName === 'string' ? termName.slice(0, 60) : '',
          termStart: ISO_DAY.test(termStart ?? '') ? termStart : '',
          termEnd: ISO_DAY.test(termEnd ?? '') ? termEnd : '',
          today: day,
          isPdf: files.some((f) => f.mimeType === 'application/pdf'),
        }),
        files,
        schema: SYLLABUS_SCHEMA,
      });
      const found = cleanSyllabus(raw);
      logger.info('Syllabus read', { uid, items: found.items.length, meetings: found.meetings.length });
      return found;
    } catch (err) {
      if (err instanceof HttpsError) throw err;
      if (err instanceof AiBusyError) {
        logger.warn('Syllabus read: AI busy', { uid, cause: err.cause });
        // Nothing was read, so it doesn't count toward today's reads.
        await userRef(uid)
          .update({ 'syllabusReads.n': FieldValue.increment(-1) })
          .catch(() => {});
        throw new HttpsError('resource-exhausted', err.message);
      }
      logger.error('Syllabus read failed', { uid, err: err?.message });
      throw new HttpsError('internal', 'Couldn’t read that syllabus. Try again, or type it in.');
    } finally {
      // The files were only needed for this read.
      await Promise.all(paths.map((p) => bucket.file(p).delete().catch(() => {})));
    }
  },
);
