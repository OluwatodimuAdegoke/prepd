// Cloud Functions for Slide-to-Notes. Everything that needs a secret or
// the Admin SDK runs here, never in the app.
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
import { defineString } from 'firebase-functions/params';

import { engineFor } from './lib/engines.js';
import { hasNotesLeft, mapLimited, pickSlides } from './lib/jobs.js';
import { buildNote } from './lib/note.js';

initializeApp();
const db = getFirestore();

// Small and cheap: at most 2 copies of each function at once.
setGlobalOptions({ region: 'us-central1', maxInstances: 2 });

/** Which engine reads slides. Change it in functions/.env, no code change. */
const SLIDE_ENGINE = defineString('SLIDE_ENGINE', { default: 'stand-in-1' });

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
  { document: 'users/{uid}/jobs/{jobId}', timeoutSeconds: 540, memory: '1GiB', retry: false },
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
      const engine = engineFor(claimed.engine);
      const user = userRef(uid);
      const [topicSnap, ...slideSnaps] = await Promise.all([
        user.collection('topics').doc(claimed.topicId).get(),
        ...claimed.slideIds.map((id) => user.collection('slides').doc(id).get()),
      ]);
      const slides = slideSnaps.filter((s) => s.exists).map((s) => ({ id: s.id, ...s.data() }));
      if (slides.length !== claimed.slideIds.length) throw new Error('Some slides were deleted.');
      slides.sort((a, b) => a.number - b.number);

      // Read each slide, reusing an earlier reading of the same photo.
      const bucket = getStorage().bucket();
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
      const written = await engine.writeNote({ topic: topicSnap.data() ?? {}, readings });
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
      logger.error('Generation failed', { uid, jobId: jobRef.id, err: err?.message });
      await progress({ status: 'failed', error: String(err?.message ?? err).slice(0, 300) });
    }
  },
);
